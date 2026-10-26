//
//  OrganizeDemoCard.swift
//  Lavie
//
//  온보딩 2번 "정리하면 이렇게 돼요" 데모 (디자인 C2 스토리보드).
//  시계는 하나: TimelineView 안에서 t = 경과 ms % 9800, 모든 상태를 t에서 바로 계산한다.
//  예시 문장 · 결과는 고정 문자열이다(결과는 이 문장을 실제로 정리해 본 것에서 골랐다). 실제로 보내지 않고 사용자 데이터도 쓰지 않는다.
//  움직임 줄이기에서는 정리 전 → 후 한 장(정적)을 보여 준다.
//

import SwiftUI

struct OrganizeDemoCard: View {
    /// 화면에 보이고 앱이 활성일 때만 재생
    var isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    static let loop: Double = 9800
    static let height: CGFloat = 418

    var body: some View {
        Group {
            if reduceMotion {
                DemoFrame(t: 9000, isStatic: true)
            } else {
                TimelineView(.animation(paused: !isPlaying)) { context in
                    DemoFrame(t: elapsed(at: context.date), isStatic: false)
                }
                .contentShape(.rect)
                // 탭하면 처음부터 다시
                .onTapGesture { start = .now }
            }
        }
        .frame(maxWidth: .infinity)
        // 움직임 줄이기(정적 한 장)는 내용만큼 늘려서 글이 말줄임으로 잘리지 않게 한다
        .frame(height: reduceMotion ? nil : Self.height)
        .background(Theme.card, in: .rect(cornerRadius: 20))
        .clipShape(.rect(cornerRadius: 20))
        // 설명 카드와 구분되게 예시 영역을 강조색 테두리 + 옅은 그림자로 띄운다
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.accent.opacity(0.55), lineWidth: 1.5))
        .shadow(color: Theme.accent.opacity(0.16), radius: 12, y: 4)
        .onChange(of: isPlaying) { _, playing in
            if playing { start = .now }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("정리 예시. 아침에 한강 러닝, 점심엔 하늘이랑 떡볶이, 오후엔 카페에서 수다와 책, 저녁엔 카레, 밤에 슬픈 영화를 봤다는 글이 다섯 시간대로 나뉘고 하루요약이 채워져요.")
    }

    private func elapsed(at date: Date) -> Double {
        (date.timeIntervalSince(start) * 1000).truncatingRemainder(dividingBy: Self.loop)
    }
}

// MARK: - 한 장면 (t에서 계산)

private struct DemoFrame: View {
    let t: Double
    let isStatic: Bool

    var body: some View {
        VStack(spacing: 8) {
            VStack(spacing: 8) {
                if isStatic {
                    staticTop
                } else {
                    liveTop
                }
                VStack(spacing: 5) {
                    ForEach(Array(DemoScript.rows.enumerated()), id: \.offset) { i, row in
                        slotRow(row, index: i)
                    }
                }
                if isStatic { staticSummary }
                Spacer(minLength: 0)
            }
            .opacity(contentOpacity)

            HStack(spacing: 8) {
                Text(caption)
                    .font(LVFont.sans(12, .semibold))
                    .foregroundStyle(Theme.ink2)
                Spacer(minLength: 0)
                Text("예시")
                    .font(LVFont.mono(10.5, .medium))
                    .foregroundStyle(Theme.ink2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Theme.chip, in: .rect(cornerRadius: 5))
            }
            .frame(height: 18)
        }
        .padding(12)
    }

    // MARK: 위: 입력창 → 하루요약

