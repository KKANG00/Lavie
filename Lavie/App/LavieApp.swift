//
//  LavieApp.swift
//  Lavie
//
//  Created by KKANG on 10/14/26.
//

import SwiftData
import SwiftUI
import TipKit

@main
struct LavieApp: App {
    @State private var router = AppRouter()

    init() {
        #if DEBUG
        // 시뮬레이터 확인용: -LVShowTips YES → 조건과 상관없이 팁을 모두 보여준다
        if UserDefaults.standard.bool(forKey: "LVShowTips") { Tips.showAllTipsForTesting() }
        #endif
        try? Tips.configure()
    }

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            DayEntry.self,
            Block.self,
            Trip.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
            #if DEBUG
            seedSampleDataOnFirstLaunch(container)
            // 시뮬레이터 확인용: -LVStripPlaces YES → 장소 좌표를 지운다 (확인 시트 · 흐린 핀 확인)
            if UserDefaults.standard.bool(forKey: "LVStripPlaces") { SampleData.stripPlaceCoordinates(in: container.mainContext) }
            #endif
            return container
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            AppShell()
                .environment(router)
                .preferredColorScheme(.light)
        }
        .modelContainer(sharedModelContainer)
    }
}

#if DEBUG
/// 개발 중 첫 실행에만 샘플 데이터를 넣는다. 설정 > 개발용에서 다시 넣거나 지울 수 있다.
private func seedSampleDataOnFirstLaunch(_ container: ModelContainer) {
    let key = "didSeedSampleData"
    guard !UserDefaults.standard.bool(forKey: key) else { return }
    SampleData.seed(into: container.mainContext)
    UserDefaults.standard.set(true, forKey: key)
}
#endif
