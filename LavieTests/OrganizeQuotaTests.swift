//
//  OrganizeQuotaTests.swift
//  LavieTests
//
//  하루 정리 횟수 상한(디자인 LimitA): 세는 규칙 · 날짜 바뀜 · iCloud 키값 합치기 · 다음 날 자동 정리 · 기록 길이
//

import Foundation
import SwiftData
import Testing
@testable import Lavie

/// 테스트에서 시각을 옮긴다
@MainActor
private final class TestClock {
    var now: Date
    init(_ now: Date) { self.now = now }
}

/// 2026-10-24 12:00 (기기 타임존)
@MainActor
private func noon() -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 24, hour: 12))!
}

@MainActor
struct OrganizeQuotaTests {
    @Test func mergeTakesMaxOnSameDayAndLaterDayOtherwise() {
        let a = OrganizeUsage(day: "2026-10-24", count: 1)
        let b = OrganizeUsage(day: "2026-10-24", count: 3)
        let older = OrganizeUsage(day: "2026-10-23", count: 3)
        #expect(OrganizeUsage.merge(a, b) == b)
        #expect(OrganizeUsage.merge(b, a) == b)
        #expect(OrganizeUsage.merge(older, a) == a)
        #expect(OrganizeUsage.merge(a, older) == a)
        #expect(OrganizeUsage.merge(nil, a) == a)
        #expect(OrganizeUsage.merge(a, nil) == a)
        #expect(OrganizeUsage.merge(nil, nil) == nil)
        #expect(OrganizeUsage(dictionary: a.dictionary) == a)
        #expect(OrganizeUsage(dictionary: ["day": "2026-10-24"]) == nil)
    }

    @Test func capsAtLimitAndResetsAtMidnight() {
        let clock = TestClock(noon())
        let quota = OrganizeQuota(local: MemoryUsageStore(), now: { clock.now })
        #expect(quota.remaining == OrganizeQuota.freeLimit)
        for _ in 0..<(OrganizeQuota.freeLimit - 1) { quota.recordSuccess() }
        #expect(quota.remaining == 1)
        #expect(!quota.isCapped())
        #expect(quota.isCapped(inFlight: 1), "정리 중인 것도 곧 센다")
        quota.recordSuccess()
        #expect(quota.isCapped())

        // 같은 날 밤 11시 59분: 아직 상한
        clock.now = Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: noon())!
        #expect(quota.isCapped())
        // 자정이 지나면 다시 센다
        clock.now = noon().startOfDay.adding(days: 1).addingTimeInterval(60)
        #expect(quota.usedToday == 0)
        #expect(!quota.isCapped())
        quota.recordSuccess()
        #expect(quota.usage == OrganizeUsage(day: "2026-10-25", count: 1))
    }

    @Test func writesBothStoresAndMergesExternalChange() {
        let clock = TestClock(noon())
        let local = MemoryUsageStore()
        let cloud = MemoryUsageStore(OrganizeUsage(day: "2026-10-24", count: 2))
        let quota = OrganizeQuota(local: local, cloud: cloud, now: { clock.now })
        // 다시 설치해도 iCloud 값이 남는다
        #expect(quota.usedToday == 2)
        quota.recordSuccess()
        #expect(local.usage == OrganizeUsage(day: "2026-10-24", count: 3))
        #expect(cloud.usage == OrganizeUsage(day: "2026-10-24", count: 3))

        // 다른 기기가 같은 날 더 적게 썼으면 큰 쪽을 남긴다
        cloud.usage = OrganizeUsage(day: "2026-10-24", count: 1)
        quota.mergeFromCloud()
        #expect(quota.usedToday == 3)
        #expect(cloud.usage?.count == 3)

        // 다음 날 값이 오면 그쪽을 쓴다
        cloud.usage = OrganizeUsage(day: "2026-10-25", count: 1)
        quota.mergeFromCloud()
        #expect(local.usage == OrganizeUsage(day: "2026-10-25", count: 1))
        // 이 기기는 아직 24일: 다음 날 값만 남으므로 오늘(24일)은 0번으로 본다
        #expect(quota.usedToday == 0)
    }

    @Test func plusRaisesTheLimit() {
        var plus = false
        let quota = OrganizeQuota(local: MemoryUsageStore(OrganizeUsage(day: OrganizeUsage.dayKey(.now), count: OrganizeQuota.freeLimit)),
                                  isPlus: { plus })
        #expect(quota.isCapped(), "무료 3번을 다 썼다")
        plus = true
        #expect(!quota.isCapped(), "라비 플러스면 20번까지")
        #expect(quota.remaining == OrganizeQuota.plusLimit - OrganizeQuota.freeLimit)
    }

    @Test func resetTodayClearsCount() {
        let quota = OrganizeQuota(local: MemoryUsageStore(OrganizeUsage(day: OrganizeUsage.dayKey(.now), count: OrganizeQuota.freeLimit)))
        #expect(quota.isCapped())
        quota.resetToday()
        #expect(quota.remaining == OrganizeQuota.freeLimit)
    }
}

