//
//  CollectTab.swift
//  Lavie
//
//  모아보기: [달력 | 지도] + 필터(전체 · 특별한 날 · 여행).
//  달력은 그날의 색으로 칸을 채우고 아래에 이번 달 하루 목록을 붙인다. 지도는 좌표가 있는 날을 그날의 색 핀으로 보여준다.
//  펼친 화면(Duo)에서는 왼쪽에 달력 · 지도, 오른쪽에 고른 날의 하루 보기를 띄운다(탭 이동 없음).
//  세로로 세워 들면 위에 달력 · 지도, 아래에 하루 보기.
//

import MapKit
import SwiftData
import SwiftUI

enum CollectMode: String, CaseIterable {
    case calendar = "달력"
    case map = "지도"
}

enum CollectFilter: String, CaseIterable {
    case all = "전체"
    case special = "특별한 날"
    case trip = "여행"
}

struct CollectTab: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.isSpread) private var isSpread
    @Query private var entries: [DayEntry]
    @Query(sort: \Trip.startDate) private var trips: [Trip]
    @State private var mode: CollectMode = {
        #if DEBUG
        // 시뮬레이터 확인용: -LVCollectMode map
        if UserDefaults.standard.string(forKey: "LVCollectMode") == "map" { return .map }
        #endif
        return .calendar
    }()
    @State private var filter: CollectFilter = .all
    @State private var month = Date.now.startOfMonth

    private var recorded: [DayEntry] {
        entries.filter { !$0.blocks.isEmpty }
    }

    /// 필터에 맞는 날인지
    private func matches(_ entry: DayEntry) -> Bool {
        switch filter {
        case .all: true
        case .special: entry.isSpecial
        case .trip: trips.contains { $0.contains(entry.date) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isSpread {
                    SpreadSplit(leftFraction: 0.5, topFraction: 0.6) {
                        browser(onSelect: preview)
                    } second: {
                        previewPage
                    }
                } else {
                    browser(onSelect: { router.show(date: $0) })
                }
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Trip.self) { TripDetailScreen(trip: $0) }
        }
    }

    private func browser(onSelect: @escaping (Date) -> Void) -> some View {
        VStack(spacing: 12) {
            header
            switch mode {
            case .calendar:
                CollectCalendar(
                    month: $month,
                    entries: recorded,
                    trips: trips,
                    matches: matches,
                    selected: isSpread ? router.selectedDate : nil,
                    onSelect: onSelect
                )
            case .map:
                CollectMap(
                    entries: recorded.filter(matches),
                    onOpen: { router.show(date: $0) },
                    onSelectPin: isSpread ? onSelect : nil
                )
            }
        }
    }

    /// 펼친 화면: 탭을 바꾸지 않고 오른쪽(세로면 아래)에 띄운다.
    /// 하루 탭의 날짜도 같이 바꿔서, 접은 뒤 하루 탭으로 가면 보던 날이 그대로 나온다
    private func preview(_ date: Date) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { router.selectedDate = date.startOfDay }
    }

    private var previewPage: some View {
        let date = router.selectedDate
        return VStack(spacing: 0) {
            HStack {
                Text("미리보기")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button("하루 탭에서 열기") { router.show(date: date) }
                    .font(LVFont.sans(13, .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(minHeight: 44)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            // 오른쪽 · 아래 페이지는 좁으니 하루 보기를 한 줄 레이아웃으로
            DayScreen(date: date)
                .environment(\.horizontalSizeClass, .compact)
                .id(date)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("모아보기")
                    .font(LVFont.sans(22, .bold))
                Spacer()
                Picker("보기", selection: $mode) {
                    ForEach(CollectMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 140)
            }
            .frame(minHeight: 44)
            HStack(spacing: 6) {
                ForEach(CollectFilter.allCases, id: \.self) { item in
                    Button(item.rawValue) {
                        withAnimation(.snappy) { filter = item }
                    }
                    .font(LVFont.sans(13, filter == item ? .semibold : .regular))
                    .foregroundStyle(filter == item ? Theme.onInk : Theme.ink2)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(filter == item ? Theme.ink : Theme.card, in: .capsule)
                    .overlay(Capsule().stroke(filter == item ? .clear : Theme.border))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

// MARK: - 달력

private struct CollectCalendar: View {
    @Binding var month: Date
    let entries: [DayEntry]
    let trips: [Trip]
    let matches: (DayEntry) -> Bool
    /// 펼친 화면에서 오른쪽에 띄운 날 (테두리로 표시)
    var selected: Date?
    let onSelect: (Date) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)

    private var entriesByDate: [Date: DayEntry] {
        Dictionary(entries.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private var monthEntries: [DayEntry] {
        entries
            .filter { Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month) }
            .sorted { $0.date < $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                monthHeader
                VStack(spacing: 6) {
                    LazyVGrid(columns: columns) {
                        ForEach(Array(["일", "월", "화", "수", "목", "금", "토"].enumerated()), id: \.offset) { index, name in
                            Text(name)
                                .font(LVFont.sans(11))
                                .foregroundStyle(index == 0 ? Theme.record : Theme.muted)
                        }
                    }
                    LazyVGrid(columns: columns, spacing: 5) {
                        ForEach(Array(month.calendarGridDays.enumerated()), id: \.offset) { _, day in
                            if let day {
                                let entry = entriesByDate[day]
                                Button { onSelect(day) } label: {
                                    ColorDayCell(
                                        date: day,
                                        entry: entry,
                                        trip: trips.first { $0.contains(day) },
                                        dimmed: entry.map { !matches($0) } ?? true,
                                        isSelected: selected == day
                                    )
                                }
                                // 앞날은 고를 수 없다 (지난 하루를 남기는 앱)
                                .disabled(day > Date.now.startOfDay)
                                .buttonStyle(.plain)
                            } else {
                                Color.clear.frame(height: 54)
                            }
                        }
                    }
                }
                let listed = Array(monthEntries.filter(matches).reversed())
                if !listed.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader(title: "이번 달 기록", trailing: "\(listed.count)일")
                            .padding(.bottom, 4)
                        ForEach(Array(listed.enumerated()), id: \.element.id) { index, entry in
                            Button { onSelect(entry.date) } label: {
                                DayListRow(entry: entry, isSelected: selected == entry.date)
                            }
                            .buttonStyle(.plain)
                            if index < listed.count - 1 {
                                Divider().overlay(Theme.chip)
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 24)
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                guard abs(value.translation.width) > 80,
                      abs(value.translation.width) > abs(value.translation.height) * 2 else { return }
                shiftMonth(value.translation.width < 0 ? 1 : -1)
            }
        )
        .task(id: month) {
            // 아직 열어 보지 않은 날도 앨범아트에서 그날의 색을 채운다
            for entry in monthEntries where entry.song != nil && entry.colorHex == nil {
                await DayColor.fillIfNeeded(entry)
            }
        }
    }

    private var monthHeader: some View {
        HStack {
            Text(month.koString("yyyy년 M월"))
                .font(LVFont.sans(18, .bold))
            Spacer()
            if !Calendar.current.isDate(month, equalTo: .now, toGranularity: .month) {
                Button("오늘") { withAnimation(.snappy) { month = Date.now.startOfMonth } }
                    .font(LVFont.sans(13, .semibold))
                    .foregroundStyle(Theme.ink2)
            }
            Button("이전 달", systemImage: "chevron.left") { shiftMonth(-1) }
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
            Button("다음 달", systemImage: "chevron.right") { shiftMonth(1) }
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 4)
    }

    private func shiftMonth(_ offset: Int) {
        withAnimation(.snappy) { month = month.adding(months: offset) }
    }
}

/// 그날의 색으로 채운 달력 칸: 날짜 · 기분 · 특별한 날 이모지 · 여행 띠
private struct ColorDayCell: View {
    let date: Date
    let entry: DayEntry?
    let trip: Trip?
    let dimmed: Bool
    var isSelected = false
    @AppStorage(CalendarStyle.tripBandKey) private var tripBandHex = CalendarStyle.defaultTripBand
    @AppStorage(CalendarStyle.todayBorderKey) private var todayBorderHex = CalendarStyle.defaultTodayBorder

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(date.koString("d"))
                .font(LVFont.mono(12, .medium))
                .foregroundStyle(date.isToday ? CalendarStyle.color(todayBorderHex) : (entry == nil ? Theme.muted : Theme.ink))
                .padding(.leading, 7)
                .padding(.top, 6)
            Spacer(minLength: 0)
            // 그날의 기분
            Text(entry?.mood?.emoji ?? " ")
                .font(.system(size: 18))
                .frame(maxWidth: .infinity, minHeight: 22)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            tripBand
        }
        .frame(maxWidth: .infinity, minHeight: 54, maxHeight: 54)
        .background(entry.map { DayColor.color(for: $0) } ?? Theme.card, in: .rect(cornerRadius: 12))
        .overlay {
            if !date.isToday, entry == nil {
                RoundedRectangle(cornerRadius: 12).stroke(Theme.border)
            }
        }
        .clipShape(.rect(cornerRadius: 12))
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 12).stroke(Theme.ink, lineWidth: 2.5)
            } else if date.isToday {
                RoundedRectangle(cornerRadius: 12).stroke(CalendarStyle.color(todayBorderHex), lineWidth: 2)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let special = entry?.special {
                SpecialEmojiMark(kind: special.kind)
                    .offset(x: 3, y: -3)
            }
        }
        .opacity(dimmed && entry != nil ? 0.3 : 1)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var tripBand: some View {
        if trip != nil {
            CalendarStyle.color(tripBandHex).frame(height: 4)
        } else {
            Color.clear.frame(height: 4)
        }
    }

    private var accessibilityText: String {
        var parts = [date.koString("M월 d일 EEEE")]
        if let mood = entry?.mood?.emoji { parts.append("기분 \(mood)") }
        if entry == nil { parts.append("기록 없음") }
        if isSelected { parts.append("선택됨") }
        if let special = entry?.special { parts.append("특별한 날 \(special.displayText)") }
        if let trip { parts.append("\(trip.title) 여행") }
        return parts.joined(separator: ", ")
    }
}

/// 달력 아래 하루 목록 한 줄: 그날의 색 원(날짜 · 요일) + 요약(두 줄까지) + 장소
private struct DayListRow: View {
    let entry: DayEntry
    var isSelected = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(entry.date.koString("d"))
                    .font(LVFont.mono(14, .medium))
                Text(entry.date.koString("E"))
                    .font(LVFont.sans(9))
                    .foregroundStyle(Theme.ink2)
            }
            .foregroundStyle(Theme.ink)
            .frame(width: 42, height: 42)
            .background(DayColor.color(for: entry), in: .circle)
            .overlay(alignment: .topTrailing) {
                if let special = entry.special {
                    SpecialEmojiMark(kind: special.kind, size: 18)
                        .offset(x: 4, y: -4)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(LVFont.sans(14, .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !detail.isEmpty {
                    Text(detail)
                        .font(LVFont.sans(12))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, isSelected ? 8 : 0)
        .background(isSelected ? Theme.chip : .clear, in: .rect(cornerRadius: 12))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if let special = entry.special, let specialTitle = special.title { return specialTitle }
        return entry.summary ?? entry.orderedBlocks.first?.text ?? "기록"
    }

    /// 장소 이름들 · 사진 수
    private var detail: String {
        var names: [String] = []
        for place in entry.places where !names.contains(place.name) { names.append(place.name) }
        var parts = Array(names.prefix(3))
        if !entry.photos.isEmpty { parts.append("사진 \(entry.photos.count)") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 지도

private struct CollectMap: View {
    let entries: [DayEntry]
    let onOpen: (Date) -> Void
    /// 펼친 화면: 핀을 누르면 아래 카드 대신 오른쪽 페이지에 띄운다
    var onSelectPin: ((Date) -> Void)?
    @State private var selected: DayEntry?
    /// 핀이 뒤늦게 채워지면(좌표 찾기) 다시 전체가 보이게 맞춘다
    @State private var position: MapCameraPosition = .automatic

    /// 좌표가 확인된 첫 장소를 그날의 대표 위치로 쓴다. 확인된 곳이 없으면 검색 후보로 흐리게 찍는다
    private var pins: [(entry: DayEntry, coordinate: CLLocationCoordinate2D, confirmed: Bool)] {
        entries.compactMap { entry in
            let located = entry.places.filter { $0.hasCoordinate && !$0.isOffMap }
            guard let place = located.first(where: \.confirmed) ?? located.first else { return nil }
            return (entry, CLLocationCoordinate2D(latitude: place.latitude!, longitude: place.longitude!), place.confirmed)
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Map(position: $position) {
                ForEach(pins, id: \.entry.id) { pin in
                    Annotation(pin.entry.date.koString("M.d"), coordinate: pin.coordinate) {
                        Button {
                            withAnimation(.snappy) { selected = pin.entry }
                            onSelectPin?(pin.entry.date)
                        } label: {
                            let isSelected = selected?.id == pin.entry.id
                            Text(pin.entry.mood?.emoji ?? "·")
                                .font(.system(size: isSelected ? 22 : 16))
                                .frame(width: isSelected ? 48 : 34, height: isSelected ? 48 : 34)
                                .background(DayColor.color(for: pin.entry).opacity(pin.confirmed ? 1 : 0.55), in: .circle)
                                .overlay {
                                    // 확인 안 된 위치: 점선 테두리
                                    if pin.confirmed || isSelected {
                                        Circle().stroke(isSelected ? Theme.ink : .white, lineWidth: isSelected ? 3 : 2)
                                    } else {
                                        Circle().stroke(Theme.ink2, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5]))
                                    }
                                }
                                .overlay(alignment: .topTrailing) {
                                    if let special = pin.entry.special {
                                        SpecialEmojiMark(kind: special.kind, size: 18)
                                            .offset(x: 4, y: -4)
                                    } else if !pin.confirmed {
                                        Text("?")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 15, height: 15)
                                            .background(Theme.record, in: .circle)
                                            .offset(x: 3, y: -3)
                                    }
                                }
                                .shadow(color: .black.opacity(pin.confirmed ? 0.18 : 0.08), radius: 3, y: 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .clipShape(.rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))

            if pins.isEmpty {
                EmptyStateCard(icon: "map", title: "지도에 표시할 날이 없어요", message: "장소 위치를 찾은 날만 지도에 보여요.")
                    .padding(12)
            } else if let selected, onSelectPin == nil {
                VStack(spacing: 8) {
                    UnconfirmedPlacesButton(blocks: selected.placesToConfirm)
                        .background(Theme.card, in: .rect(cornerRadius: 10))
                    Button { onOpen(selected.date) } label: {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(DayColor.color(for: selected))
                                .frame(width: 52, height: 52)
                                .overlay(Text(selected.mood?.emoji ?? "").font(.system(size: 24)))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(selected.date.koString("M월 d일 EEEE") + (selected.places.first.map { " · \($0.name)" } ?? ""))
                                    .font(LVFont.mono(11))
                                    .foregroundStyle(Theme.muted)
                                Text(selected.summary ?? "")
                                    .font(LVFont.sans(14, .semibold))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.muted)
                        }
                        .card(padding: 12)
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        // 좌표 없는 장소를 뒤에서 채운다 (한 번에 몇 곳씩)
        .task(id: entries.count) { PlaceLocator.shared.enqueue(entries) }
        .onChange(of: pins.count, initial: true) { fitPins() }
    }
}

extension CollectMap {
    /// 핀이 다 들어오게 맞춘다
    fileprivate func fitPins() {
        guard !pins.isEmpty else { return }
        let rect = pins
            .map { MKMapRect(origin: MKMapPoint($0.coordinate), size: MKMapSize(width: 0, height: 0)) }
            .reduce(MKMapRect.null) { $0.union($1) }
        let margin = max(max(rect.width, rect.height) * 0.25, 3_000)
        position = .rect(rect.insetBy(dx: -margin, dy: -margin))
    }
}

extension Date {
    var startOfMonth: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: self))!
    }

    func adding(months: Int) -> Date {
        Calendar.current.date(byAdding: .month, value: months, to: self)!
    }

    /// 일요일 시작 7열 그리드. 앞쪽 빈칸은 nil.
    var calendarGridDays: [Date?] {
        let calendar = Calendar.current
        let first = startOfMonth
        let leading = calendar.component(.weekday, from: first) - 1
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        return Array(repeating: nil, count: leading) + (0..<count).map { first.adding(days: $0) }
    }
}

#Preview {
    CollectTab()
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}
