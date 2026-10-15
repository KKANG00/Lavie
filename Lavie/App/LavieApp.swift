//
//  LavieApp.swift
//  Lavie
//
//  Created by KKANG on 10/14/26.
//

import SwiftUI
import SwiftData

@main
struct LavieApp: App {
    @State private var router = AppRouter()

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
            #endif
            return container
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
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