struct SlowOrganizeTitleTests {
    @MainActor
    @Test func titleChangesAfterTwentyAndFortySeconds() {
        #expect(OrganizingBanner.progressTitle(elapsed: 0) == "하루를 정리하고 있어요…")
        #expect(OrganizingBanner.progressTitle(elapsed: 9.9) == "하루를 정리하고 있어요…")
        #expect(OrganizingBanner.progressTitle(elapsed: 10) == "오늘 하루가 알찼나 봐요. 꼼꼼히 정리하고 있어요.")
        #expect(OrganizingBanner.progressTitle(elapsed: 20) == "거의 다 됐어요. 조금만 기다려 주세요!")
        #expect(OrganizingBanner.progressTitle(elapsed: 0, appending: true) == "기록을 추가하고 있어요…")
    }
}

struct InputLengthTests {
    @Test func limitIsOneThousandCharacters() {
        #expect(InputCheck.maxLength == 1_000)
        #expect(!InputCheck.isTooLong(String(repeating: "가", count: 1_000)))
        #expect(InputCheck.isTooLong(String(repeating: "가", count: 1_001)))
        // 앞뒤 공백은 세지 않는다
        #expect(!InputCheck.isTooLong("  " + String(repeating: "a", count: 1_000) + "\n\n"))
        // 이모지 · 조합 글자는 보이는 한 글자로 센다
        #expect(InputCheck.length("👨‍👩‍👧 산책") == 4)
    }

    @Test func counterNearLimit() {
        #expect(!InputCheck.showsCounter(String(repeating: "가", count: 799)))
        #expect(InputCheck.showsCounter(String(repeating: "가", count: 800)))
        #expect(InputCheck.counterText(String(repeating: "가", count: 850)) == "850 / 1,000")
        #expect(InputCheck.counterText(String(repeating: "가", count: 1_200)) == "1,200 / 1,000")
        #expect(InputCheck.tooLongMessage == "한 번에 1,000자까지 정리할 수 있어요. 나눠서 기록해 주세요.")
    }
}

// MARK: - DayOrganizer와 함께 (동의 설정을 바꾸므로 OrganizeConsentTests와 한 줄로 돈다)

private struct QuotaStubParser: DayParser {
    var error: Error?
    var notADay = false
    let calls = QuotaCallCount()

    @concurrent func parse(prompt: String) async throws -> DayPatch {
        calls.add()
        if let error { throw error }
        if notADay { return DayPatch(summary: "", changes: [], notADay: true) }
        return DayPatch(summary: "지어낸 하루", changes: [BlockChange(action: .add, slot: PatchSlot.from(.morning), text: "공원 산책")])
    }
}

private final class QuotaCallCount: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = 0
    var value: Int { lock.withLock { _value } }
    func add() { lock.withLock { _value += 1 } }
}

