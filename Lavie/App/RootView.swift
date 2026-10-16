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
