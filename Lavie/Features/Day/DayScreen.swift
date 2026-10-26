//
//  DayScreen.swift
//  Lavie
//
//  하루 보기: 날짜 → 하루 요약(기분 · 날씨 · 음악) → (여행 날만) 경로 지도 → 한 줄 요약 → 시간대 섹션 5개 → 말로 덧붙이기
//

import SwiftData
import SwiftUI
import TipKit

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
                    // 지난 하루를 남기는 앱이라 오늘 다음 날로는 가지 않는다
                    .disabled(router.selectedDate >= Date.now.startOfDay)
                    Button("설정", systemImage: "gearshape") { showSettings = true }
                }
            }
            .navigationDestination(for: Trip.self) { TripDetailScreen(trip: $0) }
            .sheet(isPresented: $showSettings) { SettingsScreen() }
        }
    }
}

/// 하루 탭의 좌우 넘김: 기본 paging 그대로. 어제 · 그날 · 내일 세 쪽만 두고,
/// 넘김이 멈추면(idle) 날짜를 바꾸고 애니메이션 없이 가운데로 되돌린다(같은 화면이라 보이지 않는다).
/// 기본 가로 스크롤이라 사진 줄 · 세로 스크롤과의 제스처 우선순위는 시스템이 정한다.
private struct DayPager: View {
    @Environment(AppRouter.self) private var router
    @State private var position = ScrollPosition(idType: Date.self)

    /// 그날 앞뒤 하루씩. 오늘 다음 날(앞날)은 만들지 않는다
    private var days: [Date] {
        let today = Date.now.startOfDay
        return (-1...1).map { router.selectedDate.adding(days: $0) }.filter { $0 <= today }
    }
    private var selectedIndex: Int { days.firstIndex(of: router.selectedDate) ?? 0 }

