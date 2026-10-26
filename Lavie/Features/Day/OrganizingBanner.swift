//
//  OrganizingBanner.swift
//  Lavie
//
//  하루 보기 상단(날짜 아래): 정리 상태 카드.
//  - 정리 중: 진행 표시 + 원문 미리보기. 10초 · 20초가 지나면 기다려 달라는 문구로 바꾼다
//  - 실패: 디자인 FailA 카드. 우리 쪽 문제(다시 시도 · 다시 작성하기) / 입력 문제(다시 작성하기)
//  - 오프라인: 디자인 OfflineA 카드 ("연결되면 정리할게요" → 다시 연결되면 "정리하고 있어요")
//  - 오늘 정리 횟수를 다 씀: 디자인 LimitA 2번 카드 ("오늘 정리는 여기까지예요", 내일 다시 정리)
//  하루 정리에 동의하지 않았으면 오류 대신 쓴 글을 그대로 보여 주고, 첫 기록 뒤 한 번만 "정리해 볼까요?"를 묻는다.
//

import SwiftData
import SwiftUI

struct OrganizingBanner: View {
    @Bindable var entry: DayEntry
    /// 다시 작성하기 (우리 쪽 문제면 원문으로 채워, 입력 문제면 빈 기록 화면을 연다)
    var onRewrite: (RecordScreen.Rewrite) -> Void = { _ in }
    @AppStorage(OrganizeConsent.key) private var consent: OrganizeConsent = .notAsked
    private var organizer: DayOrganizer { .shared }

    var body: some View {
        if let text = entry.pendingInput {
            let running = organizer.isRunning(entry)
            // 정리를 꺼 둔 동안 쓴 글(실패 · 대기 표시 없음)은 켠 뒤에도 그대로 둔다. 정리는 다음 기록부터 · 원할 때 이 글만
            let isRaw = entry.organizeFailure == nil && entry.organizeError == nil
                && entry.awaitingConnection != true && entry.awaitingQuota != true
            if !running, consent != .accepted || isRaw {
                UnorganizedRecord(entry: entry, text: text)
            } else if running, organizer.isResumed(entry) {
                OfflineRecordCard(entry: entry, text: text, reconnecting: true)
            } else if running, entry.blocks.isEmpty {
                // 처음 정리: 진행 막대 + 쓴 글(아는 이름에 색), 아래 흐린 칸이 차례로 깜박인다 (디자인 정리 중 A)
                OrganizingTextCard(text: text, startedAt: organizer.startTime(of: entry))
            } else if running {
                // 더 기록하기: 이미 있는 칸 위에 한 줄 카드만
                progress(text: text, startedAt: organizer.startTime(of: entry), appending: true)
            } else if entry.awaitingQuota == true {
                QuotaRecordCard(entry: entry, text: text)
            } else if entry.awaitingConnection == true {
                OfflineRecordCard(entry: entry, text: text, reconnecting: false)
            } else {
                OrganizeFailureCard(entry: entry, text: text, onRewrite: onRewrite)
            }
        }
    }

    private func progress(text: String, startedAt: Date?, appending: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ProgressView()
                // 시작 시각은 DayOrganizer에 있어서 배너가 다시 보여도 이어서 센다
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let title = Self.progressTitle(elapsed: startedAt.map { context.date.timeIntervalSince($0) } ?? 0, appending: appending)
                    Text(title)
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .animation(.easeInOut, value: title)
                }
            }
            Text(text)
                .font(LVFont.sans(13))
                .foregroundStyle(Theme.muted)
                .lineLimit(2)
        }
        .card(padding: 14)
        .accessibilityElement(children: .contain)
    }
}

extension OrganizingBanner {
    /// 정리 중 문구: 오래 걸리면 안심시키는 말로
    static func progressTitle(elapsed: TimeInterval, appending: Bool = false) -> String {
        switch elapsed {
        case 20...: "거의 다 됐어요. 조금만 기다려 주세요!"
        case 10...: "오늘 하루가 알찼나 봐요. 꼼꼼히 정리하고 있어요."
        default: appending ? "기록을 추가하고 있어요…" : "하루를 정리하고 있어요…"
        }
    }
}

