//
//  TripDetailScreen.swift
//  Lavie
//
//  여행 모아보기: 전체 경로 지도 → 통계 → 날짜별 카드 → 사진
//

import SwiftData
import SwiftUI

struct TripDetailScreen: View {
    @Bindable var trip: Trip
    @Query(sort: \DayEntry.date) private var allEntries: [DayEntry]
    @State private var showEdit = false
    @State private var showMap = false
    @State private var visibleDays: Set<Int> = []
    @State private var showTripCard = false
    @State private var showPlus = false
    @State private var deleted = false
    @Environment(\.isSpread) private var isSpread
    @Environment(\.dismiss) private var dismiss

    /// 여행 기간이 편집으로 바뀔 수 있어 메모리에서 거른다 (데이터가 작음)
    private var entries: [DayEntry] {
        allEntries.filter { trip.contains($0.date) && !$0.blocks.isEmpty }
    }

    private var entriesByDate: [Date: DayEntry] {
        Dictionary(entries.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private var stops: [RouteStop] {
        trip.days.enumerated().flatMap { index, day in
            entriesByDate[day].map { RouteStop.stops(for: $0, group: index, color: Theme.dayColor(index)) } ?? []
        }
    }

    /// 위치 확인이 필요한 장소 (날짜순)
    private var unconfirmed: [Block] {
        trip.days.compactMap { entriesByDate[$0] }.flatMap(\.placesToConfirm)
    }

    var body: some View {
        layout
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("편집") { showEdit = true }
            }
        }
        // 여행을 지우면 편집 시트가 닫힌 뒤 목록으로 돌아간다
        .sheet(isPresented: $showEdit, onDismiss: { if deleted { dismiss() } }) {
            TripEditSheet(trip: trip, defaultStart: trip.startDate) { deleted = true }
        }
        .sheet(isPresented: $showMap) { RouteMapSheet(title: trip.title, stops: stops) }
        .sheet(isPresented: $showTripCard) { TripCardSheet(trip: trip, entries: entries, stops: stops) }
        .sheet(isPresented: $showPlus) { PlusSheet(origin: .settings) { showTripCard = true } }
        // 오른쪽 아래 더 보기: 여행 카드 (라비 플러스)
        .overlay(alignment: .bottomTrailing) {
            if !entries.isEmpty {
                Menu {
                    Button {
                        openTripCard()
                    } label: {
                        Label(PlusStore.isOffered ? "여행 카드 만들기 (라비 플러스)" : "여행 카드 만들기 (베타)", systemImage: "rectangle.portrait.on.rectangle.portrait")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 54, height: 54)
                        .background(Theme.card, in: .circle)
                        .overlay(Circle().stroke(Theme.border))
                        .shadow(color: Theme.ink.opacity(0.08), radius: 8, y: 4)
                }
                .accessibilityLabel("더 보기")
                .padding(.trailing, 16)
                .padding(.bottom, 12)
            }
        }
        // 좌표 없는 장소를 사진 위치 · 지도 검색으로 뒤에서 채운다 (예전 기록 포함)
        .task(id: entries.count) { PlaceLocator.shared.enqueue(entries) }
        #if DEBUG
        // 시뮬레이터 확인용: -LVTripCard YES → 여행 카드를 바로 열고 PNG로 내보낸다
        .task { if UserDefaults.standard.bool(forKey: "LVTripCard"), !entries.isEmpty { showTripCard = true } }
        #endif
    }

    /// 지금은 누구나 연다. 라비 플러스를 켜면(PlusStore.isOffered) 구독자 전용 (무료는 1회 — 할 일)
    private func openTripCard() {
        if !PlusStore.isOffered || PlusStore.shared.isPlus { showTripCard = true } else { showPlus = true }
    }

    // MARK: - Layout