extension OrganizeConsentTests {
    private func withAccepted(_ body: () async throws -> Void) async rethrows {
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: OrganizeConsent.key)
        defer { defaults.set(saved, forKey: OrganizeConsent.key) }
        defaults.set(OrganizeConsent.accepted.rawValue, forKey: OrganizeConsent.key)
        try await body()
    }

    private func quotaContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    private func onlineNetwork(_ online: Bool = true) -> NetworkMonitor {
        let network = NetworkMonitor(monitoring: false)
        network.isOnline = online
        return network
    }

    private func waitAll(_ organizer: DayOrganizer) async {
        for _ in 0..<300 where !organizer.running.isEmpty {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    /// 결과가 붙은 성공만 센다. 실패 · 입력 문제 · 연결 대기 · 동의 전 저장은 세지 않는다
    @Test func successAndLongNotADayCount() async throws {
        try await withAccepted {
            let context = try quotaContext()
            let quota = OrganizeQuota(local: MemoryUsageStore())
            func day(_ offset: Int) -> DayEntry {
                let entry = DayEntry(date: Date.now.startOfDay.adding(days: -600 - offset))
                context.insert(entry)
                return entry
            }

            // 우리 쪽 실패
            let failing = DayOrganizer(network: onlineNetwork(), makeParser: { QuotaStubParser(error: DayParserError.timedOut) }, usesPhotos: false, quota: quota)
            failing.organize(day(0), text: "공원 산책하고 국수 먹음", kind: .text, audioDuration: nil)
            await waitAll(failing)
            #expect(quota.usedToday == 0)

            // 입력 문제: 보내기 전 검사 · 모델이 하루가 아니라고 함
            let notADay = DayOrganizer(network: onlineNetwork(), makeParser: { QuotaStubParser(notADay: true) }, usesPhotos: false, quota: quota)
            notADay.organize(day(1), text: "ㅋㅋㅋㅋ", kind: .text, audioDuration: nil)
            notADay.organize(day(2), text: "바나나 우주선 파란 냉장고", kind: .text, audioDuration: nil)
            await waitAll(notADay)
            #expect(quota.usedToday == 0)

            // 긴 글을 읽고 하루가 아니라고 한 건 센다 (그만큼 비용이 들었다)
            notADay.organize(day(6), text: String(repeating: "책에 나온 문장을 길게 옮겨 적은 글. ", count: 12), kind: .text, audioDuration: nil)
            await waitAll(notADay)
            #expect(quota.usedToday == 1)
            quota.resetToday()

            // 연결 대기 · 정리 중 연결 끊김
            let offline = DayOrganizer(network: onlineNetwork(false), makeParser: { QuotaStubParser() }, usesPhotos: false, quota: quota)
            offline.organize(day(3), text: "공원 산책하고 국수 먹음", kind: .text, audioDuration: nil)
            let dropped = DayOrganizer(network: onlineNetwork(), makeParser: { QuotaStubParser(error: URLError(.networkConnectionLost)) }, usesPhotos: false, quota: quota)
            dropped.organize(day(4), text: "공원 산책하고 국수 먹음", kind: .text, audioDuration: nil)
            await waitAll(dropped)
            #expect(quota.usedToday == 0)

            // 성공은 한 번 센다
            let ok = DayOrganizer(network: onlineNetwork(), makeParser: { QuotaStubParser() }, usesPhotos: false, quota: quota)
            let done = day(5)
            ok.organize(done, text: "공원 산책하고 국수 먹음", kind: .text, audioDuration: nil)
            await waitAll(ok)
            #expect(!done.blocks.isEmpty)
            #expect(quota.usedToday == 1)

            // 다시 기록하기로 지워도 돌려주지 않는다
            done.wipe(in: context)
            #expect(quota.usedToday == 1)
        }
    }

    @Test func declinedSaveDoesNotCount() async throws {
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: OrganizeConsent.key)
        defer { defaults.set(saved, forKey: OrganizeConsent.key) }
        defaults.set(OrganizeConsent.declined.rawValue, forKey: OrganizeConsent.key)

        let context = try quotaContext()
        let quota = OrganizeQuota(local: MemoryUsageStore())
        let entry = DayEntry(date: Date.now.startOfDay.adding(days: -620))
        context.insert(entry)
        let organizer = DayOrganizer(network: onlineNetwork(), makeParser: { QuotaStubParser() }, usesPhotos: false, quota: quota)
        organizer.organize(entry, text: "공원 산책하고 국수 먹음", kind: .text, audioDuration: nil)
        #expect(quota.usedToday == 0)
        #expect(entry.awaitingQuota == nil)
    }

    /// 상한이면 보내지 않고 저장만 한다. 연결 대기 · 실패와 다른 상태다
    @Test func cappedSavesWithoutCalling() async throws {
        try await withAccepted {
            let context = try quotaContext()
            let quota = OrganizeQuota(local: MemoryUsageStore(OrganizeUsage(day: OrganizeUsage.dayKey(.now), count: OrganizeQuota.freeLimit)))
            let parser = QuotaStubParser()
            let organizer = DayOrganizer(network: onlineNetwork(), makeParser: { parser }, usesPhotos: false, quota: quota)
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -630))
            context.insert(entry)

            organizer.organize(entry, text: "공원 산책하고 국수 먹음", kind: .text, audioDuration: nil)
            #expect(!organizer.isRunning(entry))
            #expect(parser.calls.value == 0)
            #expect(entry.awaitingQuota == true)
            #expect(entry.awaitingConnection == nil)
            #expect(!entry.organizeFailed)
            #expect(entry.pendingInput == "공원 산책하고 국수 먹음")

            // 아직 같은 날이면 다시 시도해도 그대로
            organizer.resumeWaiting(in: context)
            #expect(!organizer.isRunning(entry))
            #expect(parser.calls.value == 0)

            // 다시 기록하기는 상태를 지운다
            entry.wipe(in: context)
            #expect(entry.awaitingQuota == nil)
        }
    }

    /// 마지막 한 번이 정리 중이면 다음 글은 기다린다
    @Test func inFlightOrganizeReservesQuota() async throws {
        try await withAccepted {
            let context = try quotaContext()
            let quota = OrganizeQuota(local: MemoryUsageStore(OrganizeUsage(day: OrganizeUsage.dayKey(.now), count: OrganizeQuota.freeLimit - 1)))
            let organizer = DayOrganizer(network: onlineNetwork(), makeParser: { QuotaStubParser() }, usesPhotos: false, quota: quota)
            let a = DayEntry(date: Date.now.startOfDay.adding(days: -640))
            let b = DayEntry(date: Date.now.startOfDay.adding(days: -641))
            context.insert(a)
            context.insert(b)
            organizer.organize(a, text: "공원 산책하고 국수 먹음", kind: .text, audioDuration: nil)
            organizer.organize(b, text: "도서관 갔다가 김밥 먹음", kind: .text, audioDuration: nil)
            #expect(organizer.isRunning(a))
            #expect(organizer.startTime(of: a) != nil, "시작 시각을 남겨 오래 걸리면 문구를 바꾼다")
            #expect(b.awaitingQuota == true)
            await waitAll(organizer)
            #expect(organizer.startTime(of: a) == nil)
            #expect(quota.usedToday == OrganizeQuota.freeLimit)
        }
    }

    /// 다음 날: 오래 기다린 글부터 상한까지 정리하고, 남은 글은 다시 기다린다
    @Test func nextDayOrganizesOldestFirstUpToCap() async throws {
        try await withAccepted {
            let context = try quotaContext()
            let clock = TestClock(noon())
            let quota = OrganizeQuota(local: MemoryUsageStore(OrganizeUsage(day: "2026-10-24", count: OrganizeQuota.freeLimit)), now: { clock.now })
            let organizer = DayOrganizer(network: onlineNetwork(), makeParser: { QuotaStubParser() }, usesPhotos: false, quota: quota)

            // 저장한 시각이 다른 네 날 (날짜 순서와 저장 순서를 일부러 다르게)
            var entries: [DayEntry] = []
            for (i, minutesAgo) in [10, 40, 20, 30].enumerated() {
                let entry = DayEntry(date: Date.now.startOfDay.adding(days: -650 - i))
                context.insert(entry)
                entry.inputs = [RawInput(createdAt: noon().addingTimeInterval(Double(-minutesAgo * 60)), kind: .text, text: "공원 산책하고 국수 먹음 \(i)")]
                // 상한이라 미뤄 둔 상태 (기록 화면에서 저장한 것과 같다)
                entry.pendingInput = entry.inputs[0].text
                organizer.retry(entry)
                entries.append(entry)
            }
            #expect(entries.allSatisfy { $0.awaitingQuota == true })
            #expect(entries.allSatisfy { !organizer.isRunning($0) })

            // 다음 날 실행
            clock.now = noon().adding(days: 1)
            // 이날은 이미 세 번만 남은 상태로 (네 글 중 세 개만 정리되게)
            for _ in 0..<(OrganizeQuota.freeLimit - 3) { quota.recordSuccess() }
            organizer.resumeWaiting(in: context)
            // 40분 · 30분 · 20분 전에 쓴 글이 먼저 (10분 전 글은 남는다)
            #expect(organizer.isRunning(entries[1]))
            #expect(organizer.isRunning(entries[3]))
            #expect(organizer.isRunning(entries[2]))
            #expect(!organizer.isRunning(entries[0]))
            #expect(entries[0].awaitingQuota == true)
            await waitAll(organizer)

            for i in [1, 2, 3] {
                #expect(entries[i].pendingInput == nil)
                #expect(entries[i].awaitingQuota == nil)
                #expect(!entries[i].blocks.isEmpty)
            }
            #expect(organizer.toast == "미뤄 둔 기록을 정리했어요")
            #expect(quota.usedToday == OrganizeQuota.freeLimit)
            #expect(entries[0].awaitingQuota == true)
            #expect(entries[0].pendingInput != nil)

            // 그다음 날 남은 글도 정리된다
            clock.now = noon().adding(days: 2)
            organizer.resumeWaiting(in: context)
            await waitAll(organizer)
            #expect(entries[0].pendingInput == nil)
            #expect(quota.usedToday == 1)
        }
    }
}