    private var liveTop: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 8) {
                Text(typedText)
                    .font(LVFont.sans(13))
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .frame(height: 118, alignment: .topLeading)
                    .background(Theme.background, in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
                Text("하루 정리하기")
                    .font(LVFont.sans(14, .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(typedCount == 0 ? Color(hex: 0xC9C7BF) : Theme.ink, in: .capsule)
                    .scaleEffect(buttonScale)
            }
            .opacity(1 - inputOut)
            .offset(y: -8 * inputOut)

            let result = Ease.out(progress(6850, 320))
            VStack(alignment: .leading, spacing: 5) {
                Text("하루요약")
                    .font(LVFont.sans(11, .semibold))
                    .foregroundStyle(Theme.muted)
                Text(DemoScript.summary)
                    .font(LVFont.sans(15, .medium))
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(3)
                HStack(spacing: 10) {
                    let mood = Ease.spring(0.3, 0.55, t - 7250)
                    Text("🥹")
                        .font(.system(size: 18))
                        .frame(width: 32, height: 32)
                        .background(Theme.chip, in: .rect(cornerRadius: 10))
                        .opacity(Ease.out(progress(7250, 150)))
                        .scaleEffect(0.6 + 0.4 * mood)
                    HStack(spacing: 5) {
                        Image(systemName: "sun.max")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color(hex: 0xC08A00))
                        Text("맑음 18°")
                            .font(LVFont.sans(13, .semibold))
                            .foregroundStyle(Theme.ink2)
                    }
                    .opacity(Ease.out(progress(7450, 240)))
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 154, maxHeight: 154, alignment: .topLeading)
            .background(Theme.card, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
            .opacity(result)
            .offset(y: 8 * (1 - result))
        }
        .frame(height: 162, alignment: .top)
    }

    private var staticTop: some View {
        VStack(spacing: 6) {
            Text(highlighted(count: DemoScript.length, caret: false))
                .font(LVFont.sans(12.5))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Theme.background, in: .rect(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
            HStack(spacing: 6) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 11, weight: .bold))
                Text("하루 정리하기")
                    .font(LVFont.sans(11.5, .semibold))
            }
            .foregroundStyle(Theme.muted)
        }
    }

    private var staticSummary: some View {
        HStack(spacing: 10) {
            Text("🥹")
                .font(.system(size: 18))
                .frame(width: 32, height: 32)
                .background(Theme.chip, in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 1) {
                Text("하루요약 · 맑음 18°")
                    .font(LVFont.sans(10.5, .semibold))
                    .foregroundStyle(Theme.muted)
                Text(DemoScript.summary)
                    .font(LVFont.sans(13, .medium))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }

    // MARK: 다섯 칸

    private func slotRow(_ row: DemoScript.Row, index i: Int) -> some View {
        let start = 5150 + 300 * Double(i)
        let filled = isStatic ? 1 : Ease.out(progress(start, 150))
        let blockOpacity = isStatic ? 1 : Ease.out(progress(start, 260))
        let drop = isStatic ? 1 : Ease.spring(0.38, 0.72, t - start)
        return HStack(spacing: 8) {
            Text(row.slot.title)
                .font(LVFont.sans(12.5, .semibold))
                .foregroundStyle(row.slot.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 54, alignment: .leading)
            ZStack(alignment: .leading) {
                Text(row.slot.emptyQuestion)
                    .font(LVFont.sans(12.5))
                    .foregroundStyle(Theme.muted)
                    .opacity(1 - filled)
                Text(row.block)
                    .font(LVFont.sans(12.5, .medium))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(Theme.card, in: .rect(cornerRadius: 7))
                    .shadow(color: Theme.ink.opacity(0.08), radius: 1, y: 1)
                    .opacity(blockOpacity)
                    .offset(y: -14 * (1 - drop))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(row.slot.tint, in: .rect(cornerRadius: 11))
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(row.slot.ink.opacity(0.33 * (1 - filled)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
    }

    // MARK: 타이밍

    /// 0…1: start부터 duration ms 동안
    private func progress(_ start: Double, _ duration: Double) -> Double {
        min(max((t - start) / duration, 0), 1)
    }

    /// 지금까지 쓴 글자 수. 글자당 ≈53ms에 ±15ms 흔들림
    private var typedCount: Int {
        let n = DemoScript.length
        let step = 3400 / Double(n)
        var count = 0
        for i in 0..<n {
            let jitter = Double((i * 37) % 31) - 15
            let at = min(400 + Double(i + 1) * step + jitter, 3800)
            if t >= at { count += 1 } else { break }
        }
        return count
    }

    private var caretOn: Bool {
        let typing = t >= 400 && t < 3800
        return t < 4600 && (typing || Int(t / 500) % 2 == 0)
    }

    private var typedText: AttributedString {
        let count = typedCount
        if count == 0 {
            var caret = AttributedString("|")
            caret.foregroundColor = Theme.ink.opacity(caretOn ? 1 : 0)
            var placeholder = AttributedString("오늘 있었던 일을 편하게 적어 주세요")
            placeholder.foregroundColor = Color(hex: 0x9B9B95)
            return caret + placeholder
        }
        return highlighted(count: count, caret: true)
    }

    /// 앞에서 count 글자까지. 장소 · 음식 · 사람은 3900 + 120·i에 색이 든다
    private func highlighted(count: Int, caret: Bool) -> AttributedString {
        var result = AttributedString()
        var left = count
        var k = 0
        for segment in DemoScript.segments {
            let shown = String(segment.text.prefix(max(0, left)))
            left -= segment.text.count
            var part = AttributedString(shown)
            part.foregroundColor = Theme.ink
            if let kind = segment.kind {
                let on = isStatic ? 1 : Ease.out(progress(3900 + 120 * Double(k), 220))
                k += 1
                part.font = LVFont.sans(isStatic ? 12.5 : 13, .medium)
                part.backgroundColor = kind.background.opacity(on)
                part.foregroundColor = Theme.ink.mix(with: kind.foreground, by: on)
            }
            if !shown.isEmpty { result += part }
        }
        if caret {
            var bar = AttributedString("|")
            bar.foregroundColor = Theme.ink.opacity(caretOn ? 1 : 0)
            result += bar
        }
        return result
    }

    private var buttonScale: Double {
        if t < 4600 { return 1 }
        if t < 4720 { return 1 - 0.05 * Ease.in(progress(4600, 100)) }
        return 0.95 + 0.05 * Ease.spring(0.26, 0.6, t - 4720)
    }

    private var inputOut: Double { Ease.in(progress(4950, 200)) }

    /// 9400에 페이드아웃, 0(=9800)에서 되돌리고 100ms 뒤 다시 페이드인
    private var contentOpacity: Double {
        if isStatic { return 1 }
        if t < 100 { return 0 }
        if t < 400 { return Ease.inOut(progress(100, 300)) }
        return 1 - Ease.inOut(progress(9400, 300))
    }

    private var caption: String {
        if isStatic { return "쓴 글이 이렇게 정리돼요" }
        if t >= 6850 { return "하루요약 · 기분 · 날씨까지 채워져요" }
        if t >= 5100 { return "아침부터 밤까지 칸이 채워지고" }
        if t >= 4600 { return "하루 정리하기를 누르면" }
        if t >= 3850 { return "장소 · 음식 · 사람이 표시되고" }
        return "오늘 있었던 일을 편하게 쓰면"
    }
}

// MARK: - 예시 (고정 문자열)

private enum DemoScript {
    enum Kind {
        case place, food, person

        var background: Color {
            switch self {
            case .place: Theme.placeBg
            case .food: Theme.foodBg
            case .person: Theme.personBg
            }
        }

        var foreground: Color {
            switch self {
            case .place: Theme.placeFg
            case .food: Theme.foodFg
            case .person: Theme.personFg
            }
        }
    }

    struct Segment {
        let text: String
        var kind: Kind?
    }

    struct Row {
        let slot: Slot
        let block: String
    }

    /// 쓰는 도중 저절로 줄이 바뀌면 글이 다시 배치되며 깜박여서, 줄은 미리 나눠 둔다
    static let segments: [Segment] = [
        .init(text: "아침에 일찍 일어나서 "), .init(text: "한강", kind: .place), .init(text: " 러닝했어!\n점심엔 "),
        .init(text: "하늘", kind: .person), .init(text: "이 만나서 "), .init(text: "떡볶이", kind: .food),
        .init(text: " 먹고,\n"), .init(text: "카페", kind: .place), .init(text: "에서 3시간 동안 수다 떨고 책도 읽었어.\n저녁은 "),
        .init(text: "카레", kind: .food), .init(text: " 해 먹고, 밤에 본 영화가 너무 슬펐어."),
    ]

    static let length = segments.reduce(0) { $0 + $1.text.count }

    static let rows: [Row] = [
        .init(slot: .morning, block: "한강 러닝"),
        .init(slot: .lunch, block: "하늘이랑 떡볶이 먹음"),
        .init(slot: .afternoon, block: "카페에서 3시간 수다 떨고 책 읽음"),
        .init(slot: .dinner, block: "카레 해 먹음"),
        .init(slot: .night, block: "영화 봄, 너무 슬펐음"),
    ]

    /// 실제 정리 결과(기본 말투 "한 줄 제목처럼", 2026-10-25, 6번 중 고름)에서 고른 문장
    static let summary = "러닝하고 하늘이랑 수다 떨고 슬픈 영화로 마무리한 알찬 날"
}

// MARK: - 이징 (스토리보드 값)

private enum Ease {
    static func out(_ p: Double) -> Double { 1 - pow(1 - p, 3) }
    static func `in`(_ p: Double) -> Double { p * p * p }
    static func inOut(_ p: Double) -> Double { p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2 }

    /// 0에서 1로 가는 스프링. dt는 ms
    static func spring(_ response: Double, _ damping: Double, _ dt: Double) -> Double {
        guard dt > 0 else { return 0 }
        return Spring(response: response, dampingRatio: damping).value(target: 1.0, time: dt / 1000)
    }
}

#Preview {
    OrganizeDemoCard(isPlaying: true)
        .padding(24)
        .background(Theme.background)
}