/// 처음 정리하는 중 (디자인 정리 중 A 위쪽): 문구 + 진행 막대 + 쓴 글 두 줄. 아래 흐린 칸은 DayScreen이 깐다.
/// 막대는 기다린 시간으로만 차오른다(실제 진행이 아니다, 결과는 한 번에 온다). 끝까지는 차지 않는다.
/// 쓴 글의 색은 기기 안 단어장(EntityLexicon)으로 칠한다
private struct OrganizingTextCard: View {
    let text: String
    let startedAt: Date?
    @Environment(\.modelContext) private var modelContext
    @State private var highlighted: AttributedString?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let elapsed = startedAt.map { context.date.timeIntervalSince($0) } ?? 0
            VStack(alignment: .leading, spacing: 10) {
                let title = OrganizingBanner.progressTitle(elapsed: elapsed)
                Text(title)
                    .font(LVFont.sans(15, .bold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .animation(.easeInOut, value: title)
                GeometryReader { proxy in
                    Capsule().fill(Theme.segment)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(LinearGradient(colors: Theme.dayDots, startPoint: .leading, endPoint: .trailing))
                                .frame(width: proxy.size.width * Self.progress(elapsed))
                                .animation(.linear(duration: 0.25), value: elapsed)
                        }
                }
                .frame(height: 4)
                .accessibilityHidden(true)
                Text(highlighted ?? AttributedString(text))
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.ink2)
                    .lineSpacing(3)
                    .lineLimit(2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border))
        }
        .task(id: text) {
            var colored = AttributedString(text)
            EntityLexicon.highlight(&colored, entities: EntityLexicon.entities(in: text, lexicon: EntityLexicon.load(from: modelContext)), baseColor: Theme.ink2)
            highlighted = colored
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("하루를 정리하고 있어요")
    }

    /// 기다린 시간 → 0…0.92. 처음엔 빠르게, 오래 걸리면 천천히 (보통 4초 안팎에 끝난다)
    static func progress(_ elapsed: TimeInterval) -> CGFloat {
        CGFloat(0.92 * (1 - exp(-max(0, elapsed) / 5)))
    }
}

/// 원문을 쓴 시각 ("21:42")
private func savedTime(_ entry: DayEntry) -> String? {
    entry.inputs.last.map { $0.createdAt.koString("HH:mm") }
}

/// "오늘 쓴 글 · 21:42": 한글은 산스, 시각은 모노 (모노 글꼴엔 한글이 없다)
private func metaLabel(_ label: String, time: String?) -> some View {
    (Text(label).font(LVFont.sans(12)) + Text(time.map { " · \($0)" } ?? "").font(LVFont.mono(12)))
        .foregroundStyle(Theme.muted)
}

/// 정리 상태 카드의 흰 바탕. tone을 주면 상태색 테두리(1.5pt)와 옅은 상태색 바탕으로 눈에 띄게 한다
private extension View {
    func statusCard(tone: Color? = nil, padding: EdgeInsets = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 18)
                    .fill(Theme.card)
                    .overlay(RoundedRectangle(cornerRadius: 18).fill((tone ?? .clear).opacity(0.05)))
            }
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(tone?.opacity(0.55) ?? Theme.border, lineWidth: tone == nil ? 1 : 1.5))
    }
}

/// 정리 못 한 글 버리기: 카드 오른쪽 위 휴지통 → 확인 후 원문까지 지운다 (실패 · 연결 대기 · 횟수 대기)
private struct DiscardButton: ViewModifier {
    @Bindable var entry: DayEntry
    var enabled: Bool
    @State private var confirm = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                if enabled {
                    Button { confirm = true } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 44, height: 44)
                    }
                    .padding(2)
                    .accessibilityLabel("쓴 글 지우기")
                }
            }
            .alert("쓴 글을 지울까요?", isPresented: $confirm) {
                Button("취소", role: .cancel) {}
                Button("지우기", role: .destructive) { DayOrganizer.shared.discard(entry) }
            } message: {
                Text("정리하지 않고 이 글을 지워요. 되돌릴 수 없어요.")
            }
    }
}

