//
//  TripSuggestViews.swift
//  Lavie
//
//  여행 만들기 B(기록된 날에서 고르기) · 빈 여행 탭 A(그림 + 한 줄) / C(자동 제안).
//  디자인 "여행 만들기 · 빈 여행 탭". 후보는 TripCandidates가 찾는다.
//

import SwiftData
import SwiftUI

// MARK: - 여행 만들기 B: 기록된 날에서 고르기

struct TripPickDaysView: View {
    let candidate: TripCandidate
    /// 직접 날짜 고르기 (A로)
    var onManual: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<Date> = []
    @State private var title = ""
    @State private var emoji = "✈️"

    private let emojis = ["✈️", "🌊", "🏔️", "🗼", "🚄", "🏕️", "🌸", "🍜", "🏝️", "🚗"]

    /// 고른 날의 처음 · 끝 (사이 날도 여행에 들어간다)
    private var range: (Date, Date)? {
        guard let first = picked.min(), let last = picked.max() else { return nil }
        return (first, last)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("집에서 멀리 있었던 날을 찾았어요")
                            .font(LVFont.sans(18, .bold))
                            .foregroundStyle(Theme.ink)
                        Text("여행으로 묶을 날을 골라 주세요.")
                            .font(LVFont.sans(14))
                            .foregroundStyle(Theme.ink2)
                    }
                    VStack(spacing: 8) {
                        ForEach(Array(candidate.days.enumerated()), id: \.element.id) { index, day in
                            dayRow(day, color: Theme.dayColor(index))
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("이름").font(LVFont.sans(13, .semibold)).foregroundStyle(Theme.muted)
                        TextField("예: 부산 2박 3일", text: $title)
                            .font(LVFont.sans(16))
                            .padding(12)
                            .background(Theme.card, in: .rect(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
                        ScrollView(.horizontal) {
                            HStack(spacing: 6) {
                                ForEach(emojis, id: \.self) { item in
                                    Button { emoji = item } label: {
                                        Text(item).font(.system(size: 24))
                                            .frame(width: 42, height: 42)
                                            .background(emoji == item ? Theme.chip : .clear, in: .rect(cornerRadius: 10))
                                            .overlay {
                                                if emoji == item { RoundedRectangle(cornerRadius: 10).stroke(Theme.ink2, lineWidth: 1.5) }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                    Button("직접 날짜 고르기", action: onManual)
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .padding(20)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) {
                Button("\(picked.count)일을 여행으로 묶기", action: save)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(picked.isEmpty || title.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Theme.background)
            }
            .navigationTitle("여행 만들기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
            }
        }
        .onAppear {
            picked = Set(candidate.days.map(\.date))
            title = candidate.suggestedTitle
        }
    }

    private func dayRow(_ day: TripCandidate.Day, color: Color) -> some View {
        let on = picked.contains(day.date)
        return Button {
            if on { picked.remove(day.date) } else { picked.insert(day.date) }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(on ? Theme.accent : Theme.line)
                VStack(alignment: .leading, spacing: 4) {
                    Text(day.date.koString("M.d E")).font(LVFont.mono(12, .medium)).foregroundStyle(Theme.ink2)
                    Text(day.summary).font(LVFont.sans(14)).foregroundStyle(Theme.ink).lineLimit(2)
                    if !day.reasons.isEmpty {
                        FlowLayout(spacing: 4) {
                            ForEach(day.reasons, id: \.self) { reason in
                                Text(reason)
                                    .font(LVFont.sans(11))
                                    .foregroundStyle(Theme.ink2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Theme.chip, in: .rect(cornerRadius: 6))
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Theme.card, in: .rect(cornerRadius: 14))
            .overlay(alignment: .leading) {
                color.frame(width: 4).clipShape(.rect(cornerRadius: 2)).padding(.vertical, 12)
            }
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? Theme.accent.opacity(0.5) : Theme.border))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func save() {
        guard let (start, end) = range else { return }
        modelContext.insert(Trip(title: title.trimmingCharacters(in: .whitespaces), emoji: emoji, startDate: start, endDate: end))
        dismiss()
    }
}

// MARK: - 빈 여행 탭 A: 그림 + 한 줄

struct TripsEmptyIntro: View {
    var onCreate: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            TripPinsArt().frame(width: 200, height: 150)
            VStack(spacing: 8) {
                Text("며칠의 기록을\n하나의 여행으로 묶어 보세요")
                    .font(LVFont.sans(20, .bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                Text("기간을 정하면 그동안의 하루 · 다닌 길 · 사진이 한곳에 모여요.")
                    .font(LVFont.sans(14))
                    .foregroundStyle(Theme.ink2)
                    .multilineTextAlignment(.center)
            }
            Button("여행 만들기", action: onCreate)
                .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.top, 40)
    }
}

/// 지도 카드 위 1 · 2 · 3일 핀을 점선으로 이은 그림 (디자인 200 × 150 기준)
private struct TripPinsArt: View {
    private static let green = Color(light: 0xEDF5EF, dark: 0x1F2D24)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 200, size.height / 150)
            context.translateBy(x: (size.width - 200 * scale) / 2, y: (size.height - 150 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            let card = Path(roundedRect: CGRect(x: 10, y: 14, width: 180, height: 122), cornerRadius: 18)
            context.fill(card, with: .color(Theme.card))
            var river = Path()
            river.move(to: CGPoint(x: 10, y: 92))
            river.addCurve(to: CGPoint(x: 120, y: 88), control1: CGPoint(x: 50, y: 80), control2: CGPoint(x: 80, y: 104))
            river.addCurve(to: CGPoint(x: 190, y: 80), control1: CGPoint(x: 160, y: 72), control2: CGPoint(x: 170, y: 70))
            context.drawLayer { layer in
                layer.clip(to: card)
                layer.stroke(river, with: .color(Self.green), lineWidth: 18)
            }
            context.stroke(card, with: .color(Theme.border), lineWidth: 1)
            var route = Path()
            route.move(to: CGPoint(x: 44, y: 104))
            route.addCurve(to: CGPoint(x: 128, y: 64), control1: CGPoint(x: 70, y: 60), control2: CGPoint(x: 100, y: 110))
            route.addCurve(to: CGPoint(x: 160, y: 46), control1: CGPoint(x: 156, y: 18), control2: CGPoint(x: 160, y: 50))
            context.stroke(route, with: .color(Theme.ink), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 6]))
            let pins = [CGPoint(x: 44, y: 104), CGPoint(x: 100, y: 86), CGPoint(x: 160, y: 46)]
            for (i, point) in pins.enumerated() {
                context.fill(Path(ellipseIn: CGRect(x: point.x - 10, y: point.y - 10, width: 20, height: 20)), with: .color(Theme.dayColor(i)))
                context.draw(Text("\(i + 1)").font(LVFont.mono(11)).foregroundStyle(.white), at: point)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 빈 여행 탭 C: 자동 제안

struct TripSuggestionCard: View {
    let candidate: TripCandidate
    var onDismiss: () -> Void

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                Text("최근 기록 중 여행 같은 날이 있어요")
                    .font(LVFont.sans(15, .bold))
                    .foregroundStyle(Theme.ink)
            }
            Text("\(candidate.suggestedTitle) · \(candidate.start.koString("M.d")) – \(candidate.end.koString("M.d"))")
                .font(LVFont.sans(14, .semibold))
                .foregroundStyle(Theme.ink2)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(candidate.days.prefix(4).enumerated()), id: \.element.id) { index, day in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(index + 1)일")
                            .font(LVFont.mono(11, .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.dayColor(index), in: .rect(cornerRadius: 5))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(day.summary).font(LVFont.sans(13)).foregroundStyle(Theme.ink).lineLimit(1)
                            if let reason = day.reasons.first {
                                Text(reason).font(LVFont.sans(11)).foregroundStyle(Theme.muted)
                            }
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Button("여행으로 묶기") {
                    modelContext.insert(Trip(title: candidate.suggestedTitle, emoji: "✈️", startDate: candidate.start, endDate: candidate.end))
                }
                .font(LVFont.sans(14, .semibold))
                .foregroundStyle(Theme.onInk)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background(Theme.ink, in: .capsule)
                Button("아니에요") { onDismiss() }
                    .font(LVFont.sans(14))
                    .foregroundStyle(Theme.ink2)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.accent.opacity(0.4), lineWidth: 1.5))
    }
}

// MARK: - 여행 만들기: 후보가 있으면 B, 없거나 "직접 날짜 고르기"면 A

struct TripCreateSheet: View {
    let candidate: TripCandidate?
    @State private var manual = false

    var body: some View {
        if let candidate, !manual {
            TripPickDaysView(candidate: candidate) { manual = true }
        } else {
            TripEditSheet(trip: nil, defaultStart: candidate?.start ?? .now)
        }
    }
}
