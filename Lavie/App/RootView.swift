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
                    // 고른 값(iCloud 켬 · 끔)으로 저장소를 연다. 첫 실행이 아니면 이미 열려 있다
                    CloudSync.shared.applyOnboardingChoice()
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
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    private var network: NetworkMonitor { .shared }
    private var organizer: DayOrganizer { .shared }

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
        // 오프라인이라 미뤄 둔 정리: 다시 연결될 때 · 앱 실행 · 복귀 때 알아서 정리한다
        .onChange(of: network.isOnline) { _, online in
            if online { organizer.resumeWaiting(in: modelContext) }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                // 라비 플러스 상태 (갱신 · 해지 · 다른 기기 구매)
                PlusStore.shared.start()
                organizer.resumeWaiting(in: modelContext)
                // 기록한 날은 그날 알림을 빼고 앞으로 7일치를 다시 건다
                Task { await DailyReminder.reschedule(in: modelContext) }
            }
        }
        .overlay(alignment: .top) {
            if let toast = organizer.toast {
                ToastView(text: toast)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: toast) {
                        try? await Task.sleep(for: .seconds(2.5))
                        withAnimation(.snappy) { organizer.toast = nil }
                    }
            }
        }
        .animation(.snappy, value: organizer.toast)
        #if DEBUG
        // 기기 확인용: -LVSeedUSTrip YES → 6박 7일 미국 예시 여행 (이미 그날들에 기록이 있으면 넣지 않는다)
        .task {
            if UserDefaults.standard.bool(forKey: "LVSeedUSTrip") { SampleData.seedSampleUSTrip(into: modelContext) }
            // -LVSeedTripCandidate YES → 여행으로 안 묶은 여행 같은 3일
            if UserDefaults.standard.bool(forKey: "LVSeedTripCandidate") { SampleData.seedSampleTrip(into: modelContext, asCandidate: true) }
        }
        // 시뮬레이터 확인용: -LVWipeAfter N → N초 뒤 설정의 "모든 기록 지우기"와 같은 지우기 (기록이 보이는 상태에서)
        .task {
            let seconds = UserDefaults.standard.double(forKey: "LVWipeAfter")
            guard seconds > 0 else { return }
            try? await Task.sleep(for: .seconds(seconds))
            RecordWipe.deleteAll(in: modelContext)
        }
        #endif
    }
}

/// 잠깐 떠 있다 사라지는 알림 (디자인 OfflineA 4번)
private struct ToastView: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "checkmark")
            .font(LVFont.sans(14, .semibold))
            .foregroundStyle(Theme.onInk)
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background(Theme.ink, in: .capsule)
            .shadow(color: Theme.ink.opacity(0.18), radius: 10, y: 8)
            .accessibilityAddTraits(.isStaticText)
            .onAppear { AccessibilityNotification.Announcement(text).post() }
    }
}

#Preview {
    RootView()
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}