private extension View {
    func discardable(_ entry: DayEntry, enabled: Bool = true) -> some View {
        modifier(DiscardButton(entry: entry, enabled: enabled))
    }
}

/// 정리 실패 (디자인 FailA). 우리 쪽 문제면 다시 시도 · 다시 작성하기, 입력 문제면 다시 작성하기만
private struct OrganizeFailureCard: View {
    @Bindable var entry: DayEntry
    let text: String
    var onRewrite: (RecordScreen.Rewrite) -> Void
    @State private var expanded = false
    private var organizer: DayOrganizer { .shared }

    /// 이미 정리된 블록이 있으면 더 기록하기에서 실패한 것
    private var isAppend: Bool { !entry.blocks.isEmpty }
    private var group: OrganizeFailure.Group { (entry.failure ?? .unknown).group }
    private var tone: Color { group == .badInput ? Theme.noticeWarn : Theme.noticeFail }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: group == .badInput ? "text.magnifyingglass" : "exclamationmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(tone)
                    .frame(width: 30, height: 30)
                    .background(tone.opacity(0.12), in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.title)
                        .font(LVFont.sans(16, .bold))
                        .foregroundStyle(tone)
                    Text(group.message)
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.ink2)
                        .lineSpacing(3)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            rawPreview

            HStack(spacing: 8) {
                switch group {
                case .ourSide:
                    primaryButton("다시 시도", systemImage: "arrow.clockwise") { organizer.retry(entry) }
                    secondaryButton("다시 작성하기") { onRewrite(.keepText) }
                case .badInput:
                    primaryButton("다시 작성하기", systemImage: "square.and.pencil") { onRewrite(.blank) }
                }
            }
        }
        .statusCard(tone: tone)
        .discardable(entry)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("정리 상태")
    }

    /// 쓴 글 미리보기 (세 줄, 전체 보기로 펼침)
    private var rawPreview: some View {
        VStack(alignment: .leading, spacing: 4) {
            metaLabel(isAppend ? "더 기록한 글" : (entry.date.isToday ? "오늘 쓴 글" : "이날 쓴 글"), time: savedTime(entry))
            Text(text)
                .font(LVFont.sans(14))
                .foregroundStyle(Theme.ink)
                .lineSpacing(5)
                .lineLimit(expanded ? nil : 3)
                .textSelection(.enabled)
            if text.count > 90 || text.contains("\n") {
                Button(expanded ? "접기" : "전체 보기") {
                    withAnimation(.snappy) { expanded.toggle() }
                }
                .font(LVFont.sans(13, .semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 32)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.segment))
    }

    private func primaryButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(GapLabelStyle())
                .font(LVFont.sans(15, .semibold))
                .foregroundStyle(Theme.onInk)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(Theme.ink, in: .capsule)
        }
        .buttonStyle(.plain)
    }

    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(LVFont.sans(15, .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Theme.card, in: .capsule)
                .overlay(Capsule().stroke(Theme.line))
        }
        .buttonStyle(.plain)
    }
}

/// 아이콘과 글자 사이를 좁게
private struct GapLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 13, weight: .semibold))
            configuration.title
        }
    }
}

