//
//  RecordScreen.swift
//  Lavie
//
//  기록하기: 글로 쓰기(기본)/말하기 → 받아쓰기 + 개체 하이라이트(지난 기록 단어장) → 하루 정리하기
//  한 번에 정리할 수 있는 길이(InputCheck.maxLength)를 넘으면 정리를 막고 알린다. 글은 자르지 않는다.
//  오늘 정리 횟수(OrganizeQuota)가 한 번 남으면 알리고, 다 쓰면 저장만 하고 내일 정리한다.
//

import SwiftData
import SwiftUI

struct TranscriptEntity: Hashable {
    enum Kind { case place, food, person, music }

    let text: String
    let kind: Kind

    var background: Color {
        switch kind {
        case .place: Theme.placeBg
        case .food: Theme.foodBg
        case .person: Theme.personBg
        case .music: Theme.musicBg
        }
    }

    var foreground: Color {
        switch kind {
        case .place: Theme.placeFg
        case .food: Theme.foodFg
        case .person: Theme.personFg
        case .music: Theme.musicFg
        }
    }
}

struct RecordScreen: View {
    let date: Date
    /// 다시 작성하기: 저장하면 정리 못 한 원문을 새 글로 바꿔 정리한다. nil이면 보통 기록
    var rewrite: Rewrite?

    enum Rewrite {
        /// 우리 쪽 문제: 원문으로 채워 연다
        case keepText
        /// 입력 문제: 빈 화면으로 연다
        case blank
    }

    /// 글로 쓰기가 기본(왼쪽). 말하기는 오른쪽. 마지막에 쓴 방식을 기억한다
    enum Mode: String, CaseIterable {
        case text = "글로 쓰기"
        case voice = "말하기"
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isSpread) private var isSpread
    /// 하루 쪽에서 띄워도 접는 선은 창 기준으로
    @Environment(\.windowFoldPosture) private var fold
    @Query private var entries: [DayEntry]
    @State private var dayPhotos: [PhotoRef] = []

    @AppStorage("recordMode") private var mode: Mode = .text
    @State private var transcript = ""
    @State private var recorder = SpeechRecorder()
    /// 녹음을 시작할 때 이미 있던 내용. 받아쓴 말은 이 뒤에 붙는다
    @State private var recordBase = ""
    @State private var capturing = false
    @State private var timerTask: Task<Void, Never>?
    @State private var isEditingTranscript = false
    @State private var elapsed: TimeInterval = 0
    @FocusState private var editorFocused: Bool
    @State private var calendar = CalendarReminders()
    @State private var addedReminders: Set<String> = []
    @AppStorage("showCalendarReminders") private var showCalendarReminders = true
    /// 지난 기록에 나온 장소 · 음식 · 사람 · 노래 (긴 것부터)
    @State private var lexicon: [TranscriptEntity] = []
    /// 글로 쓰기 입력창 내용. 글자는 transcript와 같고, 하이라이트 색만 더해진다
    @State private var editorText = AttributedString()
    @State private var highlightTask: Task<Void, Never>?
    /// 닫기를 눌렀는데 쓴 글이 있으면 임시저장할지 묻는다
    @State private var confirmClose = false
    /// 무료 정리를 다 썼을 때 라비 플러스 시트 (이번 기록에서 한 번만)
    @State private var showPlus = false
    @State private var plusOffered = false
    /// 임시저장한 글로 채워 열었는지 (안내 한 줄)
    @State private var restoredDraft = false


