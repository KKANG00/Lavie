//
//  OrganizingBanner.swift
//  Lavie
//
//  하루 보기 상단(날짜 아래): 정리 상태 카드.
//  - 정리 중: 진행 표시 + 원문 미리보기
//  - 실패: 디자인 FailA 카드 (다시 시도 · 글 고치고 다시 정리 · 직접 칸에 넣기)
//  - 오프라인: 디자인 OfflineA 카드 ("연결되면 정리할게요" → 다시 연결되면 "정리하고 있어요")
//  - 직접 넣기로 한 원문: 다 넣을 때까지 남겨 두는 카드
//  하루 정리에 동의하지 않았으면 오류 대신 쓴 글을 그대로 보여 주고, 첫 기록 뒤 한 번만 "정리해 볼까요?"를 묻는다.
//

import SwiftData
import SwiftUI

struct OrganizingBanner: View {
    @Bindable var entry: DayEntry
    /// 글 고치고 다시 정리 (기록 화면을 원문으로 채워 연다)
    var onRevise: () -> Void = {}
    @AppStorage(OrganizeConsent.key) private var consent: OrganizeConsent = .notAsked
    private var organizer: DayOrganizer { .shared }

    var body: some View {
        if let text = entry.pendingInput {
            let running = organizer.isRunning(entry)
            if !running, consent != .accepted {
                UnorganizedRecord(entry: entry, text: text)
            } else if running, organizer.isResumed(entry) {
                OfflineRecordCard(entry: entry, text: text, reconnecting: true)
            } else if running {
                progress(text: text)
            } else if entry.awaitingConnection == true {
                OfflineRecordCard(entry: entry, text: text, reconnecting: false)
            } else {
                OrganizeFailureCard(entry: entry, text: text, onRevise: onRevise)
            }
        } else if let note = entry.manualNote {
            ManualNoteCard(entry: entry, note: note)
        }
    }

    private func progress(text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ProgressView()
                Text("하루를 정리하고 있어요…")
                    .font(LVFont.sans(14, .semibold))
                    .foregroundStyle(Theme.ink)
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

/// 원문을 쓴 시각 ("21:42")
private func savedTime(_ entry: DayEntry) -> String? {
    entry.inputs.last.map { $0.createdAt.koString("HH:mm") }
}

/// "오늘 쓴 글 · 21:42": 한글은 산스, 시각은 모노 (모노 글꼴엔 한글이 없다)
private func metaLabel(_ label: String, time: String?) -> some View {
    (Text(label).font(LVFont.sans(12)) + Text(time.map { " · \($0)" } ?? "").font(LVFont.mono(12)))
        .foregroundStyle(Theme.muted)
}

/// 정리 상태 카드의 흰 바탕
private extension View {
    func statusCard(padding: EdgeInsets = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border))
    }
}

/// 정리 실패 (디자인 FailA). 첫 기록이면 큰 카드, 더 기록하기였으면 앞의 정리는 그대로 두고 한 줄 버튼
private struct OrganizeFailureCard: View {
    @Bindable var entry: DayEntry
    let text: String
    var onRevise: () -> Void
    @State private var expanded = false
    private var organizer: DayOrganizer { .shared }

    /// 이미 정리된 블록이 있으면 더 기록하기에서 실패한 것
    private var isAppend: Bool { !entry.blocks.isEmpty }
    private var cause: OrganizeFailure? { entry.failure }

    private var title: String {
        cause?.title ?? (isAppend ? "더 쓴 글을 아직 못 넣었어요" : "이번엔 정리를 못 했어요")
    }

    private var message: String {
        cause?.message ?? (isAppend ? "앞서 정리한 하루는 그대로예요. 더 쓴 글도 저장돼 있어요." : "쓴 글은 그대로 저장돼 있어요. 한 번 더 해 볼까요?")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isAppend ? 10 : 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 30, height: 30)
                    .background(Theme.chip, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(LVFont.sans(16, .bold))
                        .foregroundStyle(Theme.ink)
                    Text(message)
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.ink2)
                        .lineSpacing(3)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            rawPreview