    /// 접힘: 한 줄. 펼침: 왼쪽 페이지(지도 고정 · 통계) + 오른쪽 페이지(날짜별 카드 · 사진)
    /// 세로로 세워 들면 위(요약 · 지도 · 통계) + 아래(날짜별 카드 · 사진)
    /// 펼친 화면에서는 오른쪽 · 아래에서 보고 있는 날의 경로가 지도에서 강조된다
    @ViewBuilder
    private var layout: some View {
        if isSpread {
            SpreadSplit(leftFraction: 0.45, topFraction: 0.45) {
                // 높은 쪽(왼쪽)은 위아래로, 낮은 쪽(세로로 세운 위)은 요약 · 지도를 나란히
                ViewThatFits(in: .vertical) {
                    summaryPage
                    summaryRow
                    ScrollView { summaryRow }
                        .scrollIndicators(.hidden)
                }
            } second: {
                SpreadPage(spacing: 20) {
                    dayCards
                    photos
                }
                .padding(.top, 16)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if !stops.isEmpty {
                        mapCard
                    } else {
                        UnconfirmedPlacesButton(blocks: unconfirmed)
                    }
                    if !entries.isEmpty { stats }
                    dayCards
                    photos
                }
                .padding(16)
            }
        }
    }

    /// 펼친 화면의 요약 페이지: 지도가 남은 높이를 다 쓴다
    private var summaryPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if !stops.isEmpty {
                spreadMap.frame(minHeight: 160)
            } else {
                Spacer(minLength: 0)
            }
            UnconfirmedPlacesButton(blocks: unconfirmed)
            if !entries.isEmpty { stats }
        }
        .padding(16)
    }

    /// 세로로 세운 위 페이지: 왼쪽에 제목 · 통계, 오른쪽에 지도
    private var summaryRow: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 16) {
                header
                UnconfirmedPlacesButton(blocks: unconfirmed)
                if !entries.isEmpty { stats }
            }
            .frame(width: 300, alignment: .leading)
            if !stops.isEmpty { spreadMap }
        }
        .padding(16)
    }

    /// 펼친 화면의 고정 지도: 남은 높이를 다 쓴다
    private var spreadMap: some View {
        RouteMap(stops: stops, showsLabels: false, highlightedGroup: focusedDay)
            .allowsHitTesting(false)
            .frame(maxHeight: .infinity)
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 8) {
                    Text(focusedDay.map { "Day \($0 + 1)" } ?? "전체 경로")
                        .font(LVFont.mono(12, .medium))
                        .foregroundStyle(Theme.ink)
                    Button("지도 크게 보기") { showMap = true }
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(.thinMaterial, in: .capsule)
                .padding(10)
            }
            .clipShape(.rect(cornerRadius: Theme.radius))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.border))
    }

    /// 오른쪽(세로면 아래) 페이지에서 보이는 날짜 카드 중 가장 위 = 보고 있는 날
    private var focusedDay: Int? {
        guard isSpread, visibleDays.count < trip.dayCount else { return nil }
        return visibleDays.min()
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(trip.displayEmoji).font(.system(size: 40))
            Text(trip.title)
                .font(LVFont.sans(26, .bold))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 4) {
                Text(trip.rangeText).font(LVFont.mono(13))
                Text("· \(trip.durationText)").font(LVFont.sans(13))
            }
            .foregroundStyle(Theme.muted)
        }
    }

    private var mapCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            RouteMap(stops: stops, showsLabels: false)
                .frame(height: 220)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 10) {
                FlowLayout(spacing: 8) {
                    ForEach(Array(trip.days.enumerated()), id: \.offset) { index, day in
                        if entriesByDate[day] != nil {
                            HStack(spacing: 5) {
                                Circle().fill(Theme.dayColor(index)).frame(width: 8, height: 8)
                                Text("Day \(index + 1)").font(LVFont.mono(11, .medium)).foregroundStyle(Theme.ink2)
                            }
                        }
                    }
                }
                HStack {
                    Text("다닌 곳 \(Set(stops.map(\.name)).count)곳")
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.ink2)
                    Spacer()
                    Button("지도 크게 보기") { showMap = true }
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(Theme.accent)
                }
                UnconfirmedPlacesButton(blocks: unconfirmed)
            }
            .padding(14)
        }
        .background(Theme.card)
        .clipShape(.rect(cornerRadius: Theme.radius))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.border))
    }

    private var stats: some View {
        let places = Set(entries.flatMap(\.places).map(\.name)).count
        let foods = entries.flatMap(\.foods).count
        var seen = Set<String>()
        let people = entries.flatMap(\.people).filter { seen.insert($0.name).inserted }
        let photoCount = entries.flatMap(\.photos).count

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                StatTile(value: "\(places)", label: "장소", bg: Theme.placeBg, fg: Theme.placeFg)
                StatTile(value: "\(foods)", label: "음식", bg: Theme.foodBg, fg: Theme.foodFg)
                StatTile(value: "\(people.count)", label: "사람", bg: Theme.personBg, fg: Theme.personFg)
                StatTile(value: "\(photoCount)", label: "사진", bg: Theme.chip, fg: Theme.ink2)
            }
            if !people.isEmpty {
                HStack(spacing: 6) {
                    Text("함께한 사람").font(LVFont.sans(12)).foregroundStyle(Theme.muted)
                    ForEach(people, id: \.self) { EntityChip(kind: .person, text: $0.name) }
                }
            }
        }
    }

    private var dayCards: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "날짜별 기록", trailing: "\(entries.count)/\(trip.dayCount)일")
            ForEach(Array(trip.days.enumerated()), id: \.offset) { index, day in
                NavigationLink {
                    DayScreen(date: day, showsTripLink: false)
                } label: {
                    TripDayCard(index: index, date: day, entry: entriesByDate[day])
                }
                .buttonStyle(.plain)
                .onScrollVisibilityChange(threshold: 0.6) { visible in
                    if visible { visibleDays.insert(index) } else { visibleDays.remove(index) }
                }
            }
        }
    }

    @ViewBuilder
    private var photos: some View {
        let all = entries.flatMap(\.photos)
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "사진 모아보기", trailing: "\(all.count)장")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                    ForEach(all, id: \.localIdentifier) { photo in
                        GeometryReader { proxy in
                            PhotoThumb(photo: photo, size: proxy.size.width)
                        }
                        .aspectRatio(1, contentMode: .fit)
                    }
                }
                // TODO(4단계): "그날 사진 전체" 토글 (PhotoKit)
            }
        }
    }
}