    init(date: Date, rewrite: Rewrite? = nil) {
        self.date = date.startOfDay
        self.rewrite = rewrite
        let day = date.startOfDay
        _entries = Query(filter: #Predicate<DayEntry> { $0.date == day })
    }

    private var entry: DayEntry? { DayEntry.primary(of: entries) }
    private var isRecording: Bool { recorder.isRecording }
    private var isPreparing: Bool { if case .preparing = recorder.phase { true } else { false } }
    private var isAppending: Bool { !(entry?.blocks.isEmpty ?? true) }
    /// 동의했는데 오프라인: 보내지 않고 저장만 했다가 연결되면 정리한다
    private var waitsForConnection: Bool { OrganizeConsent.isAccepted && !NetworkMonitor.shared.isOnline }
    private var quota: OrganizeQuota { .shared }
    /// 동의했는데 오늘 정리 횟수를 다 씀: 저장만 하고 내일 정리한다
    private var waitsForQuota: Bool { OrganizeConsent.isAccepted && quota.isCapped(inFlight: DayOrganizer.shared.running.count) }
    private var isTooLong: Bool { InputCheck.isTooLong(transcript) }
    /// 한 줄 레이아웃에서 키보드로 쓰는 중 (입력창 높이를 지키려고 보조 줄을 접는다)
    private var isTypingWithKeyboard: Bool { editorFocused && (mode == .text || isEditingTranscript) }

    /// 지금 글에 나온 단어장 항목
    private var entities: [TranscriptEntity] {
        EntityLexicon.entities(in: transcript, lexicon: lexicon)
    }

    var body: some View {
        layout
        .environment(\.foldPosture, fold)
        .background(Theme.background)
        .sheet(isPresented: $showPlus, onDismiss: save) {
            // 구독하면 상한이 20번으로 올라가 바로 정리되고, "내일 정리할게요"면 저장만 한다 (둘 다 닫히면서 저장)
            PlusSheet(origin: .limit)
        }
        .alert("쓰던 기록을 임시저장할까요?", isPresented: $confirmClose) {
            Button("임시저장") { closeKeepingDraft() }
            Button("저장 안 함", role: .destructive) { closeDiscardingDraft() }
            Button("계속 쓰기", role: .cancel) {}
        } message: {
            Text("임시저장하면 이날 기록하기를 다시 열 때 이어서 쓸 수 있어요.")
        }
        .onDisappear {
            timerTask?.cancel()
            Task { await recorder.stop() }
        }
        .onChange(of: recorder.text) { _, text in
            guard capturing else { return }
            transcript = recordBase + text
            // 길이를 넘으면 받아쓰기를 멈춘다 (글은 그대로 두고 알린다)
            if InputCheck.isTooLong(transcript), timerTask != nil { stopRecording() }
        }
        .onChange(of: transcript) { _, text in
            // 받아쓰기 · 일정 추가처럼 입력창 밖에서 바뀐 글을 입력창에 맞춘다
            guard String(editorText.characters) != text else { return }
            var updated = AttributedString(text)
            EntityLexicon.highlight(&updated, entities: entities, baseColor: Theme.ink)
            editorText = updated
        }
        .onChange(of: editorText) { _, text in
            let plain = String(text.characters)
            if plain != transcript { transcript = plain }
            scheduleHighlight()
        }
        .onPermissionsChange {
            calendar.load(for: date)
            dayPhotos = PhotoLibrary.dayPhotos(for: date)
        }
        .task {
            if rewrite == .keepText, let pending = entry?.pendingInput { transcript = pending }
            if rewrite == nil, transcript.isEmpty, let draft = RecordDraft.load(for: date) {
                transcript = draft
                restoredDraft = true
            }
            #if DEBUG
            // 시뮬레이터 확인용: -LVRecordText "…" → 입력창을 채워 연다
            if transcript.isEmpty, let text = UserDefaults.standard.string(forKey: "LVRecordText") { transcript = text }
            // 시뮬레이터 확인용: -LVShowPlus YES → 라비 플러스 시트를 바로 연다
            if UserDefaults.standard.bool(forKey: "LVShowPlus") { plusOffered = true; showPlus = true }
            #endif
            lexicon = EntityLexicon.load(from: modelContext)
            if mode == .text { editorFocused = true }
            calendar.load(for: date)
            // 펼친 화면에서 참고용으로 보여 준다. 권한은 여기서 묻지 않는다(정리할 때 묻는다)
            dayPhotos = PhotoLibrary.dayPhotos(for: date)
        }
    }

    // MARK: - Layout

    /// 접힘: 한 줄. 펼침: 왼쪽 페이지(받아쓰기) + 오른쪽 페이지(일정 · 사진 · 찾은 것을 보며 떠올리기)
    /// 탁상 자세: 위(받아쓰기 · 정리하기) + 아래(쓰기 방식 · 녹음 · 일정 · 찾은 것)
    /// 배치만 바꾸므로 접고 펼쳐도 받아쓴 내용 · 녹음이 이어진다
    @ViewBuilder
    private var layout: some View {
        if fold?.isTabletop == true {
            FoldStack {
                VStack(spacing: 12) {
                    topBar
                    offlineNotice
                    transcriptCard
                    organizeButton
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
            } bottom: {
                ScrollView {
                    VStack(spacing: 16) {
                        modePicker
                        if mode == .voice { recorderBar }
                        calendarStrip
                        detectedChips
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                }
                .scrollIndicators(.hidden)
            }
            // 키보드는 아래 반쪽을 덮는다. 접는 선 위치는 그대로 둔다
            .ignoresSafeArea(.keyboard)
        } else if isSpread {
            Spread(leftFraction: 0.55) {
                VStack(spacing: 16) {
                    topBar
                    modePicker
                    offlineNotice
                    transcriptCard
                    if mode == .voice { recorderBar }
                    organizeButton
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
            } right: {
                SpreadPage {
                    Text("떠올려 보기")
                        .font(LVFont.sans(17, .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(minHeight: 44)
                        .padding(.top, 8)
                    calendarStrip
                    detectedChips
                    dayPhotoGrid
                    if !hasMemoryHints {
                        Text("이날 일정 · 사진이 여기에 보여요.\n보면서 이야기하면 하루가 더 잘 떠올라요.")
                            .font(LVFont.sans(14))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        } else {
            VStack(spacing: 16) {
                topBar
                modePicker
                offlineNotice
                // 키보드가 올라오면 입력창이 먼저 자리를 갖는다 (일정 · 찾은 것은 쓰는 동안 접어 둔다)
                transcriptCard
                    .layoutPriority(1)
                if !isTypingWithKeyboard {
                    calendarStrip
                    detectedChips
                }
                if mode == .voice { recorderBar }
                organizeButton
            }
            .animation(.snappy, value: isTypingWithKeyboard)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
    }

    private var organizeButton: some View {
        let disabled = transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRecording || isTooLong
        return VStack(spacing: 8) {
            Button(organizeTitle, action: organize)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(disabled)
                .opacity(disabled ? 0.4 : 1)
            if isTooLong {
                Text(InputCheck.tooLongMessage)
                    .font(LVFont.sans(12))
                    .foregroundStyle(Theme.record)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                quotaNote
            }
        }
    }

    /// 오늘 정리 횟수 (디자인 LimitA 1번): 한 번 남았을 때 · 다 썼을 때만
    @ViewBuilder
    private var quotaNote: some View {
        if OrganizeConsent.isAccepted, quota.isEnforced, !quota.isPlusUser, waitsForQuota || quota.remaining == 1 {
            let used = waitsForQuota ? quota.dailyLimit : quota.dailyLimit - 1
            HStack(spacing: 6) {
                QuotaDots(used: used, total: quota.dailyLimit)
                Text(waitsForQuota ? "오늘 정리는 여기까지예요 · 글은 저장돼요" : "오늘 정리는 한 번 남았어요")
            }
            .font(LVFont.sans(12))
            .foregroundStyle(Theme.muted)
            .accessibilityElement(children: .combine)
        }
    }

    private var organizeTitle: String {
        // 하루 정리에 동의하지 않았으면 보내지 않고 저장만 한다
        guard OrganizeConsent.isAccepted else { return "저장하기" }
        if waitsForQuota { return "저장하고 내일 정리하기" }
        if waitsForConnection { return "저장하고 연결되면 정리하기" }
        if rewrite != nil { return "다시 정리하기" }
        return isAppending ? "더해서 정리하기" : "하루 정리하기"
    }

    /// 오프라인 안내 (디자인 OfflineA 1번): 누르기 전에 알린다
    @ViewBuilder
    private var offlineNotice: some View {
        if waitsForConnection {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "icloud.slash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                Text("지금은 인터넷에 연결돼 있지 않아요. 글은 바로 저장되고, 연결되면 알아서 정리할게요.")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.ink2)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.chip, in: .rect(cornerRadius: 12))
            .accessibilityElement(children: .combine)
        }
    }

    private var hasMemoryHints: Bool {
        !dayPhotos.isEmpty || !entities.isEmpty || (showCalendarReminders && calendar.access != .denied)
    }

    /// 그날 찍은 사진 (펼친 화면 전용, 참고용)
    @ViewBuilder
    private var dayPhotoGrid: some View {
        if !dayPhotos.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(date.isToday ? "오늘" : "이날") 찍은 사진 \(dayPhotos.count)장")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                    ForEach(dayPhotos.prefix(30), id: \.localIdentifier) { photo in
                        GeometryReader { proxy in
                            PhotoThumb(photo: photo, size: proxy.size.width)
                        }
                        .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
    }

    // MARK: - Parts

    private var topBar: some View {
        HStack {
            Button {
                close()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("닫기")
            Spacer()
            Text(date.koString(rewrite != nil ? "M월 d일 다시 작성하기" : isAppending ? "M월 d일 더 기록하기" : "M월 d일 기록하기"))
                .font(LVFont.sans(15, .semibold))
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
    }

    private var modePicker: some View {
        HStack(spacing: 4) {
            ForEach(Mode.allCases, id: \.self) { item in
                Button {
                    stopRecording()
                    withAnimation(.snappy) { mode = item }
                    if item == .text { isEditingTranscript = true }
                } label: {
                    Text(item.rawValue)
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(mode == item ? Theme.ink : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(mode == item ? Theme.card : .clear, in: .rect(cornerRadius: 9))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.segment, in: .rect(cornerRadius: 12))
    }

    private var transcriptCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TagLabel(text: transcriptLabel)
                Spacer()
                lengthCounter
                if mode == .voice, !transcript.isEmpty, !isRecording {
                    Button(isEditingTranscript ? "완료" : "탭해서 고치기") {
                        isEditingTranscript.toggle()
                        editorFocused = isEditingTranscript
                    }
                    .font(LVFont.sans(12))
                    .foregroundStyle(Theme.muted)
                }
            }
            if isEditingTranscript || mode == .text {
                if mode == .text {
                    Text("오늘 있었던 일을 편하게 적어주세요")
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.muted)
                }
                TextEditor(text: $editorText)
                    .focused($editorFocused)
                    .font(LVFont.sans(16))
                    .lineSpacing(6)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 140)
                    .padding(8)
                    .background(Theme.background, in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
                    .overlay(alignment: .topLeading) {
                        if transcript.isEmpty {
                            Text("예: 아침엔 성수 카페에서 커피 마시고, 점심은 제육볶음 먹었어. 저녁에는 유진이 만나서 을지로 가서…")
                                .font(LVFont.sans(16))
                                .foregroundStyle(Theme.muted.opacity(0.7))
                                .padding(14)
                                .allowsHitTesting(false)
                        }
                    }
                if mode == .text {
                    Text("순서나 맞춤법은 신경 쓰지 마세요. 정리는 라비가 해요.")
                        .font(LVFont.sans(12))
                        .foregroundStyle(Theme.muted)
                }
            } else if case .preparing(let message) = recorder.phase {
                Spacer()
                VStack(spacing: 10) {
                    ProgressView()
                    Text(message)
                        .font(LVFont.sans(14))
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else if transcript.isEmpty {
                Spacer()
                Text("아래 버튼을 누르고\n친구한테 얘기하듯 말해 보세요")
                    .font(LVFont.sans(15))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    Text(highlighted)
                        .font(LVFont.sans(16))
                        .lineSpacing(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onTapGesture {
                            guard !isRecording else { return }
                            isEditingTranscript = true
                            editorFocused = true
                        }
                }
                .defaultScrollAnchor(.bottom)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.card, in: .rect(cornerRadius: Theme.radius))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.border))
    }

    /// 남은 길이 ("850 / 1,000"): 상한 가까이에서만
    @ViewBuilder
    private var lengthCounter: some View {
        if InputCheck.showsCounter(transcript) {
            Text(InputCheck.counterText(transcript))
                .font(LVFont.mono(12, isTooLong ? .semibold : .regular))
                .foregroundStyle(isTooLong ? Theme.record : Theme.muted)
                .monospacedDigit()
                .accessibilityLabel("\(InputCheck.length(transcript))자, 최대 \(InputCheck.maxLength)자")
        }
    }

    private var transcriptLabel: String {
        if restoredDraft { return "임시저장한 글" }
        if mode == .text { return "직접 쓰기" }
        if isRecording { return "받아쓰는 중" }
        return transcript.isEmpty ? "대기 중" : "받아쓴 내용"
    }

    private var highlighted: AttributedString {
        var result = AttributedString(transcript)
        EntityLexicon.highlight(&result, entities: entities, baseColor: Theme.ink)
        return result
    }

    /// 입력하다 잠깐 멈추면 색을 다시 칠한다. 한글 조합 중에 글을 바꾸면 조합이 끊겨서
    /// 매 글자마다 칠하지 않고, 색이 실제로 달라질 때만 바꾼다
    private func scheduleHighlight() {
        highlightTask?.cancel()
        highlightTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            var updated = editorText
            EntityLexicon.highlight(&updated, entities: entities, baseColor: Theme.ink)
            if updated != editorText { editorText = updated }
        }
    }

    /// 그날 캘린더 일정 리마인드. 탭하면 기록 내용에 추가된다
    @ViewBuilder
    private var calendarStrip: some View {
        if showCalendarReminders {
            switch calendar.access {
            case .notDetermined:
                Button {
                    Task {
                        await calendar.requestAccess()
                        calendar.load(for: date)
                    }
                } label: {
                    Label("\(date.isToday ? "오늘" : "이날") 캘린더 일정 불러오기", systemImage: "calendar")
                        .font(LVFont.sans(13, .medium))
                        .foregroundStyle(Theme.ink2)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(Theme.chip, in: .capsule)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .granted where !calendar.reminders.isEmpty:
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(date.isToday ? "오늘" : "이날") 일정 · 탭해서 추가")
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.muted)
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(calendar.reminders) { reminder in
                                reminderChip(reminder)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                EmptyView()
            }
        }
    }

    private func reminderChip(_ reminder: CalendarReminder) -> some View {
        let added = addedReminders.contains(reminder.id)
        return Button {
            add(reminder)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: added ? "checkmark" : "plus")
                    .font(.system(size: 11, weight: .bold))
                if let time = reminder.timeText {
                    Text(time).font(LVFont.mono(12, .medium))
                }
                Text(reminder.title)
                    .font(LVFont.sans(13, .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(added ? Theme.muted : Theme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(added ? Theme.chip : Theme.card, in: .capsule)
            .overlay(Capsule().stroke(added ? .clear : Theme.border))
        }
        .buttonStyle(.plain)
        .disabled(added || isRecording)
        .accessibilityLabel(added ? "\(reminder.insertText), 추가됨" : "\(reminder.insertText) 기록에 추가")
    }

    private func add(_ reminder: CalendarReminder) {
        let current = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        transcript = current.isEmpty ? reminder.insertText : current + "\n" + reminder.insertText
        addedReminders.insert(reminder.id)
    }

    @ViewBuilder
    private var detectedChips: some View {
        let count = { (kind: TranscriptEntity.Kind) in Set(entities.filter { $0.kind == kind }.map(\.text)).count }
        if !entities.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("찾은 것")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 6) {
                    // 나온 종류만 보여준다
                    if count(.place) > 0 {
                        CountChip(text: "장소 \(count(.place))", background: Theme.placeBg, foreground: Theme.placeFg)
                    }
                    if count(.food) > 0 {
                        CountChip(text: "음식 \(count(.food))", background: Theme.foodBg, foreground: Theme.foodFg)
                    }
                    if count(.person) > 0 {
                        CountChip(text: "사람 \(count(.person))", background: Theme.personBg, foreground: Theme.personFg)
                    }
                    if count(.music) > 0 {
                        CountChip(text: "음악 \(count(.music))", background: Theme.musicBg, foreground: Theme.musicFg)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var recorderBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                Button(action: toggleRecording) {
                    Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(Theme.record.opacity(isPreparing ? 0.5 : 1), in: .circle)
                }
                .disabled(isPreparing)
                .accessibilityLabel(isRecording ? "녹음 멈추기" : "녹음 시작")

                Waveform(isActive: isRecording, level: recorder.level)
                    .frame(height: 32)

                Text(elapsedText)
                    .font(LVFont.mono(14))
                    .foregroundStyle(isRecording ? Theme.record : Theme.muted)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Theme.card, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))

            if case .failed(let message) = recorder.phase {
                Text(message)
                    .font(LVFont.sans(12))
                    .foregroundStyle(Theme.record)
            }
        }
    }

    private var elapsedText: String {
        let s = Int(elapsed)
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    // MARK: - Actions

    private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    /// 기기 내 받아쓰기(SpeechRecorder). 이미 쓴 내용 뒤에 이어 붙인다
    private func startRecording() {
        isEditingTranscript = false
        editorFocused = false
        let current = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        recordBase = current.isEmpty ? "" : current + " "
        Task {
            capturing = true
            await recorder.start()
            guard recorder.isRecording else {
                capturing = false
                return
            }
            let start = Date.now
            let already = elapsed
            timerTask = Task {
                while !Task.isCancelled {
                    elapsed = already + Date.now.timeIntervalSince(start)
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        }
    }

    private func stopRecording() {
        guard isRecording else { return }
        timerTask?.cancel()
        timerTask = nil
        Task {
            await recorder.stop()
            transcript = recordBase + recorder.text
            capturing = false
        }
    }

    /// 닫기: 쓴 글이 없으면 바로 닫고, 있으면 임시저장할지 묻는다
    private func close() {
        if transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            RecordDraft.clear(for: date)
            dismiss()
        } else {
            confirmClose = true
        }
    }

    private func closeKeepingDraft() {
        timerTask?.cancel()
        RecordDraft.save(transcript, for: date)
        dismiss()
    }

    private func closeDiscardingDraft() {
        timerTask?.cancel()
        RecordDraft.clear(for: date)
        dismiss()
    }

    /// 무료 정리를 다 썼으면 저장 전에 라비 플러스를 한 번 보여 준다 ("내일 정리할게요"면 그대로 저장)
    private func organize() {
        if PlusStore.isOffered, waitsForQuota, !quota.isPlusUser, !plusOffered {
            plusOffered = true
            showPlus = true
            return
        }
        save()
    }

    /// 원문만 저장하고 바로 닫는다. 정리는 DayOrganizer가 백그라운드에서 한다
    private func save() {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !InputCheck.isTooLong(text) else { return }
        let day = entry ?? DayEntry.findOrCreate(date, in: modelContext)
        let kind: InputKind = mode == .voice ? .voice : .text
        let duration = mode == .voice ? elapsed : nil
        RecordDraft.clear(for: date)
        // 오늘 기록했으면 오늘 밤 알림은 뺀다
        Task { await DailyReminder.reschedule(in: modelContext) }
        if rewrite != nil, day.pendingInput != nil {
            DayOrganizer.shared.rewrite(day, text: text, kind: kind, audioDuration: duration)
        } else {
            DayOrganizer.shared.organize(day, text: text, kind: kind, audioDuration: duration)
        }
        dismiss()
    }
}

/// 오늘 정리 횟수 점 (쓴 만큼 진하게)
struct QuotaDots: View {
    let used: Int
    var total: Int = OrganizeQuota.freeLimit
    var color: Color = Theme.ink

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<total, id: \.self) { i in
                Circle()
                    .fill(i < used ? color : Theme.line)
                    .frame(width: 8, height: 8)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 녹음 중 파형. 마이크 입력 레벨에 따라 높이가 바뀐다
private struct Waveform: View {
    let isActive: Bool
    var level: Float = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !isActive)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<16, id: \.self) { i in
                    let h = isActive ? 6 + abs(sin(t * 3 + Double(i) * 0.7)) * (6 + Double(level) * 20) : 6
                    Capsule()
                        .fill(isActive ? Theme.ink : Theme.border)
                        .frame(width: 3, height: h)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    RecordScreen(date: .now)
        .modelContainer(SampleData.previewContainer)
}