            if isAppend {
                HStack(spacing: 8) {
                    retryButton
                    if cause?.editingHelps ?? true { secondaryButton("고치기", action: onRevise) }
                    linkButton("직접 넣기", chevron: false) { organizer.keepForManual(entry) }
                        .padding(.leading, 4)
                }
            } else {
                HStack(spacing: 8) {
                    retryButton
                    if cause?.editingHelps ?? true {
                        secondaryButton("글 고치고 다시 정리", action: onRevise)
                    } else {
                        linkButton("직접 칸에 넣기", chevron: false) { organizer.keepForManual(entry) }
                            .padding(.leading, 4)
                    }
                }
                if cause?.editingHelps ?? true {
                    linkButton("직접 칸에 넣을게요", chevron: true) { organizer.keepForManual(entry) }
                }
            }
        }
        .statusCard(padding: isAppend ? EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16) : EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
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

    private var retryButton: some View {
        Button {
            organizer.retry(entry)
        } label: {
            Label("다시 시도", systemImage: "arrow.clockwise")
                .labelStyle(GapLabelStyle())
                .font(LVFont.sans(15, .semibold))
                .foregroundStyle(.white)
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

    private func linkButton(_ title: String, chevron: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                if chevron {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                }
            }
            .font(LVFont.sans(14, .semibold))
            .foregroundStyle(Theme.ink2)
            .frame(minHeight: 32)
            .contentShape(.rect)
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
            Text(reconnecting ? "다시 연결됐어요 · 정리하고 있어요" : "연결되면 정리할게요")
                .font(LVFont.sans(13, .semibold))
                .foregroundStyle(reconnecting ? Slot.morning.ink : Theme.ink2)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(reconnecting ? Slot.morning.tint : Theme.chip, in: .capsule)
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
        .statusCard(padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(entry.date.isToday ? "오늘 쓴 글" : "이날 쓴 글")
    }
}

/// 직접 칸에 넣기로 한 원문: 보면서 칸의 + 로 넣고, 다 넣으면 닫는다
private struct ManualNoteCard: View {
    @Bindable var entry: DayEntry
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            metaLabel("쓴 글 · 보면서 칸에 넣어 보세요", time: nil)
            Text(note)
                .font(LVFont.sans(15))
                .foregroundStyle(Theme.ink)
                .lineSpacing(5)
                .textSelection(.enabled)
            HStack(spacing: 16) {
                Button("다 넣었어요") {
                    withAnimation(.snappy) {
                        entry.manualNote = nil
                        entry.touch()
                    }
                }
                .foregroundStyle(Theme.ink)
                Button("다시 정리해 볼게요") {
                    // 원문을 정리 대기로 돌려 다시 정리한다
                    entry.pendingInput = note
                    entry.manualNote = nil
                    DayOrganizer.shared.retry(entry)
                }
                .foregroundStyle(Theme.ink2)
            }
            .font(LVFont.sans(14, .semibold))
            .frame(minHeight: 32)
        }
        .statusCard(padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
        .accessibilityElement(children: .contain)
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

            if !promptAnswered {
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
                    DayOrganizer.shared.organizePending(in: modelContext)
                }
                .font(LVFont.sans(15, .semibold))
                .foregroundStyle(.white)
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

/// 정리 전 하루의 다섯 칸 (이름만, 낮게). 정리 중이면 채워질 자리를 막대로 보여 준다
struct PendingSlotRows: View {
    var loading = false

    var body: some View {
        VStack(spacing: loading ? 6 : 5) {
            ForEach(Array(Slot.allCases.enumerated()), id: \.element) { index, slot in
                HStack(spacing: 10) {
                    Text(slot.title)
                        .frame(width: loading ? 64 : nil, alignment: .leading)
                    if loading {
                        Capsule()
                            .fill(Theme.ink.opacity(0.1))
                            .frame(width: [140, 100, 120, 90, 110][index % 5], height: 8)
                    }
                }
                    .font(LVFont.sans(14, .semibold))
                    .foregroundStyle(slot.ink)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: loading ? 40 : 30, alignment: .leading)
                    .background(slot.tint, in: .rect(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(slot.ink.opacity(0.33), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    )
            }
        }
        .accessibilityHidden(true)
    }
}