/// 오프라인이라 미뤄 둔 원문 (디자인 OfflineA 2 · 3번)
private struct OfflineRecordCard: View {
    @Bindable var entry: DayEntry
    let text: String
    /// 다시 연결돼서 정리하는 중
    let reconnecting: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if !reconnecting {
                    Image(systemName: "icloud.slash")
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(reconnecting ? "다시 연결됐어요 · 정리하고 있어요" : "연결되면 정리할게요")
            }
            .font(LVFont.sans(13, .semibold))
            .foregroundStyle(Theme.noticeWait)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.noticeWait.opacity(0.1), in: .capsule)
            .accessibilityAddTraits(.updatesFrequently)
            Text(text)
                .font(LVFont.sans(15))
                .foregroundStyle(reconnecting ? Theme.ink2 : Theme.ink)
                .lineSpacing(5)
                .lineLimit(reconnecting ? 2 : nil)
                .textSelection(.enabled)
            if !reconnecting {
                metaLabel("저장됨", time: savedTime(entry))
            }
        }
        .statusCard(tone: Theme.noticeWait, padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
        .discardable(entry, enabled: !reconnecting)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(entry.date.isToday ? "오늘 쓴 글" : "이날 쓴 글")
    }
}

/// 오늘 정리 횟수를 다 써서 미뤄 둔 원문 (디자인 LimitA 2번). 직접 칸에 넣기는 없다
private struct QuotaRecordCard: View {
    @Bindable var entry: DayEntry
    let text: String
    @State private var expanded = false
    @State private var showPlus = false

    private var isAppend: Bool { !entry.blocks.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    QuotaDots(used: OrganizeQuota.shared.dailyLimit, total: OrganizeQuota.shared.dailyLimit, color: Theme.noticeWarn)
                    Text("오늘 정리는 여기까지예요")
                        .font(LVFont.sans(16, .bold))
                        .foregroundStyle(Theme.noticeWarn)
                }
                Text(isAppend ? "더 쓴 글은 저장했어요." : "쓴 글은 저장했어요.")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.ink2)
                    .lineSpacing(3)
            }
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 4) {
                metaLabel(isAppend ? "더 기록한 글" : (entry.date.isToday ? "오늘 쓴 글" : "이날 쓴 글"), time: savedTime(entry))
                Text(text)
                    .font(LVFont.sans(14))
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(5)
                    .lineLimit(expanded ? nil : 3)
                    .textSelection(.enabled)
                if text.count > 90 || text.contains("\n") {
                    Button(expanded ? "접기" : "전체 보기") {
                        withAnimation(.snappy) { expanded.toggle() }
                    }
                    .font(LVFont.sans(13, .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 32)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.background, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.segment))

            HStack {
                Text("내일 다시 정리돼요")
                    .font(LVFont.sans(12))
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 8)
                if PlusStore.isOffered, !PlusStore.shared.isPlus {
                    Button("라비 플러스로 지금 정리") { showPlus = true }
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .statusCard(tone: Theme.noticeWarn)
        .discardable(entry)
        .sheet(isPresented: $showPlus) {
            PlusSheet(origin: .limit) {
                // 구독하면 상한이 올라가니 미뤄 둔 글을 바로 정리한다
                entry.awaitingQuota = nil
                DayOrganizer.shared.retry(entry)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("정리 상태")
    }
}

/// 정리하지 않은 기록 (디자인 C2 5번): 쓴 글 + (한 번만) 정리해 볼까요? 카드
private struct UnorganizedRecord: View {
    @Bindable var entry: DayEntry
    let text: String
    @Environment(\.modelContext) private var modelContext
    @AppStorage(OrganizeConsent.key) private var consent: OrganizeConsent = .notAsked
    @AppStorage(OrganizeConsent.promptAnsweredKey) private var promptAnswered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(entry.date.isToday ? "오늘 쓴 글" : "이날 쓴 글")
                    .font(LVFont.sans(11, .semibold))
                    .foregroundStyle(Theme.muted)
                Text(text)
                    .font(LVFont.sans(15))
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(5)
                    .textSelection(.enabled)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border))
            .accessibilityElement(children: .combine)

            if consent == .accepted {
                Button {
                    DayOrganizer.shared.retry(entry)
                } label: {
                    Label("이 글 정리하기", systemImage: "sparkles")
                }
                .font(LVFont.sans(14, .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Theme.card, in: .capsule)
                .overlay(Capsule().stroke(Theme.border))
            } else if !promptAnswered {
                prompt
            }
        }
    }

    private var prompt: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(Theme.dayDots.indices, id: \.self) { i in
                    Capsule().fill(Theme.dayDots[i]).frame(width: 18, height: 6)
                }
            }
            .accessibilityHidden(true)
            Text("정리해 볼까요?")
                .font(LVFont.sans(18, .bold))
                .foregroundStyle(Theme.ink)
            Text("방금 쓴 글을 아침부터 밤까지 다섯 칸에 나누고, 하루요약도 써 드려요.")
                .font(LVFont.sans(14))
                .foregroundStyle(Theme.ink2)
                .lineSpacing(5)
            Text("누르면 " + OrganizeDisclosure.sentence)
                .font(LVFont.sans(12))
                .foregroundStyle(Theme.muted)
                .lineSpacing(3)
            HStack(spacing: 8) {
                Button("동의하고 정리하기") {
                    promptAnswered = true
                    consent = .accepted
                    DayOrganizer.shared.retry(entry)
                }
                .font(LVFont.sans(15, .semibold))
                .foregroundStyle(Theme.onInk)
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .background(Theme.ink, in: .capsule)

                Button("괜찮아요") {
                    promptAnswered = true
                    if consent == .notAsked { consent = .declined }
                }
                .font(LVFont.sans(15, .semibold))
                .foregroundStyle(Theme.ink2)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
            }
            .padding(.top, 2)
            Text("한 번만 물어봐요. 나중엔 설정 › 하루 정리에서 켤 수 있어요.")
                .font(LVFont.sans(12))
                .foregroundStyle(Theme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.ink, lineWidth: 1.5))
        .accessibilityElement(children: .contain)
    }
}

