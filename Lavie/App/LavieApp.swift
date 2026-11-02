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
        // 시뮬레이터 확인용: -LVHideTips YES → 팁을 모두 숨긴다 (화면 캡처용)
        if UserDefaults.standard.bool(forKey: "LVHideTips") { Tips.hideAllTipsForTesting() }
        // 시뮬레이터 확인용: -LVShowToneTip YES → 하루요약 말투 팁만 보여준다
        if UserDefaults.standard.bool(forKey: "LVShowToneTip") { Tips.showTipsForTesting([SummaryToneTip.self]) }
        // 기기 확인용: -LVInitCloudKitSchema YES → CloudKit development 스키마를 모든 필드로 만든다
        CloudKitSchemaInit.runIfRequested()
        // 기기 확인용: -LVAttestProbe YES → App Attest 단계별 결과를 콘솔에
        AttestProbe.runIfRequested()
        #endif
        // App Attest 인증 응답 코드 기록 (설정 › 버전 길게 누르기에서 본다)
        AttestTrace.install()
        // 팁은 하루에 하나씩 (첫 기록 팁은 예외)
        try? Tips.configure([.displayFrequency(.daily)])
    }

    var body: some Scene {
        WindowGroup {
            StoreRoot {
                AppShell()
                    .environment(router)
                    // 글자 크게는 표준 단계(가장 큰 것)까지만 따른다. 손쉬운 사용 큰 글자(AX)는 칸 · 카드 배치가 무너진다
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    // Duo 반쯤 접음(책 · 탁상 자세)
                    .readsFoldPosture()
            }
        }
    }
}

/// 저장소(CloudSync)를 화면에 건넨다. 온보딩을 마치며 저장소를 열면 바뀐 컨테이너로 다시 그린다
private struct StoreRoot<Content: View>: View {
    @ViewBuilder var content: Content
    private var sync: CloudSync { .shared }

    var body: some View {
        content.modelContainer(sync.container)
    }
}

#if DEBUG
/// 개발 중 첫 실행에만 샘플 데이터를 넣는다. 설정 > 개발용에서 다시 넣거나 지울 수 있다.
/// 시뮬레이터에서만: 폰에 넣으면 iCloud로 올라가 진짜 기록과 섞일 수 있다 (CloudSync가 iCloud 저장소면 부르지 않는다)
func seedSampleDataOnFirstLaunch(_ container: ModelContainer) {
    #if targetEnvironment(simulator)
    let key = "didSeedSampleData"
    if !UserDefaults.standard.bool(forKey: key) {
        SampleData.seed(into: container.mainContext)
        UserDefaults.standard.set(true, forKey: key)
    }
    // 시뮬레이터 확인용: -LVStripPlaces YES → 장소 좌표를 지운다 (확인 시트 · 흐린 핀 확인)
    if UserDefaults.standard.bool(forKey: "LVStripPlaces") { SampleData.stripPlaceCoordinates(in: container.mainContext) }
    // 시뮬레이터 확인용: -LVSeedUSTrip YES → 6박 7일 미국 예시 여행
    if UserDefaults.standard.bool(forKey: "LVSeedUSTrip") { SampleData.seedSampleUSTrip(into: container.mainContext) }
    // 시뮬레이터 확인용: -LVEmptyToday YES → 오늘 샘플을 지워 빈 하루를 본다 (다른 날 기록은 그대로)
    if UserDefaults.standard.bool(forKey: "LVEmptyToday"), let today = DayEntry.find(.now, in: container.mainContext) {
        container.mainContext.delete(today)
        try? container.mainContext.save()
    }
    #endif
}
#endif