    var body: some View {
        // paging은 스크롤 뷰 전체 폭 단위로 넘기므로, 쪽 폭도 가로 안전 영역까지 포함한 전체 폭으로 맞춘다.
        // (Duo 펼침처럼 옆에 탭 막대가 있으면 안전 영역 폭만큼 다음 날이 비쳐 보였다)
        // 안전 영역은 각 쪽 안쪽 여백으로 돌려준다. 일반 iPhone 세로는 가로 안전 영역이 0이라 그대로다.
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            // 쪽이 제자리에 섰을 때의 원점. 넘기는 동안에도 접는 선(Duo 반쯤 접음)을 쪽 기준으로 고정한다
            let pageOrigin = CGPoint(x: proxy.frame(in: .global).minX - insets.leading, y: proxy.frame(in: .global).minY)
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(days, id: \.self) { day in
                        DayScreen(date: day, isPaged: true)
                            .safeAreaPadding(.leading, insets.leading)
                            .safeAreaPadding(.trailing, insets.trailing)
                            .frame(width: proxy.size.width + insets.leading + insets.trailing)
                            .foldSpace("dayPage", origin: pageOrigin)
                            // 옆 날은 넘길 때만 보이는 쪽이라 VoiceOver에서 뺀다
                            .accessibilityHidden(day != router.selectedDate)
                    }
                }
                .scrollTargetLayout()
            }
            .ignoresSafeArea(.container, edges: .horizontal)
        }
        .scrollPosition($position)
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .onScrollPhaseChange { _, new, context in
            if new == .idle { settle(on: page(at: context.geometry)) }
        }
        // 버튼(이전 · 다음 · 오늘)으로 날짜가 바뀌어도 가운데 쪽을 보여준다
        .onChange(of: router.selectedDate, initial: true) {
            // 앞날로 들어오면(모아보기 · 날짜가 바뀐 뒤) 오늘로
            if router.selectedDate > Date.now.startOfDay { router.selectedDate = Date.now.startOfDay }
            settle(on: selectedIndex)
        }
    }

    /// 지금 보이는 쪽 번호 (days 안)
    private func page(at geometry: ScrollGeometry) -> Int {
        let width = geometry.contentSize.width / CGFloat(max(days.count, 1))
        guard width > 0 else { return selectedIndex }
        return Int(((geometry.contentOffset.x + geometry.contentInsets.leading) / width).rounded())
    }

    private func settle(on page: Int) {
        let shift = min(max(page - selectedIndex, -1), 1)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if shift != 0 { router.selectedDate = router.selectedDate.adding(days: shift) }
            position.scrollTo(id: router.selectedDate)
        }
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
    @Environment(\.foldPosture) private var fold
    @Query private var entries: [DayEntry]
    @Query(sort: \Trip.startDate) private var trips: [Trip]

    @State private var showRecord = false
    /// 다시 작성하기로 연 기록 화면이면 그 방식
    @State private var rewriteMode: RecordScreen.Rewrite?
    @State private var editTarget: BlockEditTarget?
    @State private var showMoodPicker = false
    @State private var showSongEditor = false
    @State private var showMap = false
    @State private var showTripSheet = false
    @State private var showSpecialSheet = false
    private let moreTip = MoreMenuTip()
    private let shareTip = ShareCardTip()
    /// 이날이 여행 같은 날인지 (TripHint). 그런 날에만 "…" 버튼에 여행 팁을 띄운다
    @State private var looksLikeTrip = false
    @State private var showWipeConfirm = false
    @State private var showLayoutSheet = false
    @State private var showShareEditor = false
    @AppStorage(DayLayout.photosKey) private var showsPhotos = true
    private let firstRecordTip = FirstRecordTip()
    @State private var collapsed: Set<Slot> = []

    init(date: Date, showsTripLink: Bool = true, isPaged: Bool = false) {
        self.date = date.startOfDay
        self.showsTripLink = showsTripLink
        self.isPaged = isPaged
        let day = date.startOfDay
        _entries = Query(filter: #Predicate<DayEntry> { $0.date == day })
    }

    /// 하루 넘김으로 날짜가 바뀌면 모든 쪽을 맨 위로 (지난 날의 스크롤 위치를 들고 가지 않는다)
    private var pageResetKey: AnyHashable? { isPaged ? AnyHashable(router.selectedDate) : nil }

    private var entry: DayEntry? { DayEntry.primary(of: entries) }
    private var trip: Trip? { trips.first { $0.contains(date) } }

    var body: some View {
        layout
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        #if DEBUG
        .onAppear {
            // 시뮬레이터 확인용: -LVRecord YES
            if UserDefaults.standard.bool(forKey: "LVRecord"), isPaged, date == router.selectedDate { showRecord = true }
            // 시뮬레이터 확인용: -LVSeedRecord first|append → 그날에 지어낸 글을 기록하고 정리한다
            if isPaged, date == router.selectedDate, let seed = UserDefaults.standard.string(forKey: "LVSeedRecord") {
                SampleData.seedRecordOnce(date, append: seed == "append", in: modelContext)
            }
            // 시뮬레이터 확인용: -LVShareCard A|C|all → 공유 편집을 열고 카드 PNG를 쓴다
            if UserDefaults.standard.string(forKey: "LVShareCard") != nil, isPaged, date == router.selectedDate { showShareEditor = true }
        }
        #endif
        .sheet(isPresented: $showShareEditor) {
            if let entry { ShareEditorSheet(entry: entry) }
        }
        .sheet(isPresented: $showLayoutSheet) {
            DayLayoutSheet()
                .presentationDetents([.medium])
        }
        .alert("이날 기록을 지울까요?", isPresented: $showWipeConfirm) {
            Button("취소", role: .cancel) {}
            Button("기록 지우기", role: .destructive, action: wipeDay)
        } message: {
            Text("쓴 글 · 블록 · 하루요약 · 기분 · 음악 · 날씨가 모두 지워지고 되돌릴 수 없어요. 사진첩의 사진은 그대로예요.")
        }
        .fullScreenCover(isPresented: $showRecord) {
            RecordScreen(date: date, rewrite: rewriteMode)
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
            RouteMapSheet(title: date.koString("M월 d일 다닌 곳"), stops: entry.map { RouteStop.stops(for: $0) } ?? [])
        }
        .sheet(isPresented: $showSpecialSheet) {
            if let entry {
                SpecialDaySheet(entry: entry)
                    .presentationDetents([.height(460), .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showTripSheet) {
            TripEditSheet(trip: nil, defaultStart: date)
        }
    }

    // MARK: - Layout

    /// 접힘: 한 줄. 펼침 · 책 자세: 왼쪽 페이지(요약 · 지도 · 사진) + 오른쪽 페이지(시간대 블록)
    /// 탁상 자세(하루 탭만): 위는 한 줄 내용, 아래는 날짜 넘김 · 기록하기
    /// 같은 DayScreen 안에서 배치만 바꾸므로 접고 펼쳐도 날짜 · 접은 시간대 · 시트 상태가 그대로다
    @ViewBuilder
    private var layout: some View {
        if isPaged, fold?.isTabletop == true {
            FoldStack {
                SpreadPage(scrollsToTopOn: pageResetKey) { column }
            } bottom: {
                tabletopControls
            }
        } else if isSpread, let entry, !entry.blocks.isEmpty {
            Spread {
                SpreadPage(scrollsToTopOn: pageResetKey) {
                    header
                    OrganizingBanner(entry: entry, onRewrite: rewrite)
                    DaySummaryCard(entry: entry, showsTips: !isPaged || date == router.selectedDate, onPickMood: { showMoodPicker = true }, onEditSong: { showSongEditor = true })
                    if trip != nil { routeCard(entry) }
                    if showsPhotos { DayPhotosSection(entry: entry) }
                }
            } right: {
                SpreadPage(scrollsToTopOn: pageResetKey) {
                    slotSections(entry)
                }
                .safeAreaInset(edge: .bottom) { bottomBar }
            }
        } else {
            SpreadPage(scrollsToTopOn: pageResetKey) { column }
                .safeAreaInset(edge: .bottom) { bottomBar }
        }
    }

    /// 한 줄 배치의 내용
    @ViewBuilder
    private var column: some View {
        header
        if let entry { OrganizingBanner(entry: entry, onRewrite: rewrite) }
        if let entry, !entry.blocks.isEmpty {
            DaySummaryCard(entry: entry, showsTips: !isPaged || date == router.selectedDate, onPickMood: { showMoodPicker = true }, onEditSong: { showSongEditor = true })
            // 경로 지도는 여행 날에만 (일상 날은 장소 칩으로 충분)
            if trip != nil { routeCard(entry) }
            slotSections(entry)
            if showsPhotos {
                DayPhotosSection(entry: entry)
                    .padding(.top, 8)
            }
        } else if entry?.pendingInput == nil {
            emptyDay
        } else if entry != nil {
            // 정리 전 · 정리 중 · 실패 · 연결 기다림: 채워질 칸 모양을 흐리게 (정리 중이면 차례로 깜박임)
            PendingSlotRows(animating: entry.map { DayOrganizer.shared.isRunning($0) && !DayOrganizer.shared.isResumed($0) } ?? false)
        }
    }

    /// 탁상 자세 아래쪽: 날짜 넘김 + 기록하기 · 더 보기
    private var tabletopControls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                dayStepButton("이전 날", systemImage: "chevron.left", days: -1)
                Spacer()
                Text(date.koString("M월 d일 EEEE"))
                    .font(LVFont.sans(15, .semibold))
                    .foregroundStyle(Theme.ink2)
                Spacer()
                dayStepButton("다음 날", systemImage: "chevron.right", days: 1)
                    .disabled(date >= Date.now.startOfDay)
                    .opacity(date >= Date.now.startOfDay ? 0.4 : 1)
            }
            .padding(.horizontal, 16)
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func dayStepButton(_ title: String, systemImage: String, days: Int) -> some View {
        Button {
            router.selectedDate = router.selectedDate.adding(days: days)
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 54, height: 54)
                .background(Theme.card, in: .circle)
                .overlay(Circle().stroke(Theme.border))
        }
        .accessibilityLabel(title)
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
                onDelete: { delete($0) },
                placeTipBlockID: placeTipBlockID
            )
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                // 좁은 페이지(Duo 펼침 왼쪽)에서는 "12" · "일" 사이가 아니라 요일 앞에서 줄을 바꾼다
                ViewThatFits(in: .horizontal) {
                    Text(date.koString("M월 d일 EEEE"))
                        .lineLimit(1)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(date.koString("M월 d일"))
                        Text(date.koString("EEEE"))
                    }
                    .lineLimit(1)
                }
                .font(LVFont.sans(26, .bold))
                .foregroundStyle(Theme.ink)
                Spacer()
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
        let stops = RouteStop.stops(for: entry)
        Group {
            if stops.isEmpty {
                // 좌표가 하나도 없으면 지도 대신 확인 버튼만
                UnconfirmedPlacesButton(blocks: entry.placesToConfirm)
            } else {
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
                    if !entry.placesToConfirm.isEmpty {
                        UnconfirmedPlacesButton(blocks: entry.placesToConfirm)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 12)
                    }
                }
                .background(Theme.card)
                .clipShape(.rect(cornerRadius: Theme.radius))
                .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.border))
            }
        }
        // 좌표 없는 장소를 사진 위치 · 지도 검색으로 뒤에서 채운다 (예전 기록 포함)
        .task(id: entry.blocks.count) { PlaceLocator.shared.enqueue([entry]) }
    }

    // 기록이 없는 날엔 여행 만들기를 두지 않는다 (라비는 다녀온 뒤 기록하는 앱)
    private var emptyDay: some View {
        EmptyDayView(date: date)
            .padding(.top, 4)
    }

    private var bottomBar: some View {
        let hasContent = !(entry?.blocks.isEmpty ?? true)
        return HStack(spacing: 10) {
            Button {
                firstRecordTip.invalidate(reason: .actionPerformed)
                rewriteMode = nil
                showRecord = true
            } label: {
                Label(hasContent ? "더 기록하기" : "기록하기", systemImage: "square.and.pencil")
            }
            .buttonStyle(PrimaryButtonStyle())
            // 온보딩 직후 보고 있는 빈 날에만
            .popoverTip(isCurrentEmptyDay ? firstRecordTip : nil, arrowEdge: .bottom)
            // 정리 중에 또 기록하면 두 정리가 같은 날에 겹친다
            .disabled(entry.map { DayOrganizer.shared.isRunning($0) } ?? false)
            .opacity(entry.map { DayOrganizer.shared.isRunning($0) } ?? false ? 0.5 : 1)

            if hasContent || isDevBuild {
                Menu {
                    if hasContent {
                        if trip == nil {
                            Button("여행에 추가", systemImage: "suitcase") {
                                moreTip.invalidate(reason: .actionPerformed)
                                showTripSheet = true
                            }
                        }
                        Button("화면 꾸미기", systemImage: "slider.horizontal.3") { showLayoutSheet = true }
                        Button("하루 카드 만들기 (베타)", systemImage: "square.and.arrow.up") {
                            ShareCardTip().invalidate(reason: .actionPerformed)
                            showShareEditor = true
                        }
                        Button("기록 지우기", systemImage: "trash", role: .destructive) {
                            showWipeConfirm = true
                        }
                        .disabled(entry.map { DayOrganizer.shared.isRunning($0) } ?? false)
                    }
                    #if DEBUG
                    Button("테스트 기록 넣기 (개발용)", systemImage: "hammer") {
                        SampleData.fillTestDay(date, in: modelContext)
                    }
                    #endif
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 54, height: 54)
                        .background(Theme.card, in: .circle)
                        .overlay(Circle().stroke(Theme.border))
                }
                .accessibilityLabel("더 보기")
                // 넘김용 옆 날 쪽에서는 팁을 띄우지 않는다
                .popoverTip(!hasContent || (isPaged && date != router.selectedDate) ? nil : moreMenuTip, arrowEdge: .bottom)
                .task(id: entry?.updatedAt) {
                    guard hasContent else { return }
                    updateTipEligibility()
                }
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

    /// 개발용 메뉴(테스트 기록 넣기)를 보여줄지
    private var isDevBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    /// 다시 작성하기: 우리 쪽 문제면 원문으로 채워, 입력 문제면 빈 기록 화면을 연다
    private func rewrite(_ mode: RecordScreen.Rewrite) {
        rewriteMode = mode
        showRecord = true
    }

    /// 기록 지우기: 그날 기록을 모두 지우고 빈 날 화면으로 둔다
    private func wipeDay() {
        guard let entry else { return }
        withAnimation(.snappy) { entry.wipe(in: modelContext) }
    }

    /// 장소 확인 팁을 띄울 블록: 보고 있는 날의 첫 "?" 장소 하나만
    private var placeTipBlockID: UUID? {
        guard !isPaged || date == router.selectedDate else { return nil }
        return entry?.orderedBlocks.first { $0.place?.needsConfirmation == true }?.id
    }

    /// "…" 버튼 팁: 여행 같은 날이고 아직 여행이 아니면 여행 팁, 아니면 공유 카드 팁 (각각 한 번만)
    private var moreMenuTip: (any Tip)? {
        if looksLikeTrip, trip == nil, moreTip.shouldDisplay { return moreTip }
        return shareTip.shouldDisplay ? shareTip : nil
    }

    /// 팁 조건: 이날이 여행 같은지 · 기록한 날 수(특별한 날 팁 2일+, 공유 카드 팁 3일+ 또는 특별한 날)
    private func updateTipEligibility() {
        // special은 Codable 값이라 #Predicate로 거를 수 없다(SQL로 못 바꿔 크래시) → 불러와서 거른다
        let entries = (try? modelContext.fetch(FetchDescriptor<DayEntry>())) ?? []
        let days = entries.filter { !$0.blocks.isEmpty }.count
        SpecialDayTip.recordedDays = days
        ShareCardTip.isEligible = days >= 3 || entries.contains { $0.special != nil }
        if let entry { looksLikeTrip = TripHint.looksLikeTrip(entry, others: entries) }
    }

    private var isCurrentEmptyDay: Bool {
        (!isPaged || date == router.selectedDate) && (entry?.blocks.isEmpty ?? true) && entry?.pendingInput == nil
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
