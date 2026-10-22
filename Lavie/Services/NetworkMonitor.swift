//
//  NetworkMonitor.swift
//  Lavie
//
//  인터넷 연결 상태 (NWPathMonitor). 오프라인이면 정리를 보내지 않고 원문만 저장했다가,
//  다시 연결되면 DayOrganizer가 알아서 정리한다.
//

import Foundation
import Network

@MainActor
@Observable
final class NetworkMonitor {
    static let shared = NetworkMonitor()

    /// 인터넷에 연결돼 있는지. 첫 상태를 받기 전에는 연결된 것으로 본다
    var isOnline = true

    private let monitor = NWPathMonitor()
    /// 실제 연결 상태 (디버그 강제값과 별개)
    private var pathOnline = true
    #if DEBUG
    /// 시뮬레이터 확인용 강제 오프라인
    private var forcedOffline = false
    #endif

    /// monitoring: false면 실제 연결을 보지 않는다 (테스트용)
    init(monitoring: Bool = true) {
        guard monitoring else { return }
        #if DEBUG
        // 시뮬레이터 확인용: -LVOffline YES → 계속 오프라인, -LVOfflineFor 8 → 8초 동안 오프라인
        let defaults = UserDefaults.standard
        let offlineFor = defaults.double(forKey: "LVOfflineFor")
        if defaults.bool(forKey: "LVOffline") || offlineFor > 0 {
            forcedOffline = true
            isOnline = false
        }
        if offlineFor > 0 {
            Task {
                try? await Task.sleep(for: .seconds(offlineFor))
                forcedOffline = false
                update()
            }
        }
        #endif
        monitor.pathUpdateHandler = { @Sendable [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                self?.pathOnline = online
                self?.update()
            }
        }
        monitor.start(queue: DispatchQueue(label: "Lavie.NetworkMonitor"))
    }

    private func update() {
        var online = pathOnline
        #if DEBUG
        if forcedOffline { online = false }
        #endif
        if isOnline != online { isOnline = online }
    }
}
