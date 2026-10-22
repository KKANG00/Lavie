//
//  OrganizingBanner.swift
//  Lavie
//
//  하루 보기 상단: 정리 중이면 진행 표시 + 원문 미리보기, 실패했으면 다시 시도.
//  하루 정리에 동의하지 않았으면 오류 대신 쓴 글을 그대로 보여 주고, 첫 기록 뒤 한 번만 "정리해 볼까요?"를 묻는다.
//

import SwiftData
import SwiftUI

struct OrganizingBanner: View {
    @Bindable var entry: DayEntry
    @AppStorage(OrganizeConsent.key) private var consent: OrganizeConsent = .notAsked
    private var organizer: DayOrganizer { .shared }

    var body: some View {
        if let text = entry.pendingInput {
            let running = organizer.isRunning(entry)
            if !running, consent != .accepted {
                UnorganizedRecord(entry: entry, text: text)
            } else {
                progressOrRetry(text: text, running: running)
            }
        }
    }

    private func progressOrRetry(text: String, running: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if running {
                    ProgressView()
                    Text("하루를 정리하고 있어요…")
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.ink)
                } else {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Theme.record)
                    Text(entry.organizeError ?? "정리가 중간에 멈췄어요.")
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button("다시 시도") { organizer.retry(entry) }
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .background(Theme.ink, in: .capsule)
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

/// 정리 전 하루의 다섯 칸 (이름만, 낮게)
struct PendingSlotRows: View {
    var body: some View {
        VStack(spacing: 5) {
            ForEach(Slot.allCases) { slot in
                Text(slot.title)
                    .font(LVFont.sans(14, .semibold))
                    .foregroundStyle(slot.ink)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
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
