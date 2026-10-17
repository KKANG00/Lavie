//
//  OrganizingBanner.swift
//  Lavie
//
//  하루 보기 상단: 정리 중이면 진행 표시 + 원문 미리보기, 실패했으면 다시 시도.
//

import SwiftUI

struct OrganizingBanner: View {
    @Bindable var entry: DayEntry
    private var organizer: DayOrganizer { .shared }

    var body: some View {
        if let text = entry.pendingInput {
            let running = organizer.isRunning(entry)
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
}
