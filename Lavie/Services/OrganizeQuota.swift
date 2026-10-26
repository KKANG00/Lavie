//
//  OrganizeQuota.swift
//  Lavie
//
//  하루 정리 횟수 상한: 하루(기기 날짜) 5번, 자정에 다시 센다.
//  정리 결과가 붙은 성공만 센다 (실패 · 입력 문제 · 연결 대기 · 동의 전 저장은 세지 않는다).
//  다 쓰면 원문만 저장해 두고(DayEntry.awaitingQuota) 다음 날 실행 · 복귀 때 DayOrganizer가 정리한다.
//  횟수는 iCloud 키값 저장소에 둬서 다시 설치해도 남고 같은 Apple 계정 기기끼리 합쳐진다.
//  iCloud를 못 쓰거나 동기화를 껐으면 UserDefaults에만 둔다 (UserDefaults에는 늘 같이 적는다).
//

import Foundation

/// 어느 날 몇 번 정리했는지
nonisolated struct OrganizeUsage: Equatable, Sendable {
    /// 기기 날짜 "2026-10-24"
    var day: String
    var count: Int

    init(day: String, count: Int) {
        self.day = day
        self.count = count
    }

    init?(dictionary: [String: Any]?) {
        guard let day = dictionary?["day"] as? String, let count = dictionary?["count"] as? Int else { return nil }
        self.init(day: day, count: count)
    }

    var dictionary: [String: Any] { ["day": day, "count": count] }

    /// 두 기기 값 합치기: 같은 날이면 큰 쪽, 다른 날이면 나중 날
    static func merge(_ a: OrganizeUsage?, _ b: OrganizeUsage?) -> OrganizeUsage? {
        guard let a else { return b }
        guard let b else { return a }
        if a.day == b.day { return OrganizeUsage(day: a.day, count: max(a.count, b.count)) }
        return a.day > b.day ? a : b
    }

    /// 기기 날짜 키 (양력 · 기기 타임존)
    static func dayKey(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// 횟수를 두는 곳
protocol OrganizeUsageStore: AnyObject {
    func load() -> OrganizeUsage?
    func save(_ usage: OrganizeUsage)
}

final class DefaultsUsageStore: OrganizeUsageStore {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = OrganizeQuota.storageKey) {
        self.defaults = defaults
        self.key = key
    }

    func load() -> OrganizeUsage? { OrganizeUsage(dictionary: defaults.dictionary(forKey: key)) }
    func save(_ usage: OrganizeUsage) { defaults.set(usage.dictionary, forKey: key) }
}

final class CloudUsageStore: OrganizeUsageStore {
    private let store = NSUbiquitousKeyValueStore.default
    private let key: String

    init(key: String = OrganizeQuota.storageKey) {
        self.key = key
        store.synchronize()
    }

    func load() -> OrganizeUsage? { OrganizeUsage(dictionary: store.dictionary(forKey: key)) }
    func save(_ usage: OrganizeUsage) { store.set(usage.dictionary, forKey: key) }
}

/// 테스트용
final class MemoryUsageStore: OrganizeUsageStore {
    var usage: OrganizeUsage?
    init(_ usage: OrganizeUsage? = nil) { self.usage = usage }
    func load() -> OrganizeUsage? { usage }
    func save(_ usage: OrganizeUsage) { self.usage = usage }
}

@MainActor
@Observable
final class OrganizeQuota {
    static let shared = OrganizeQuota.live()

    /// 하루 정리 상한: 무료 3번, 라비 플러스 20번
    static let freeLimit = 3
    static let plusLimit = 20
    /// 이 글자 수 이상인데 "하루 기록이 아님"으로 끝난 정리도 한 번으로 센다
    static let notADayCountsFrom = 200

    static func countsNotADay(_ text: String) -> Bool {
        InputCheck.length(text) >= notADayCountsFrom
    }
    nonisolated static let storageKey = "organizeUsage"

    /// 마지막으로 센 값 (오늘이 아니면 오늘은 0번)
    private(set) var usage: OrganizeUsage?

    @ObservationIgnored private let local: OrganizeUsageStore
    @ObservationIgnored private let cloud: OrganizeUsageStore?
    @ObservationIgnored private let now: () -> Date
    /// 개발용 설정(상한 끄기 · 상한 도달 흉내)을 따를지. 앱에서만 켠다
    @ObservationIgnored private let followsDebugSettings: Bool
    /// 라비 플러스 구독 중인지 (테스트는 넣어 준 값)
    @ObservationIgnored private let isPlus: () -> Bool

    init(local: OrganizeUsageStore, cloud: OrganizeUsageStore? = nil, now: @escaping () -> Date = { .now }, followsDebugSettings: Bool = false, isPlus: @escaping () -> Bool = { false }) {
        self.local = local
        self.cloud = cloud
        self.now = now
        self.followsDebugSettings = followsDebugSettings
        self.isPlus = isPlus
        usage = OrganizeUsage.merge(local.load(), cloud?.load())
    }

    /// iCloud를 쓸 수 있고 동기화를 켰으면 키값 저장소도 쓴다 (설정을 바꾸면 다음 실행부터)
    private static func live() -> OrganizeQuota {
        let usesCloud = CloudSync.isOn && CloudSync.isAllowedHere && FileManager.default.ubiquityIdentityToken != nil
        let quota = OrganizeQuota(local: DefaultsUsageStore(), cloud: usesCloud ? CloudUsageStore() : nil, followsDebugSettings: true,
                                  isPlus: { PlusStore.shared.isPlus })
        #if DEBUG
        // 시뮬레이터 확인용: -LVQuotaUsed N → 오늘 N번 정리한 것으로 시작
        if UserDefaults.standard.object(forKey: "LVQuotaUsed") != nil {
            quota.set(OrganizeUsage(day: quota.today, count: UserDefaults.standard.integer(forKey: "LVQuotaUsed")))
        }
        #endif
        if usesCloud { quota.observeCloud() }
        return quota
    }

    private var today: String { OrganizeUsage.dayKey(now()) }

    /// 오늘 정리한 횟수
    var usedToday: Int {
        guard let usage, usage.day == today else { return 0 }
        return usage.count
    }

    /// 오늘 쓸 수 있는 횟수 (무료 3 · 라비 플러스 20)
    var dailyLimit: Int { isPlus() ? Self.plusLimit : Self.freeLimit }
    /// 라비 플러스면 남은 횟수 표시를 하지 않는다
    var isPlusUser: Bool { isPlus() }

    /// 오늘 남은 횟수
    var remaining: Int { max(0, dailyLimit - usedToday) }

    /// 상한을 적용하는지 (개발용 "정리 상한 끄기")
    var isEnforced: Bool {
        #if DEBUG
        if followsDebugSettings, UserDefaults.standard.bool(forKey: "LVQuotaOff") { return false }
        #endif
        return true
    }

    /// 오늘은 더 정리하지 않는지. inFlight: 지금 정리 중이라 곧 셀 수
    func isCapped(inFlight: Int = 0) -> Bool {
        #if DEBUG
        if followsDebugSettings, UserDefaults.standard.string(forKey: "LVForceFailure") == "capped" { return true }
        #endif
        guard isEnforced else { return false }
        return usedToday + inFlight >= dailyLimit
    }

    /// 정리 한 번 (성공, 또는 긴 글이 하루 기록이 아니라고 판단된 경우)
    func recordSuccess() {
        set(OrganizeUsage(day: today, count: usedToday + 1))
    }

    /// 개발용: 오늘 횟수를 0으로
    func resetToday() {
        set(OrganizeUsage(day: today, count: 0))
    }

    private func set(_ value: OrganizeUsage) {
        usage = value
        local.save(value)
        cloud?.save(value)
    }

    /// 다른 기기에서 바뀐 값과 합친다
    func mergeFromCloud() {
        guard let cloud else { return }
        let merged = OrganizeUsage.merge(usage, cloud.load())
        guard let merged else { return }
        usage = merged
        local.save(merged)
        if cloud.load() != merged { cloud.save(merged) }
    }

    private func observeCloud() {
        Task {
            for await _ in NotificationCenter.default.notifications(named: NSUbiquitousKeyValueStore.didChangeExternallyNotification) {
                mergeFromCloud()
            }
        }
    }
}
