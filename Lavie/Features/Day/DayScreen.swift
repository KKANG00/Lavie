//
//  DayScreen.swift
//  Lavie
//
//  하루 보기: 날짜 → 하루 요약(기분 · 날씨 · 음악) → (여행 날만) 경로 지도 → 한 줄 요약 → 시간대 섹션 5개 → 말로 덧붙이기
//

import SwiftData
import SwiftUI

/// 하루 탭: 날짜 이동 + 설정 진입
struct DayTab: View {
    @Environment(AppRouter.self) private var router
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            DayScreen(date: router.selectedDate) { offset in
                // 날짜를 넘길 때는 애니메이션 없이 바로 바꾼다 (내용이 출렁거려 보여서)
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    router.selectedDate = router.selectedDate.adding(days: offset)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("이전 날", systemImage: "chevron.left") {
                        router.selectedDate = router.selectedDate.adding(days: -1)
                    }
                    Button("다음 날", systemImage: "chevron.right") {
                        router.selectedDate = router.selectedDate.adding(days: 1)
                    }
                    Button("설정", systemImage: "gearshape") { showSettings = true }
                }
            }
            .navigationDestination(for: Trip.self) { TripDetailScreen(trip: $0) }
            .sheet(isPresented: $showSettings) { SettingsScreen() }
        }
    }
}

struct DayScreen: View {
    let date: Date
    /// 날짜 이동(스와이프). nil이면 고정된 하루(여행 상세에서 들어온 경우)
    var onShiftDay: ((Int) -> Void)?
    var showsTripLink = true

    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var router
    @Environment(\.isSpread) private var isSpread
    @Query private var entries: [DayEntry]
    @Query(sort: \Trip.startDate) private var trips: [Trip]

    @State private var showRecord = false
    @State private var editTarget: BlockEditTarget?
    @State private var showMoodPicker = false
    @State private var showSongEditor = false
    @State private var showMap = false
    @State private var showTripSheet = false
    @State private var showSpecialSheet = false
    @State private var showColorSheet = false
    /// 좌우로 넘기는 중이면 블록 · 버튼 탭을 무시한다 (넘기다 시트가 열리던 문제)
    @State private var isSwiping = false
    @State private var collapsed: Set<Slot> = []

