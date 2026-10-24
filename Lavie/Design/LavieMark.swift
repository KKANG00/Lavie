//
//  LavieMark.swift
//  Lavie
//
//  로고 C2(필기체 vie 경로) 작은 마크 + LAVIE 글자. 공유 카드 워터마크용.
//  앱 아이콘은 비트맵뿐이라 시안(LogoC2)의 경로를 그대로 옮겨 그린다.
//

import SwiftUI

/// 필기체 vie 선 (220×220 기준 좌표)
struct LavieMarkPath: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 220
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * s, y: rect.minY + y * s)
        }
        var path = Path()
        path.move(to: p(34, 96))
        path.addCurve(to: p(62, 148), control1: p(44, 118), control2: p(52, 146))
        path.addCurve(to: p(92, 98), control1: p(72, 150), control2: p(82, 112))
        path.addCurve(to: p(108, 148), control1: p(94, 122), control2: p(96, 146))
        path.addCurve(to: p(136, 124), control1: p(120, 150), control2: p(128, 132))
        path.addCurve(to: p(170, 100), control1: p(154, 126), control2: p(174, 114))
        path.addCurve(to: p(136, 112), control1: p(166, 86), control2: p(140, 90))
        path.addCurve(to: p(186, 140), control1: p(132, 136), control2: p(152, 154))
        return path
    }
}

/// 작은 마크: 선 + i 위의 점
struct LavieMark: View {
    var size: CGFloat = 14
    var color: Color = Theme.ink2

    var body: some View {
        let s = size / 220
        ZStack(alignment: .topLeading) {
            LavieMarkPath()
                .stroke(color, style: StrokeStyle(lineWidth: 18 * s, lineCap: .round, lineJoin: .round))
            Circle()
                .fill(Theme.record)
                .frame(width: 48 * s, height: 48 * s)
                .offset(x: 68 * s, y: 36 * s)
        }
        .frame(width: size, height: size)
    }
}

/// 마크 + LAVIE 워터마크
struct LavieWatermark: View {
    var color: Color = Theme.ink2

    var body: some View {
        HStack(spacing: 5) {
            LavieMark(size: 14, color: color)
            Text("LAVIE")
                .font(LVFont.mono(10, .medium))
                .tracking(2)
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("라비")
    }
}