/// 상태 카드 아래 (디자인 "흐린 뼈대"): 정리되면 채워질 시간대 섹션 모양을 흐리게, 아래로 갈수록 옅게.
/// 불러오는 중처럼 보이지 않게 움직임 없이 둔다. 누를 곳은 없다
struct PendingSlotRows: View {
    /// 정리 중: 칸이 아침부터 차례로 깜박인다 (기다리는 표시일 뿐 실제 채우는 순서는 아니다)
    var animating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let opacities: [Double] = [0.6, 0.46, 0.34, 0.24, 0.16]
    private static let barWidths: [CGFloat] = [0.62, 0.44, 0.54, 0.48, 0.58]
    private static let step: TimeInterval = 0.9

    var body: some View {
        if animating, !reduceMotion {
            TimelineView(.periodic(from: .now, by: Self.step)) { context in
                rows(active: Int(context.date.timeIntervalSinceReferenceDate / Self.step) % Slot.allCases.count)
            }
        } else {
            rows(active: nil)
        }
    }

    private func rows(active: Int?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(Slot.allCases.enumerated()), id: \.element) { index, slot in
                VStack(alignment: .leading, spacing: 6) {
                    Text(slot.title)
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(slot.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(slot.ink.opacity(0.13), in: .rect(cornerRadius: 6))
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Theme.card)
                        .frame(height: 36)
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                Capsule()
                                    .fill(Theme.ink.opacity(0.09))
                                    .frame(width: (proxy.size.width - 28) * Self.barWidths[index], height: 8)
                                    .frame(maxHeight: .infinity)
                                    .padding(.leading, 14)
                            }
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(slot.ink.opacity(active == index ? 0.45 : 0), lineWidth: 2)
                        }
                        .padding(7)
                        .background(slot.tint, in: .rect(cornerRadius: 14))
                }
                .opacity(active == index ? 0.85 : Self.opacities[index])
                .animation(.easeInOut(duration: 0.35), value: active)
            }
        }
        .padding(.top, 6)
        .accessibilityHidden(true)
    }
}
