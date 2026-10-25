//
//  DayRouteArt.swift
//  Lavie
//
//  하루를 잇는 점선 길 + 시간대 다섯 점 (vie 마크). 온보딩 환영 그림 · 정리 중 표시에 쓴다.
//

import SwiftUI

/// 환영 그림: 하루를 잇는 점선 길 + 시간대 다섯 점 (시안 SVG viewBox 20 50 180 120)
struct DayRouteArt: View {
    /// 켤 점 수 (시간대 순서). nil이면 다섯 점 모두. 다음 점은 옅게 + 고리로 "지금 여기"를 보인다
    var lit: Int? = nil

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 180, size.height / 120)
            let dx = (size.width - 180 * scale) / 2 - 20 * scale
            let dy = (size.height - 120 * scale) / 2 - 50 * scale
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * scale + dx, y: y * scale + dy) }

            var path = Path()
            path.move(to: p(34, 96))
            path.addCurve(to: p(62, 148), control1: p(44, 118), control2: p(52, 146))
            path.addCurve(to: p(92, 98), control1: p(72, 150), control2: p(82, 112))
            path.addCurve(to: p(108, 148), control1: p(94, 122), control2: p(96, 146))
            path.addCurve(to: p(136, 124), control1: p(120, 150), control2: p(128, 132))
            path.addCurve(to: p(170, 100), control1: p(154, 126), control2: p(174, 114))
            path.addCurve(to: p(136, 112), control1: p(166, 86), control2: p(140, 90))
            path.addCurve(to: p(186, 140), control1: p(132, 136), control2: p(152, 154))
            context.stroke(path, with: .color(Theme.ink), style: StrokeStyle(
                lineWidth: 3 * scale, lineCap: .round, lineJoin: .round, dash: [1.5 * scale, 7 * scale]
            ))

            let dots: [(Double, Double)] = [(34, 96), (62, 148), (108, 148), (92, 68), (186, 140)]
            // 켜지는 순서: 선을 따라 v 왼쪽 위 → v 아래 → i 위 점 → i 아래 → e 끝
            let pathOrder = [0, 1, 3, 2, 4]
            for (i, dot) in dots.enumerated() {
                let r = 7 * scale
                let c = p(dot.0, dot.1)
                let circle = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                let count = lit ?? dots.count
                let rank = pathOrder.firstIndex(of: i) ?? i
                if rank < count {
                    context.fill(circle, with: .color(Theme.dayDots[i]))
                } else if rank == count {
                    context.fill(circle, with: .color(Theme.dayDots[i].opacity(0.3)))
                    let ring = r + 4 * scale
                    context.stroke(Path(ellipseIn: CGRect(x: c.x - ring, y: c.y - ring, width: ring * 2, height: ring * 2)),
                                   with: .color(Theme.dayDots[i].opacity(0.5)), lineWidth: 1.5 * scale)
                } else {
                    let inner = r - scale
                    context.stroke(Path(ellipseIn: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2)),
                                   with: .color(Theme.line), lineWidth: 2 * scale)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