@MainActor
struct DayQuotaDedupeTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    /// 한 기기에서 상한으로 미뤄 둔 글이 다른 기기의 같은 날로 합쳐져도 미뤄 둔 상태가 남는다
    @Test func mergeCarriesAwaitingQuota() throws {
        let context = try makeContext()
        let date = Date.now.startOfDay.adding(days: -700)
        let keeper = DayEntry(date: date)
        keeper.createdAt = date.addingTimeInterval(10)
        let other = DayEntry(date: date)
        other.createdAt = date.addingTimeInterval(20)
        other.pendingInput = "지어낸 글"
        other.awaitingQuota = true
        context.insert(keeper)
        context.insert(other)
        DayDedupe.run(in: context)
        let left = try context.fetch(FetchDescriptor<DayEntry>())
        #expect(left.count == 1)
        #expect(left.first?.pendingInput == "지어낸 글")
        #expect(left.first?.awaitingQuota == true)
    }

    /// 둘 다 미뤄 둔 글이 있으면 이어 붙이고 상태는 새 쪽을 따른다
    @Test func mergeBothPendingTakesNewerState() throws {
        let context = try makeContext()
        let date = Date.now.startOfDay.adding(days: -701)
        let keeper = DayEntry(date: date)
        keeper.createdAt = date.addingTimeInterval(10)
        keeper.pendingInput = "처음 글"
        keeper.awaitingConnection = true
        keeper.updatedAt = date.addingTimeInterval(100)
        let other = DayEntry(date: date)
        other.createdAt = date.addingTimeInterval(20)
        other.pendingInput = "나중 글"
        other.awaitingQuota = true
        other.updatedAt = date.addingTimeInterval(200)
        DayDedupe.merge(other, into: keeper)
        #expect(keeper.pendingInput == "처음 글\n나중 글")
        #expect(keeper.awaitingQuota == true)
        #expect(keeper.awaitingConnection == nil)
    }
}
