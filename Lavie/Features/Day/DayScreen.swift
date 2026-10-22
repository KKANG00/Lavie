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
            DayPager()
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

/// 하루 탭의 좌우 넘김: 어제 · 오늘 · 내일 세 쪽만 두고, 손을 떼면 미끄러지지 않고 바로 그날로 바뀐다.
/// 기본 가로 스크롤이라 사진 줄 · 세로 스크롤과의 제스처 우선순위는 시스템이 정한다.
private struct DayPager: View {
    @Environment(AppRouter.self) private var router
    @State private var position = ScrollPosition(idType: Date.self)
    @State private var landing = PageLanding()

    private var days: [Date] { (-1...1).map { router.selectedDate.adding(days: $0) } }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(days, id: \.self) { day in
                    DayScreen(date: day, isPaged: true)
                        .containerRelativeFrame(.horizontal)
                        // 옆 날은 넘길 때만 보이는 쪽이라 VoiceOver에서 뺀다
                        .accessibilityHidden(day != router.selectedDate)
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition($position)
        .scrollTargetBehavior(DayPagingBehavior(landing: landing))
        .scrollIndicators(.hidden)
        .onScrollPhaseChange { old, new, context in
            if new == .tracking || new == .interacting {
                landing.page = nil
            } else if old == .interacting {
                // 손을 뗀 순간 갈 쪽으로 바로 바꾼다. 감속(미끄러짐)은 가운데로 되돌리며 끊긴다
                settle(on: landing.page ?? page(at: context.geometry))
            } else if new == .idle {
                recenter()
            }
        }
        // 버튼(이전 · 다음 · 오늘)으로 날짜가 바뀌어도 가운데 쪽을 보여준다
        .onChange(of: router.selectedDate, initial: true) { recenter() }
    }

    /// 지금 보이는 쪽: 0 어제, 1 그날, 2 내일
    private func page(at geometry: ScrollGeometry) -> Int {
        let width = geometry.contentSize.width / 3
        guard width > 0 else { return 1 }
        return Int(((geometry.contentOffset.x + geometry.contentInsets.leading) / width).rounded())
    }

    private func settle(on page: Int) {
        let shift = min(max(page - 1, -1), 1)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if shift != 0 { router.selectedDate = router.selectedDate.adding(days: shift) }
            position.scrollTo(id: router.selectedDate)
        }
    }

    private func recenter() { settle(on: 1) }
}

/// 손을 뗄 때 paging이 고른 쪽을 기억해 둔다 (스크롤 단계 변화보다 먼저 불린다)
private nonisolated final class PageLanding: @unchecked Sendable {
    var page: Int?
}

/// 기본 paging과 같은 기준으로 쪽을 고르고, 고른 쪽을 PageLanding에 남긴다
private nonisolated struct DayPagingBehavior: ScrollTargetBehavior {
    let landing: PageLanding

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        PagingScrollTargetBehavior().updateTarget(&target, context: context)
        let width = context.contentSize.width / 3
        guard width > 0 else { return }
        landing.page = Int((target.rect.minX / width).rounded())
    }
}

struct DayScreen: View {
    let date: Date
    /// 하루 탭의 좌우 넘김 안에 있는지. 아니면 고정된 하루(여행 상세 · 모아보기 미리보기)
    var isPaged = false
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
    @State private var collapsed: Set<Slot> = []

    init(date: Date, showsTripLink: Bool = true, isPaged: Bool = false) {
        self.date = date.startOfDay
        self.showsTripLink = showsTripLink
        self.isPaged = isPaged
        let day = date.startOfDay
        _entries = Query(filter: #Predicate<DayEntry> { $0.date == day })
    }

    private var entry: DayEntry? { entries.first }
    private var trip: Trip? { trips.first { $0.contains(date) } }

    var body: some View {
        layout
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        #if DEBUG
        .onAppear {
            // 시뮬레이터 확인용: -LVRecord YES
            if UserDefaults.standard.bool(forKey: "LVRecord"), isPaged, date == router.selectedDate { showRecord = true }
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
                    .presentationDetents([.height(460), .large])
                    .presentationDragIndicator(.visible)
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
                    DaySummaryCard(entry: entry, onPickMood: { showMoodPicker = true }, onEditSong: { showSongEditor = true })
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
                    DaySummaryCard(entry: entry, onPickMood: { showMoodPicker = true }, onEditSong: { showSongEditor = true })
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
                onEdit: { editTarget = .existing($0) },
                onAdd: { editTarget = .new(slot) },
                onMove: { move($0, to: $1) },
                onDelete: { delete($0) }
            )
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text(date.koString("M월 d일 EEEE"))
                    .font(LVFont.sans(26, .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if let entry, !entry.blocks.isEmpty {
                    DayHeaderActions(entry: entry, onEditColor: { showColorSheet = true })
                }
                if !date.isToday, isPaged {
                    Button("오늘") { router.selectedDate = Date.now.startOfDay }
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(Theme.ink2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.chip, in: .capsule)
                }
            }
            if trip != nil || entry?.special != nil {
                HStack(spacing: 6) {
                    if let trip { tripBadge(trip) }
                    if let special = entry?.special {
                        SpecialBadge(special: special, onTap: { showSpecialSheet = true })
                    }
                }
            }
            if let entry, entry.special == nil, let suggestion = entry.specialSuggestion {
                SpecialSuggestionBanner(entry: entry, suggestion: suggestion, onOtherKind: { showSpecialSheet = true })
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

    // 기록이 없는 날엔 여행 만들기를 두지 않는다 (라비는 다녀온 뒤 기록하는 앱)
    private var emptyDay: some View {
        EmptyDayView(date: date)
            .padding(.top, 4)
    }

    private var bottomBar: some View {
        let hasContent = !(entry?.blocks.isEmpty ?? true)
        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    showRecord = true
                } label: {
                    Label(hasContent ? "더 기록하기" : "기록하기", systemImage: "square.and.pencil")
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
            if !hasContent {
                Text("글로 쓰기 · 말하기 모두 돼요")
                    .font(LVFont.sans(12))
                    .foregroundStyle(Theme.muted)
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
