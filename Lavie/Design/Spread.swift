//
//  Spread.swift
//  Lavie
//
//  폴더블 iPhone Duo를 펼쳤을 때 일기장처럼 두 페이지로 나눈다.
//  가로 · 세로 크기 등급이 모두 regular일 때만 펼침으로 본다.
//  - 큰 iPhone을 가로로 눕히면 세로가 compact라 한 줄 그대로 (iPad는 출시 대상 아님)
//  - 접으면 각 화면이 원래 한 줄 레이아웃으로 돌아간다
//  - 책 자세(반쯤 접음)면 가운데 자국을 접는 선에 맞춘다 (Hinge.swift)
//

import SwiftUI

extension EnvironmentValues {
    /// 두 페이지로 나눌 만큼 넓고 높은지 (Duo 펼침)
    var isSpread: Bool { horizontalSizeClass == .regular && verticalSizeClass == .regular }
}

/// 왼쪽 · 오른쪽 페이지 + 가운데 접힌 자국
struct Spread<Left: View, Right: View>: View {
    /// 왼쪽 페이지가 차지하는 비율 (책 자세면 접는 선이 우선)
    var leftFraction: CGFloat = 0.45
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right
    @Environment(\.foldPosture) private var fold

    var body: some View {
        GeometryReader { proxy in
            let foldX = fold.flatMap { $0.isBook ? $0.offset(in: proxy) : nil }
            HStack(spacing: 0) {
                left
                    .frame(width: foldX.map { $0 - 0.5 } ?? proxy.size.width * leftFraction)
                SpreadGutter(axis: .vertical)
                right
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// 탁상 자세: 위(내용) · 아래(조작)를 접는 선에서 나눈다. 접는 선을 모르면 반반
struct FoldStack<Top: View, Bottom: View>: View {
    @ViewBuilder var top: Top
    @ViewBuilder var bottom: Bottom
    @Environment(\.foldPosture) private var fold

    var body: some View {
        GeometryReader { proxy in
            let foldY = fold.flatMap { $0.isTabletop ? $0.offset(in: proxy) : nil }
            VStack(spacing: 0) {
                top
                    .frame(height: foldY.map { $0 - 0.5 } ?? proxy.size.height / 2)
                SpreadGutter(axis: .horizontal)
                bottom
                    .frame(maxHeight: .infinity)
            }
        }
    }
}

/// 펼친 화면을 창 모양에 따라 나눈다: 가로로 넓으면 왼쪽 · 오른쪽, 세로로 길면 위 · 아래.
/// 반쯤 접힌 자세가 창 모양보다 우선이다 (책: 왼쪽 · 오른쪽, 탁상: 위 · 아래, 둘 다 접는 선에 맞춤).
/// 한 레이아웃 안에서 방향만 바꾸므로 돌려도 두 쪽의 상태가 그대로다
struct SpreadSplit<First: View, Second: View>: View {
    /// 나란히 놓을 때 왼쪽 비율
    var leftFraction: CGFloat = 0.45
    /// 위아래로 놓을 때 위 비율
    var topFraction: CGFloat = 0.5
    @ViewBuilder var first: First
    @ViewBuilder var second: Second
    @Environment(\.foldPosture) private var fold

    var body: some View {
        GeometryReader { proxy in
            let tall = Self.isTall(proxy.size, fold: fold)
            let foldLine = fold.flatMap { $0.isTabletop == tall ? $0.offset(in: proxy) : nil }
            let layout = tall ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            layout {
                first
                    .frame(
                        width: tall ? nil : foldLine.map { $0 - 0.5 } ?? proxy.size.width * leftFraction,
                        height: tall ? foldLine.map { $0 - 0.5 } ?? proxy.size.height * topFraction : nil
                    )
                SpreadGutter(axis: tall ? .horizontal : .vertical)
                second
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    /// 위아래로 나눌지: 접힌 자세가 있으면 그걸 따르고, 없으면 창이 가로보다 세로가 길 때
    static func isTall(_ size: CGSize, fold: FoldPosture?) -> Bool {
        if let fold { return fold.isTabletop }
        #if DEBUG
        // 시뮬레이터 확인용: -LVForceTall YES(위 · 아래) / NO(왼쪽 · 오른쪽). 시뮬레이터 Duo는 CLI로 돌릴 수 없다
        if UserDefaults.standard.object(forKey: "LVForceTall") != nil {
            return UserDefaults.standard.bool(forKey: "LVForceTall")
        }
        #endif
        return size.height > size.width
    }
}

/// 접힌 자국: 가는 선 + 양쪽으로 옅은 그림자. vertical이면 세로 선
private struct SpreadGutter: View {
    let axis: Axis

    var body: some View {
        let vertical = axis == .vertical
        ZStack {
            LinearGradient(
                colors: [.black.opacity(0), .black.opacity(0.04), .black.opacity(0)],
                startPoint: vertical ? .leading : .top,
                endPoint: vertical ? .trailing : .bottom
            )
            .frame(width: vertical ? 24 : nil, height: vertical ? nil : 24)
            Theme.border.frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
        }
        .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
        .ignoresSafeArea(edges: vertical ? .vertical : .horizontal)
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
