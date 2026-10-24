//
//  CloudKitSchemaInit.swift
//  Lavie
//
//  개발용: CloudKit development 환경에 모든 레코드 종류 · 필드를 한 번에 만든다 (-LVInitCloudKitSchema YES).
//  필드는 그 값이 실제로 동기화돼야 생기므로, 새 필드(예: awaitingQuota)가 비어 있으면 스키마에 없다.
//  만든 뒤 CloudKit Console에서 Deploy Schema Changes로 production에 올린다 (TestFlight · App Store가 쓴다).
//  실제 기록 저장소와 다른 임시 저장소를 쓰고, 끝나면 지운다.
//

#if DEBUG
import CoreData
import Foundation
import SwiftData

enum CloudKitSchemaInit {
    static func runIfRequested() {
        guard UserDefaults.standard.bool(forKey: "LVInitCloudKitSchema") else { return }
        // 실행 직후 막히면 시스템이 앱을 끈다 → 잠깐 뒤 따로 돈다
        Task.detached(priority: .utility) {
            try? await Task.sleep(for: .seconds(2))
            run()
        }
    }

    private static func run() {
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: [DayEntry.self, Block.self, Trip.self]) else {
            print("[CloudKitSchema] 모델을 만들지 못했어요")
            return
        }
        let url = URL.temporaryDirectory.appending(path: "cloudkit-schema-init.store")
        let description = NSPersistentStoreDescription(url: url)
        description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: CloudSync.containerID)
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        description.shouldAddStoreAsynchronously = false

        let container = NSPersistentCloudKitContainer(name: "CloudKitSchemaInit", managedObjectModel: model)
        container.persistentStoreDescriptions = [description]
        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError {
            print("[CloudKitSchema] 저장소를 열지 못했어요: \(loadError)")
            return
        }
        do {
            try container.initializeCloudKitSchema(options: [])
            print("[CloudKitSchema] OK: development 스키마를 만들었어요")
        } catch {
            print("[CloudKitSchema] 실패: \(error)")
        }
        for store in container.persistentStoreCoordinator.persistentStores {
            try? container.persistentStoreCoordinator.remove(store)
        }
        try? FileManager.default.removeItem(at: url)
    }
}
#endif
