//
//  CloudSync.swift
//  Lavie
//
//  iCloud 동기화 (SwiftData + CloudKit 비공개 데이터베이스). 계정 · 로그인 없이 같은 Apple 계정의 기기끼리 맞춘다.
//  켜고 끄는 건 온보딩 · 설정에서 고르고, 저장소를 열 때 그 값을 쓴다(설정에서 바꾸면 다음 실행부터).
//  첫 실행은 온보딩을 마칠 때 연다: 그 전엔 기록 화면이 없고, 고르기 전에 iCloud에서 받아 오지 않는다.
//  iCloud 계정이 없거나 연결에 실패해도 기록은 이 기기에 그대로 저장된다.
//  같은 날이 두 기기에서 따로 생기면 실행할 때 · 받아 온 뒤 DayDedupe로 합친다.
//

import CloudKit
import CoreData
import Foundation
import SwiftData

@MainActor
@Observable
final class CloudSync {
    static let shared = CloudSync()

    static let containerID = "iCloud.com.kkang.lavie.app"
    /// 사용자가 고른 값. 없으면 켬
    static let settingKey = "iCloudSync"

    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: settingKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: settingKey) }
    }

    /// 이 기기에서 iCloud를 쓸 수 있는 빌드인지.
    /// 시뮬레이터는 샘플 데이터가 올라가지 않게 기본으로 쓰지 않는다 (-LVSimCloud YES로만)
    static var isAllowedHere: Bool {
        #if targetEnvironment(simulator)
        UserDefaults.standard.bool(forKey: "LVSimCloud")
        #else
        true
        #endif
    }

    private(set) var container: ModelContainer
    /// 지금 저장소가 iCloud와 동기화하는지
    private(set) var isActive = false
    /// iCloud를 켜려다 실패했는지 (이 기기에만 저장 중)
    private(set) var failedToStart = false
    private(set) var account: CKAccountStatus?
    private(set) var isSyncing = false
    private(set) var lastSync: Date?
    private(set) var hadError = false

    /// 진짜 저장소를 열었는지 (온보딩 전엔 빈 메모리 저장소)
    private(set) var isOpen = false
    private var observing = false
    private var dedupeTask: Task<Void, Never>?

    private init() {
        // 온보딩 전엔 저장소를 열지 않는다: 고르기 전에 받아 오지 않고, 같은 파일을 두 번 열지 않게
        container = Self.placeholder()
        if UserDefaults.standard.bool(forKey: "didOnboard") { openStore() }
    }

    /// 온보딩을 마칠 때: 고른 값으로 저장소를 연다. 이미 열려 있으면 바뀐 설정은 다음 실행부터
    func applyOnboardingChoice() {
        guard !isOpen else { return }
        openStore()
    }

    private func openStore() {
        let wantsCloud = Self.isOn && Self.isAllowedHere
        let (container, active) = Self.makeContainer(cloud: wantsCloud)
        self.container = container
        isOpen = true
        isActive = active
        failedToStart = wantsCloud && !active
        #if DEBUG
        // 개발용 샘플은 시뮬레이터 · 이 기기에만 저장할 때만 (iCloud에 올라가면 진짜 기록과 섞인다)
        if !active { seedSampleDataOnFirstLaunch(container) }
        #endif
        dedupe()
        if active { startObserving() }
    }

    // MARK: 저장소

    static let schema = Schema([DayEntry.self, Block.self, Trip.self])

    private static func placeholder() -> ModelContainer {
        try! ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
    }

    /// 같은 파일(default.store)을 iCloud 켬 · 끔으로 연다. iCloud로 못 열면 이 기기에만 연다
    private static func makeContainer(cloud: Bool) -> (ModelContainer, Bool) {
        if cloud {
            do {
                let config = ModelConfiguration(schema: schema, cloudKitDatabase: .private(containerID))
                return (try ModelContainer(for: schema, configurations: [config]), true)
            } catch {
                print("[CloudSync] iCloud 저장소를 열지 못함: \(error)")
            }
        }
        do {
            let config = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
            return (try ModelContainer(for: schema, configurations: [config]), false)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }

    // MARK: 같은 날 합치기

    /// 정리 중인 날은 건너뛴다
    func dedupe() {
        guard isOpen else { return }
        let merged = DayDedupe.run(in: container.mainContext, skipping: DayOrganizer.shared.running)
        if merged > 0 { print("[CloudSync] 같은 날 \(merged)개를 합침") }
    }

    /// 받아 온 직후 몰려서 오면 한 번만
    private func scheduleDedupe() {
        dedupeTask?.cancel()
        dedupeTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            dedupe()
        }
    }

    // MARK: 상태

    private func startObserving() {
        guard !observing else { return }
        observing = true
        Task { await refreshAccount() }
        Task {
            for await _ in NotificationCenter.default.notifications(named: .CKAccountChanged) {
                await refreshAccount()
            }
        }
        Task {
            for await note in NotificationCenter.default.notifications(named: NSPersistentCloudKitContainer.eventChangedNotification) {
                guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey] as? NSPersistentCloudKitContainer.Event else { continue }
                handle(event)
            }
        }
    }

    private func handle(_ event: NSPersistentCloudKitContainer.Event) {
        guard event.type != .setup else {
            if event.endDate != nil, !event.succeeded { hadError = true }
            return
        }
        guard let end = event.endDate else {
            isSyncing = true
            return
        }
        isSyncing = false
        if event.succeeded {
            lastSync = end
            hadError = false
            if event.type == .import { scheduleDedupe() }
        } else {
            hadError = true
            print("[CloudSync] 동기화 실패: \(event.error.map { "\($0)" } ?? "-")")
        }
    }

    func refreshAccount() async {
        guard isActive else { return }
        account = try? await CKContainer(identifier: Self.containerID).accountStatus()
    }

    /// 설정에 보여 줄 한 줄
    var statusText: String {
        if !Self.isAllowedHere { return "시뮬레이터에서는 이 기기에만 저장해요" }
        if failedToStart { return "iCloud에 연결하지 못했어요 · 이 iPhone에만 저장돼요" }
        if !isActive { return Self.isOn ? "앱을 다시 열면 켜져요" : "이 iPhone에만 저장돼요" }
        if !Self.isOn { return "앱을 다시 열면 꺼져요" }
        switch account {
        case .noAccount: return "iCloud 계정이 없어요 · 이 iPhone에만 저장돼요"
        case .restricted, .temporarilyUnavailable: return "지금은 iCloud를 쓸 수 없어요 · 이 iPhone에 저장돼요"
        default: break
        }
        if isSyncing { return "iCloud와 맞추고 있어요" }
        if hadError { return "동기화하지 못했어요 · 잠시 뒤 다시 해요" }
        guard let lastSync else { return "iCloud에 저장돼요" }
        if Date.now.timeIntervalSince(lastSync) < 60 { return "iCloud에 저장돼요 · 방금 동기화" }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        return "iCloud에 저장돼요 · \(formatter.localizedString(for: lastSync, relativeTo: .now)) 동기화"
    }
}
