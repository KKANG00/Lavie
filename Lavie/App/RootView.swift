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
    @Environment(\.scenePhase) private var scenePhase
    @State private var forceOnboarding = false

    var body: some View {
        Group {
            if didOnboard && !forceOnboarding {
                RootView()
            } else {
                OnboardingFlow {
                    // 하루 화면의 기록하기 버튼에 첫 기록 팁을 띄운다
                    FirstRecordTip.onboardingDone = true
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
        // 개발 빌드는 실행할 때마다 온보딩을 다시 본다. 건너뛰려면 -LVSkipOnboarding YES
        .onAppear {
            if !UserDefaults.standard.bool(forKey: "LVSkipOnboarding") { forceOnboarding = true }
        }
        #endif
    }
}

struct RootView: View {
    @Environment(AppRouter.self) private var router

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
    }
}

#Preview {
    RootView()
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}