    init(date: Date, showsTripLink: Bool = true, onShiftDay: ((Int) -> Void)? = nil) {
        self.date = date.startOfDay
        self.showsTripLink = showsTripLink
        self.onShiftDay = onShiftDay
        let day = date.startOfDay
        _entries = Query(filter: #Predicate<DayEntry> { $0.date == day })
    }

    private var entry: DayEntry? { entries.first }
    private var trip: Trip? { trips.first { $0.contains(date) } }

    var body: some View {
        layout
        .background(Theme.background)
        .simultaneousGesture(swipeToChangeDay)
        .navigationBarTitleDisplayMode(.inline)
        #if DEBUG
        .onAppear {
            // 시뮬레이터 확인용: -LVRecord YES
            if UserDefaults.standard.bool(forKey: "LVRecord"), onShiftDay != nil { showRecord = true }
        }
        #endif
        .fullScreenCover(isPresented: $showRecord) {
            RecordScreen(date: date)
        }
        .sheet(item: $editTarget) { target in
            BlockEditSheet(target: target, date: date)
        }
        .sheet(isPresented: $showMoodPicker) {
            if let entry {
                MoodPickerSheet(entry: entry)
                    .presentationDetents([.height(300)])
            }
        }
        .sheet(isPresented: $showSongEditor) {
            if let entry {
                SongEditSheet(entry: entry)
                    .presentationDetents([.medium])
            }
        }
        .sheet(isPresented: $showMap) {
            RouteMapSheet(title: date.koString("M월 d일 다닌 곳"), stops: RouteStop.stops(for: entry?.places ?? []))
        }
        .sheet(isPresented: $showSpecialSheet) {
            if let entry {
                SpecialDaySheet(entry: entry)
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showColorSheet) {
            if let entry {
                DayColorSheet(entry: entry)
                    .presentationDetents([.height(300)])
            }
        }
        .sheet(isPresented: $showTripSheet) {
            TripEditSheet(trip: nil, defaultStart: date)
        }
    }

    // MARK: - Layout

    /// 접힘: 한 줄. 펼침: 왼쪽 페이지(요약 · 지도 · 사진) + 오른쪽 페이지(시간대 블록)
    /// 같은 DayScreen 안에서 배치만 바꾸므로 접고 펼쳐도 날짜 · 접은 시간대 · 시트 상태가 그대로다
    @ViewBuilder
    private var layout: some View {
        if isSpread, let entry, !entry.blocks.isEmpty {
            Spread {
                SpreadPage {
                    header
                    OrganizingBanner(entry: entry)
                    DaySummaryCard(entry: entry, onPickMood: tap { showMoodPicker = true }, onEditSong: tap { showSongEditor = true })
                    if trip != nil { routeCard(entry) }
                    DayPhotosSection(entry: entry)
                }
            } right: {
                SpreadPage {
                    slotSections(entry)
                }
                .safeAreaInset(edge: .bottom) { bottomBar }
            }
        } else {
            SpreadPage {
                header
                if let entry { OrganizingBanner(entry: entry) }
                if let entry, !entry.blocks.isEmpty {
                    DaySummaryCard(entry: entry, onPickMood: tap { showMoodPicker = true }, onEditSong: tap { showSongEditor = true })
                    // 경로 지도는 여행 날에만 (일상 날은 장소 칩으로 충분)
                    if trip != nil { routeCard(entry) }
                    slotSections(entry)
                    DayPhotosSection(entry: entry)
                        .padding(.top, 8)
                } else if entry?.pendingInput == nil {
                    emptyDay
                }
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
        }
    }

    @ViewBuilder
    private func slotSections(_ entry: DayEntry) -> some View {
        ForEach(Slot.allCases) { slot in
            SlotSection(
                slot: slot,
                blocks: entry.blocks(in: slot),
                isCollapsed: collapsed.contains(slot),
                onToggle: { toggle(slot) },
                onEdit: { block in tap { editTarget = .existing(block) }() },
                onAdd: tap { editTarget = .new(slot) },
                onMove: { move($0, to: $1) },
                onDelete: { delete($0) }
            )
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(date.koString("M월 d일 EEEE"))
                    .font(LVFont.sans(26, .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if let entry, !entry.blocks.isEmpty {
                    DayHeaderActions(entry: entry, onEditSpecial: tap { showSpecialSheet = true }, onEditColor: tap { showColorSheet = true })
                }
                if !date.isToday, onShiftDay != nil {
                    Button("오늘") { router.selectedDate = Date.now.startOfDay }
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(Theme.ink2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.chip, in: .capsule)
                }
            }
            if let entry, !entry.places.isEmpty {
                Text(routeSubtitle(entry))
                    .font(LVFont.sans(14))
                    .foregroundStyle(Theme.muted)
            }
            if trip != nil || entry?.special != nil {
                HStack(spacing: 6) {
                    if let trip { tripBadge(trip) }
                    if let special = entry?.special {
                        SpecialBadge(special: special, onTap: tap { showSpecialSheet = true })
                    }
                }
            }
            if let entry, entry.special == nil, let suggestion = entry.specialSuggestion {
                SpecialSuggestionBanner(entry: entry, suggestion: suggestion)
                    .padding(.top, 6)
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func tripBadge(_ trip: Trip) -> some View {
        let label = HStack(spacing: 6) {
            Text(trip.displayEmoji)
            Text(trip.title).font(LVFont.sans(13, .semibold))
            Text("Day \(trip.dayNumber(of: date) ?? 1)").font(LVFont.mono(12, .medium))
            if showsTripLink {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
            }
        }
        .foregroundStyle(Theme.tripColor(trip))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Theme.tripColor(trip).opacity(0.1), in: .capsule)

        if showsTripLink {
            NavigationLink(value: trip) { label }
                .accessibilityLabel("\(trip.title) 여행 보기")
        } else {
            label
        }
    }

    @ViewBuilder
    private func routeCard(_ entry: DayEntry) -> some View {
        let stops = RouteStop.stops(for: entry.places)
        if !stops.isEmpty {
            VStack(spacing: 0) {
                RouteMap(stops: stops, showsLabels: false)
                    .frame(height: 170)
                    .allowsHitTesting(false)
                HStack {
                    Text("다닌 곳 \(Set(entry.places.map(\.name)).count)곳")
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.ink2)
                    Spacer()
                    Button("지도 크게 보기") { showMap = true }
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.card)
            .clipShape(.rect(cornerRadius: Theme.radius))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.border))
        }
    }

    private var emptyDay: some View {
        VStack(spacing: 16) {
            EmptyStateCard(
                icon: "waveform",
                title: date.isToday ? "오늘 하루를 말해보세요" : "이날은 기록이 없어요",
                message: "있었던 일을 1~2분 편하게 말하면\n시간대별로 정리해 드릴게요."
            )
            if trip == nil {
                Button {
                    showTripSheet = true
                } label: {
                    Label("이날로 여행 만들기", systemImage: "suitcase")
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.ink2)
                }
            }
        }
        .padding(.top, 24)
    }

    private var bottomBar: some View {
        let hasContent = !(entry?.blocks.isEmpty ?? true)
        return HStack(spacing: 10) {
            Button {
                showRecord = true
            } label: {
                Label(hasContent ? "더 기록하기" : "기록하기", systemImage: "mic")
            }
            .buttonStyle(PrimaryButtonStyle())
            // 정리 중에 또 기록하면 두 정리가 같은 날에 겹친다
            .disabled(entry.map { DayOrganizer.shared.isRunning($0) } ?? false)
            .opacity(entry.map { DayOrganizer.shared.isRunning($0) } ?? false ? 0.5 : 1)

            if hasContent {
                Menu {
                    if trip == nil {
                        Button("여행에 추가", systemImage: "suitcase") { showTripSheet = true }
                    }
                    Button("공유 카드 만들기 (v1.1)", systemImage: "square.and.arrow.up") {}
                        .disabled(true)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 54, height: 54)
                        .background(Theme.card, in: .circle)
                        .overlay(Circle().stroke(Theme.border))
                }
                .accessibilityLabel("더 보기")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background {
            LinearGradient(colors: [Theme.background.opacity(0), Theme.background], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        }
    }

    // MARK: - Actions

    private var swipeToChangeDay: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard onShiftDay != nil, !isSwiping else { return }
                let dx = value.translation.width, dy = value.translation.height
                if abs(dx) > 12, abs(dx) > abs(dy) {
                    isSwiping = true
                    // 제스처가 취소돼 onEnded가 안 와도 탭이 영영 막히지 않게
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        isSwiping = false
                    }
                }
            }
            .onEnded { value in
                defer {
                    // 손을 뗀 직후 들어오는 버튼 탭까지 막고 풀어 준다
                    Task {
                        try? await Task.sleep(for: .milliseconds(300))
                        isSwiping = false
                    }
                }
                guard let onShiftDay else { return }
                let dx = value.translation.width, dy = value.translation.height
                guard abs(dx) > 80, abs(dx) > abs(dy) * 2 else { return }
                onShiftDay(dx < 0 ? 1 : -1)
            }
    }

    /// 넘기는 중이 아닐 때만 실행되는 탭 동작
    private func tap(_ action: @escaping () -> Void) -> () -> Void {
        { if !isSwiping { action() } }
    }

    private func routeSubtitle(_ entry: DayEntry) -> String {
        let places = entry.places
        var parts: [String] = []
        // 출발지 → 가장 늦게 들른 다른 곳 (집 → … → 집이면 마지막 외출지)
        if let first = places.first?.name, let last = places.last(where: { $0.name != first })?.name {
            parts.append("\(first) → \(last)")
        }
        parts.append("장소 \(Set(places.map(\.name)).count)곳")
        if !entry.photos.isEmpty { parts.append("사진 \(entry.photos.count)장") }
        return parts.joined(separator: " · ")
    }

    private func toggle(_ slot: Slot) {
        withAnimation(.snappy) {
            if collapsed.contains(slot) { collapsed.remove(slot) } else { collapsed.insert(slot) }
        }
    }

    private func move(_ block: Block, to slot: Slot) {
        withAnimation(.snappy) {
            block.slot = slot
            block.source = .user
            entry?.touch()
        }
    }

    private func delete(_ block: Block) {
        withAnimation(.snappy) {
            entry?.blocks.removeAll { $0.id == block.id }
            modelContext.delete(block)
            entry?.touch()
        }
    }
}

enum BlockEditTarget: Identifiable {
    case existing(Block)
    case new(Slot)

    var id: String {
        switch self {
        case .existing(let block): block.id.uuidString
        case .new(let slot): "new-\(slot.rawValue)"
        }
    }
}

#Preview {
    NavigationStack {
        DayScreen(date: .now)
    }
    .environment(AppRouter())
    .modelContainer(SampleData.previewContainer)
}