private struct StatTile: View {
    let value: String
    let label: String
    let bg: Color
    let fg: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(LVFont.sans(20, .bold))
            Text(label).font(LVFont.sans(12))
        }
        .foregroundStyle(fg)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(bg, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

private struct TripDayCard: View {
    let index: Int
    let date: Date
    let entry: DayEntry?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 4) {
                Text("Day")
                    .font(LVFont.mono(10, .medium))
                Text("\(index + 1)")
                    .font(LVFont.sans(20, .bold))
            }
            .foregroundStyle(Theme.dayColor(index))
            .frame(width: 44)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(date.koString("M월 d일 EEEE"))
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if let mood = entry?.mood?.emoji {
                        Text(mood).font(.system(size: 20))
                    }
                }
                if let entry {
                    if let summary = entry.summary {
                        Text(summary)
                            .font(LVFont.sans(14))
                            .foregroundStyle(Theme.ink2)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    if !entry.photos.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(entry.photos.prefix(4), id: \.localIdentifier) {
                                PhotoThumb(photo: $0, size: 52)
                            }
                        }
                    }
                } else {
                    Label("기록 없음 · 탭해서 기록하기", systemImage: "mic")
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .card(padding: 14)
        .opacity(entry == nil ? 0.8 : 1)
    }
}

#Preview {
    let container = SampleData.previewContainer
    let trip = try! container.mainContext.fetch(FetchDescriptor<Trip>(sortBy: [SortDescriptor(\.startDate)])).first!
    return NavigationStack {
        TripDetailScreen(trip: trip)
    }
    .environment(AppRouter())
    .modelContainer(container)
}
