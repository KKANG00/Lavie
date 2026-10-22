//
//  RootView.swift
//  Lavie
//

import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case day, collect, trips
}

@Observable
final class AppRouter {
    var tab: AppTab = .day
    /// 하루 탭에서 보고 있는 날짜(0시)
    var selectedDate: Date = Date.now.startOfDay
    /// 보고 있는 빈 날의 기록하기 버튼 위치(전역 좌표). 첫 화면 안내가 가리킨다
    var recordButtonFrame: CGRect?
    /// 첫 화면 안내에서 기록하기를 눌렀다 → 하루 화면이 기록 화면을 연다
    var recordRequested = false

    init() {
        #if DEBUG
        // 시뮬레이터 확인용: -LVTab collect|trips
        switch UserDefaults.standard.string(forKey: "LVTab") {
        case "collect", "calendar": tab = .collect
        case "trips": tab = .trips
        default: break
        }
        // 시뮬레이터 확인용: -LVDaysAgo 1 → 어제
        let daysAgo = UserDefaults.standard.integer(forKey: "LVDaysAgo")
        if daysAgo != 0 { selectedDate = Date.now.startOfDay.adding(days: -daysAgo) }
        #endif
    }

    func show(date: Date) {
        selectedDate = date.startOfDay
        tab = .day
    }
}

/// 맨 바깥: 첫 실행이면 온보딩, 아니면 탭. 앱 잠금은 화면 상태에 따라 AppLock이 맡는다
struct AppShell: View {
    @AppStorage("didOnboard") private var didOnboard = false
    @AppStorage(RecordHint.pendingKey) private var recordHintPending = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var forceOnboarding = false

    var body: some View {
        Group {
            if didOnboard && !forceOnboarding {
                RootView()
            } else {
                OnboardingFlow {
                    recordHintPending = true
                    withAnimation(.easeInOut(duration: 0.3)) {
                        didOnboard = true
                        forceOnboarding = false
                    }
                }
                .transition(.opacity)
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in AppLock.shared.update(for: phase) }
        #if DEBUG
        // 시뮬레이터 확인용: -LVOnboarding YES → 온보딩을 다시 본다
        .onAppear {
            if UserDefaults.standard.bool(forKey: "LVOnboarding") { forceOnboarding = true }
        }
        #endif
    }
}

struct RootView: View {
    @Environment(AppRouter.self) private var router
    @AppStorage(RecordHint.pendingKey) private var recordHintPending = false

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("하루", systemImage: "sun.horizon", value: AppTab.day) {
                DayTab()
            }
            Tab("모아보기", systemImage: "square.grid.2x2", value: AppTab.collect) {
                CollectTab()
            }
            Tab("여행", systemImage: "suitcase", value: AppTab.trips) {
                TripsTab()
            }
        }
        .tint(Theme.ink)
        .overlay {
            if recordHintPending, router.tab == .day, let frame = router.recordButtonFrame {
                RecordHint(buttonFrame: frame) { openRecord in
                    withAnimation(.easeOut(duration: 0.2)) { recordHintPending = false }
                    if openRecord { router.recordRequested = true }
                }
                .transition(.opacity)
            }
        }
    }
}

/// 온보딩 직후 한 번: 기록하기 버튼만 밝게 두고 안내한다 (디자인 C2 4번)
struct RecordHint: View {
    static let pendingKey = "recordHintPending"

    let buttonFrame: CGRect
    /// true면 기록하기를 눌렀다
    var onDone: (Bool) -> Void

    var body: some View {
        GeometryReader { proxy in
            // 전역 좌표 → 이 뷰 좌표
            let origin = proxy.frame(in: .global).origin
            let frame = buttonFrame.offsetBy(dx: -origin.x, dy: -origin.y)
            ZStack(alignment: .topLeading) {
                Theme.ink.opacity(0.45)
                    .contentShape(.rect)
                    .onTapGesture { onDone(false) }
                    .accessibilityLabel("안내 닫기")
                    .accessibilityAddTraits(.isButton)

                VStack(spacing: 8) {
                    VStack(spacing: 2) {
                        Text("여기를 눌러 첫 하루를 남겨 보세요")
                            .font(LVFont.sans(15, .semibold))
                            .foregroundStyle(Theme.ink)
                        Text("글로 쓰기가 기본이에요. 말하기로 바꿀 수도 있어요")
                            .font(LVFont.sans(13))
                            .foregroundStyle(Theme.muted)
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(Theme.card, in: .rect(cornerRadius: 16))
                    .accessibilityElement(children: .combine)
                    HintArrow()
                        .fill(Theme.card)
                        .frame(width: 16, height: 10)
                }
                .padding(.horizontal, 24)
                // 꼬리 끝이 버튼 6pt 위에 오게
                .frame(width: proxy.size.width, height: max(frame.minY - 6, 0), alignment: .bottom)

                Button {
                    onDone(true)
                } label: {
                    Label("기록하기", systemImage: "square.and.pencil")
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
            }
        }
        .ignoresSafeArea()
    }
}

/// 말풍선 아래 꼬리
private struct HintArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

#Preview {
    RootView()
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}
