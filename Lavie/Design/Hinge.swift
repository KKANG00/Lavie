//
//  Hinge.swift
//  Lavie
//
//  iPhone Duo 경첩 자세: 반쯤 접었을 때만 배치를 바꾼다.
//  - 책 자세: 접는 선이 화면에서 세로 → 왼쪽 · 오른쪽 페이지를 접는 선에 맞춘다
//  - 탁상 자세: 접는 선이 가로 → 위는 내용, 아래는 조작
//  다 펼침 · 닫힘 · 모름(일반 iPhone · iOS 27.1 전)은 nil이라 지금 그대로다.
//  접는 선 위치를 알려 주는 API가 없어서 화면 가운데로 본다(긴 변을 반으로 가르는 선).
//

import SwiftUI
import UIKit

/// 반쯤 접힌 자세와 접는 선 위치
struct FoldPosture: Equatable {
    enum Kind { case book, tabletop }

    var kind: Kind
    /// 접는 선 위치: 책이면 x, 탁상이면 y. `space` 좌표 기준
    var line: CGFloat
    /// nil이면 전역(창) 좌표
    var space: String?

    var isBook: Bool { kind == .book }
    var isTabletop: Bool { kind == .tabletop }

    /// 한 쪽이 이보다 좁아지면 접는 선에 맞추지 않는다
    static let minPage: CGFloat = 160

    /// 이 뷰 안에서 접는 선까지의 거리. 접는 선이 뷰 밖이거나 한쪽이 너무 좁으면 nil
    func offset(in proxy: GeometryProxy) -> CGFloat? {
        let frame = proxy.frame(in: space.map { .named($0) } ?? .global)
        let local = isBook ? line - frame.minX : line - frame.minY
        let length = isBook ? frame.width : frame.height
        guard local >= Self.minPage, local <= length - Self.minPage else { return nil }
        return local
    }

    /// 접는 선을 다른 좌표 공간 기준으로 옮긴다 (그 공간의 원점이 지금 공간의 `origin`)
    func moved(to name: String, origin: CGPoint) -> FoldPosture {
        FoldPosture(kind: kind, line: line - (isBook ? origin.x : origin.y), space: name)
    }
}

extension EnvironmentValues {
    /// 반쯤 접힌 자세. nil이면 평소 배치
    @Entry var foldPosture: FoldPosture?
    /// 창 기준 자세. 쪽 안에서 띄운 전체 화면(기록하기)은 이걸로 되돌린다
    @Entry var windowFoldPosture: FoldPosture?
}

extension View {
    /// 앱 맨 바깥에 한 번: 경첩 상태를 읽어 환경에 넣는다
    func readsFoldPosture() -> some View { modifier(FoldPostureReader()) }

    /// 가로로 넘기는 쪽처럼 스크롤로 움직이는 자리에서, 접는 선을 그 쪽 기준으로 고정한다.
    /// `origin`: 쪽이 제자리에 섰을 때의 전역 좌표 원점
    func foldSpace(_ name: String, origin: CGPoint) -> some View {
        modifier(FoldSpaceModifier(name: name, origin: origin))
    }
}

private struct FoldSpaceModifier: ViewModifier {
    let name: String
    let origin: CGPoint
    @Environment(\.foldPosture) private var fold

    func body(content: Content) -> some View {
        content
            .environment(\.foldPosture, fold.map { $0.space == nil ? $0.moved(to: name, origin: origin) : $0 })
            .coordinateSpace(.named(name))
    }
}

private struct FoldPostureReader: ViewModifier {
    @State private var posture: FoldPosture?

    func body(content: Content) -> some View {
        content
            .environment(\.foldPosture, posture)
            .environment(\.windowFoldPosture, posture)
            .background {
                HingeReader { new in
                    guard new != posture else { return }
                    withAnimation(.snappy) { posture = new }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}

/// UIHingeInteraction을 붙인 빈 UIView. SwiftUI에는 경첩 API가 없다
private struct HingeReader: UIViewRepresentable {
    var onChange: (FoldPosture?) -> Void

    func makeUIView(context: Context) -> HingeView {
        let view = HingeView()
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: HingeView, context: Context) {
        view.onChange = onChange
    }
}

private final class HingeView: UIView {
    var onChange: ((FoldPosture?) -> Void)?
    /// 경첩이 반쯤 열렸는지
    private var partiallyOpen = false
    private var published: FoldPosture??

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        if #available(iOS 27.1, *) {
            addInteraction(UIHingeInteraction { [weak self] _, update in
                // hinge가 nil이면 경첩 정보가 없는 곳(일반 iPhone 등) → 평소 배치
                self?.partiallyOpen = update.hinge?.status == .partiallyOpen
                self?.publish()
            })
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // 회전 · 창 크기 바뀜도 접는 선 방향 · 위치를 바꾼다
    override func layoutSubviews() {
        super.layoutSubviews()
        publish()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        publish()
    }

    private func publish() {
        let posture = resolve()
        guard published != .some(posture) else { return }
        published = .some(posture)
        // 레이아웃 도중에 SwiftUI 상태를 바꾸지 않게 다음 차례로 미룬다
        DispatchQueue.main.async { [weak self] in self?.onChange?(posture) }
    }

    private func resolve() -> FoldPosture? {
        var open = partiallyOpen
        /// 디버그로 접는 선 방향을 정할 때 (true: 세로 → 책)
        var forcedVertical: Bool?
        #if DEBUG
        // 시뮬레이터 확인용: -LVHinge book|tabletop|open (시뮬레이터는 경첩을 바꿀 수 없다)
        switch UserDefaults.standard.string(forKey: "LVHinge") {
        case "book": open = true; forcedVertical = true
        case "tabletop": open = true; forcedVertical = false
        case "open", "closed": open = false
        default: break
        }
        #endif
        guard open, let window, let screen = window.windowScene?.screen else { return nil }
        // 접는 선은 화면의 긴 변을 반으로 가른다: 가로로 긴 화면이면 세로 선(책), 세로로 길면 가로 선(탁상)
        let bounds = screen.bounds
        let vertical = forcedVertical ?? (bounds.width >= bounds.height)
        let center = window.convert(CGPoint(x: bounds.midX, y: bounds.midY), from: screen.coordinateSpace)
        return vertical
            ? FoldPosture(kind: .book, line: center.x)
            : FoldPosture(kind: .tabletop, line: center.y)
    }
}
