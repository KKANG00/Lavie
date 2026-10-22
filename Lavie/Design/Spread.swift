//
//  Spread.swift
//  Lavie
//
//  폴더블 iPhone Duo를 펼쳤을 때 일기장처럼 두 페이지로 나눈다.
//  가로 · 세로 크기 등급이 모두 regular일 때만 펼침으로 본다.
//  - 큰 iPhone을 가로로 눕히면 세로가 compact라 한 줄 그대로 (iPad는 출시 대상 아님)
//  - 접으면 각 화면이 원래 한 줄 레이아웃으로 돌아간다
//

import SwiftUI

extension EnvironmentValues {
    /// 두 페이지로 나눌 만큼 넓고 높은지 (Duo 펼침)
    var isSpread: Bool { horizontalSizeClass == .regular && verticalSizeClass == .regular }
}

/// 왼쪽 · 오른쪽 페이지 + 가운데 접힌 자국
struct Spread<Left: View, Right: View>: View {
    /// 왼쪽 페이지가 차지하는 비율
    var leftFraction: CGFloat = 0.45
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                left
                    .frame(width: proxy.size.width * leftFraction)
                SpreadGutter()
                right
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// 가운데 접힌 자국: 가는 선 + 양쪽으로 옅은 그림자
private struct SpreadGutter: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.black.opacity(0), .black.opacity(0.04), .black.opacity(0)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 24)
            Theme.border.frame(width: 1)
        }
        .frame(width: 1)
        .ignoresSafeArea(edges: .vertical)
        .accessibilityHidden(true)
    }
}

/// 한 페이지: 세로 스크롤 + 기본 여백
struct SpreadPage<Content: View>: View {
    var spacing: CGFloat = 16
    /// 이 값이 바뀌면 맨 위로 돌아간다 (예: 하루 넘김으로 날짜가 바뀔 때)
    var scrollsToTopOn: AnyHashable?
    @ViewBuilder var content: Content
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                content
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .onChange(of: scrollsToTopOn) {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { position.scrollTo(edge: .top) }
        }
    }
}
