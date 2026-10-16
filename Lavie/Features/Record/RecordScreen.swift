//
//  RecordScreen.swift
//  Lavie
//
//  말로 기록하기: 말하기/글로 쓰기 → 받아쓰기 + 개체 하이라이트 → AI가 찾은 것 → 하루 정리하기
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

    enum Mode: String, CaseIterable {
        case voice = "말하기"
        case text = "글로 쓰기"
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isSpread) private var isSpread
    @Query private var entries: [DayEntry]
    @State private var dayPhotos: [PhotoRef] = []

    @State private var mode: Mode = .voice
    @State private var transcript = ""
    @State private var recorder = SpeechRecorder()
    /// 녹음을 시작할 때 이미 있던 내용. 받아쓴 말은 이 뒤에 붙는다
    @State private var recordBase = ""
    @State private var capturing = false
    @State private var timerTask: Task<Void, Never>?
    @State private var isEditingTranscript = false
    @State private var elapsed: TimeInterval = 0
    @State private var isParsing = false
    @State private var errorMessage: String?
    @FocusState private var editorFocused: Bool
    @State private var calendar = CalendarReminders()
    @State private var addedReminders: Set<String> = []
    @AppStorage("showCalendarReminders") private var showCalendarReminders = true

    private let parser: DayParser = DayParsers.make()

    init(date: Date) {
        self.date = date.startOfDay
        let day = date.startOfDay
        _entries = Query(filter: #Predicate<DayEntry> { $0.date == day })
    }

    private var entry: DayEntry? { entries.first }
    private var isRecording: Bool { recorder.isRecording }
    private var isPreparing: Bool { if case .preparing = recorder.phase { true } else { false } }
    private var isAppending: Bool { !(entry?.blocks.isEmpty ?? true) }

    /// TODO(2~3단계): 실제 개체는 AI 결과에서 받는다. 지금은 데모 원문에서만 하이라이트.
    private var entities: [TranscriptEntity] {
        SampleData.demoEntities.filter { transcript.contains($0.text) }
    }

    var body: some View {
        layout
        .background(Theme.background)
        .overlay { if isParsing { parsingOverlay } }
        .onDisappear {
            timerTask?.cancel()
            Task { await recorder.stop() }
        }
        .onChange(of: recorder.text) { _, text in
            if capturing { transcript = recordBase + text }
        }
        .task {
            calendar.load(for: date)
            // 펼친 화면에서 참고용으로 보여 준다. 권한은 여기서 묻지 않는다(정리할 때 묻는다)
            dayPhotos = PhotoLibrary.dayPhotos(for: date)
        }
        .alert("정리하지 못했어요", isPresented: .constant(errorMessage != nil)) {
            Button("확인") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Layout

    /// 접힘: 한 줄. 펼침: 왼쪽 페이지(받아쓰기) + 오른쪽 페이지(일정 · 사진 · 찾은 것을 보며 떠올리기)
    /// 배치만 바꾸므로 접고 펼쳐도 받아쓴 내용 · 녹음이 이어진다
    @ViewBuilder
    private var layout: some View {
        if isSpread {
            Spread(leftFraction: 0.55) {
                VStack(spacing: 16) {
                    topBar
                    modePicker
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
                        Text("이날 일정 · 사진이 여기에 보여요.\n보면서 말하면 하루가 더 잘 떠올라요.")
                            .font(LVFont.sans(14))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        } else {
            VStack(spacing: 16) {
                topBar
                modePicker
                transcriptCard
                calendarStrip
                detectedChips
                if mode == .voice { recorderBar }
                organizeButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
    }

    private var organizeButton: some View {
        Button(isAppending ? "더해서 정리하기" : "하루 정리하기", action: organize)
            .buttonStyle(PrimaryButtonStyle())
            .disabled(transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRecording || isParsing)
            .opacity(transcript.isEmpty || isRecording ? 0.4 : 1)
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
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("닫기")
            Spacer()
            Text(date.koString(isAppending ? "M월 d일 더 기록하기" : "M월 d일 기록하기"))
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
                TextEditor(text: $transcript)
                    .focused($editorFocused)
                    .font(LVFont.sans(16))
                    .lineSpacing(6)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Theme.background, in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
                    .overlay(alignment: .topLeading) {
                        if transcript.isEmpty {
                            Text("예: 아침엔 성수 카페, 점심은 제육볶음, 저녁엔 민지랑 을지로…")
                                .font(LVFont.sans(16))
                                .foregroundStyle(Theme.muted.opacity(0.7))
                                .padding(14)
                                .allowsHitTesting(false)
                        }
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
                Text("아래 버튼을 누르고\n오늘 있었던 일을 편하게 말해 보세요")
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

    private var transcriptLabel: String {
        if mode == .text { return "직접 쓰기" }
        if isRecording { return "받아쓰는 중" }
        return transcript.isEmpty ? "대기 중" : "받아쓴 내용"
    }

    private var highlighted: AttributedString {
        var result = AttributedString(transcript)
        result.foregroundColor = Theme.ink
        for entity in entities {
            var searchRange = result.startIndex..<result.endIndex
            while let range = result[searchRange].range(of: entity.text) {
                result[range].backgroundColor = entity.background
                result[range].foregroundColor = entity.foreground
                searchRange = range.upperBound..<result.endIndex
            }
        }
        return result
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
                    CountChip(text: "장소 \(count(.place))", background: Theme.placeBg, foreground: Theme.placeFg)
                    CountChip(text: "음식 \(count(.food))", background: Theme.foodBg, foreground: Theme.foodFg)
                    CountChip(text: "사람 \(count(.person))", background: Theme.personBg, foreground: Theme.personFg)
                    if count(.music) > 0 {
                        CountChip(text: "음악 \(count(.music))", background: Theme.musicBg, foreground: Theme.musicFg)
                    }
                    // TODO(4단계): PhotoKit 그날 사진 수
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
                .disabled(isPreparing || isParsing)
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

    private var parsingOverlay: some View {
        ZStack {
            Theme.background.opacity(0.85).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                Text(isAppending ? "기존 기록에 더하는 중…" : "하루를 정리하고 있어요…")
                    .font(LVFont.sans(15, .medium))
                    .foregroundStyle(Theme.ink2)
            }
        }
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

    private func organize() {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isParsing = true
        Task {
            do {
                let day = entry ?? {
                    let new = DayEntry(date: date)
                    modelContext.insert(new)
                    return new
                }()
                // 그날 사진: 처음이면 여기서 권한을 묻는다. 시각 · 대략 위치만 정리에 쓰고, 정리 후 블록에 붙인다
                if PhotoLibrary.access == .notDetermined { _ = await PhotoLibrary.requestAccess() }
                let dayPhotos = PhotoLibrary.dayPhotos(for: date)
                let context = DayContext.make(date: date, entry: day, newInput: text, photos: dayPhotos)
                let patch = try await parser.parse(context)
                day.inputs.append(RawInput(
                    createdAt: .now,
                    kind: mode == .voice ? .voice : .text,
                    text: text,
                    audioDuration: mode == .voice ? elapsed : nil
                ))
                DayComposer.apply(patch, to: day, context: context, resolver: SamplePlaceResolver())
                PhotoMatcher.attach(dayPhotos, to: day.blocks)
                await PhotoLibrary.fillThumbnails(in: day.blocks)
                isParsing = false
                dismiss()
            } catch {
                isParsing = false
                errorMessage = error.localizedDescription
            }
        }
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
