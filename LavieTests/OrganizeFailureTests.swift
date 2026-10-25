//
//  OrganizeFailureTests.swift
//  LavieTests
//
//  정리 실패 원인 분류(디자인 FailA)와 오프라인 대기 · 다시 연결 시 자동 정리(디자인 OfflineA)
//

import ClaudeForFoundationModels
import Foundation
import FoundationModels
import SwiftData
import Testing
@testable import Lavie

struct OrganizeFailureTests {
    @Test func mapsErrorsToCauses() {
        #expect(OrganizeFailure.classify(DayParserError.timedOut, isOnline: true) == .failed(.slow))
        #expect(OrganizeFailure.classify(URLError(.timedOut), isOnline: true) == .failed(.slow))
        #expect(OrganizeFailure.classify(DayParserError.incomplete, isOnline: true) == .failed(.incomplete))
        #expect(OrganizeFailure.classify(DayParserError.emptyResult, isOnline: true) == .failed(.incomplete))
        #expect(OrganizeFailure.classify(DayParserError.unavailable, isOnline: true) == .failed(.unavailable))
        #expect(OrganizeFailure.classify(ClaudeError.attestationFailed, isOnline: true) == .failed(.verification))
        #expect(OrganizeFailure.classify(ClaudeError.missingCredential, isOnline: true) == .failed(.verification))
        #expect(OrganizeFailure.classify(CocoaError(.featureUnsupported), isOnline: true) == .failed(.unknown))
        #expect(OrganizeFailure.classify(DayParserError.notADay, isOnline: true) == .failed(.notADay))
    }

    @Test func groupsCauses() {
        for cause in [OrganizeFailure.slow, .incomplete, .unavailable, .verification, .unknown] {
            #expect(cause.group == .ourSide)
        }
        #expect(OrganizeFailure.unreadable.group == .badInput)
        #expect(OrganizeFailure.notADay.group == .badInput)
        #expect(OrganizeFailure.Group.ourSide.title == "이번엔 정리를 못 했어요")
        #expect(OrganizeFailure.Group.badInput.title == "정리할 내용을 찾지 못했어요")
    }

    @Test func connectionLossIsOfflineNotFailure() {
        #expect(OrganizeFailure.classify(URLError(.notConnectedToInternet), isOnline: true) == .offline)
        #expect(OrganizeFailure.classify(URLError(.networkConnectionLost), isOnline: true) == .offline)
        #expect(OrganizeFailure.classify(NSError(domain: NSURLErrorDomain, code: URLError.Code.notConnectedToInternet.rawValue), isOnline: true) == .offline)
        // 연결이 없을 때 난 오류는 원인과 상관없이 오프라인으로 본다
        #expect(OrganizeFailure.classify(DayParserError.timedOut, isOnline: false) == .offline)
    }

    /// 예전 기록 · 모르는 코드는 우리 쪽 문제로 본다
    @MainActor
    @Test func legacyCodesAreOurSide() {
        let entry = DayEntry(date: .now)
        entry.pendingInput = "지어낸 글"
        #expect(entry.failure == nil)
        entry.organizeError = "예전 실패 메시지"
        #expect(entry.organizeFailed)
        #expect(entry.failure == .unknown)
        entry.organizeFailure = "generic"
        #expect(entry.failure?.group == .ourSide)
        entry.organizeFailure = OrganizeFailure.slow.rawValue
        #expect(entry.failure == .slow)
        entry.organizeFailure = OrganizeFailure.notADay.rawValue
        #expect(entry.failure?.group == .badInput)
    }
}

struct InputCheckTests {
    @Test(arguments: ["ㅁㄴㅇ", "~!@", "ㅋㅋㅋㅋ", "ㅎㅇ", "!!!", "", "   ", "1234", "😀😀😀", "ㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋㅋ 아 진짜", "a!"])
    func rejectsNothingToOrganize(_ text: String) {
        #expect(!InputCheck.hasContent(text))
    }

    @Test(arguments: ["운동", "산책", "점심 국수", "회사 갔다 옴", "went to the gym", "카페 2시간", "ㅋㅋㅋ 카페 갔음 ㅋㅋㅋㅋ", "산책함 😊", "café"])
    func acceptsDayText(_ text: String) {
        #expect(InputCheck.hasContent(text))
    }

    /// 풀어 쓴 한글(NFD)도 완성형으로 센다
    @Test func countsDecomposedHangul() {
        let decomposed = "점심 국수".decomposedStringWithCanonicalMapping
        #expect(InputCheck.hasContent(decomposed))
    }
}

/// 정리 결과를 바로 돌려주거나 정해진 오류를 내는 파서
private struct StubParser: DayParser {
    var error: Error?

    @concurrent func parse(prompt: String) async throws -> DayPatch {
        if let error { throw error }
        return DayPatch(summary: "지어낸 하루", changes: [BlockChange(action: .add, slot: PatchSlot.from(.morning), text: "공원 산책")])
    }
}

/// 동의 설정(UserDefaults)을 바꾸므로 OrganizeConsentTests와 한 줄로(.serialized) 돈다
extension OrganizeConsentTests {
    private func withConsent(_ consent: OrganizeConsent, _ body: () async throws -> Void) async rethrows {
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: OrganizeConsent.key)
        defer { defaults.set(saved, forKey: OrganizeConsent.key) }
        defaults.set(consent.rawValue, forKey: OrganizeConsent.key)
        try await body()
    }

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    private func network(online: Bool) -> NetworkMonitor {
        let network = NetworkMonitor(monitoring: false)
        network.isOnline = online
        return network
    }

    /// 백그라운드 정리가 끝날 때까지 기다린다
    private func waitUntilDone(_ organizer: DayOrganizer, _ entry: DayEntry) async {
        for _ in 0..<200 where organizer.isRunning(entry) {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func offlineSaveWaitsWithoutCalling() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -500))
            context.insert(entry)
            let organizer = DayOrganizer(network: network(online: false), makeParser: { StubParser(error: CocoaError(.featureUnsupported)) }, usesPhotos: false)

            organizer.organize(entry, text: "지어낸 글", kind: .text, audioDuration: nil)
            #expect(!organizer.isRunning(entry))
            #expect(entry.pendingInput == "지어낸 글")
            #expect(entry.awaitingConnection == true)
            #expect(!entry.organizeFailed)

            // 아직 오프라인이면 다시 연결 처리도 아무것도 하지 않는다
            organizer.resumeWaiting(in: context)
            #expect(!organizer.isRunning(entry))
        }
    }

    @Test func reconnectOrganizesWaitingDaysAndToasts() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -501))
            context.insert(entry)
            let net = network(online: false)
            let organizer = DayOrganizer(network: net, makeParser: { StubParser() }, usesPhotos: false)
            organizer.organize(entry, text: "지어낸 글", kind: .text, audioDuration: nil)

            net.isOnline = true
            organizer.resumeWaiting(in: context)
            #expect(organizer.isRunning(entry))
            #expect(organizer.isResumed(entry))
            await waitUntilDone(organizer, entry)

            #expect(entry.pendingInput == nil)
            #expect(entry.awaitingConnection == nil)
            #expect(!entry.blocks.isEmpty)
            #expect(organizer.toast == "연결돼서 하루를 정리했어요")
        }
    }

    @Test func droppedConnectionBecomesWaitingNotFailure() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -502))
            context.insert(entry)
            let organizer = DayOrganizer(network: network(online: true), makeParser: { StubParser(error: URLError(.networkConnectionLost)) }, usesPhotos: false)

            organizer.organize(entry, text: "지어낸 글", kind: .text, audioDuration: nil)
            await waitUntilDone(organizer, entry)
            #expect(entry.awaitingConnection == true)
            #expect(!entry.organizeFailed)
        }
    }

    @Test func realFailureIsNotRetriedAutomatically() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -503))
            context.insert(entry)
            let organizer = DayOrganizer(network: network(online: true), makeParser: { StubParser(error: DayParserError.timedOut) }, usesPhotos: false)

            organizer.organize(entry, text: "지어낸 글", kind: .text, audioDuration: nil)
            await waitUntilDone(organizer, entry)
            #expect(entry.failure == .slow)
            #expect(entry.awaitingConnection == nil)

            organizer.resumeWaiting(in: context)
            #expect(!organizer.isRunning(entry), "실패한 날은 사용자가 다시 시도할 때만")
        }
    }

    @Test func declinedConsentNeverWaitsOrResumes() async throws {
        try await withConsent(.declined) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -504))
            context.insert(entry)
            let organizer = DayOrganizer(network: network(online: false), makeParser: { StubParser() }, usesPhotos: false)

            organizer.organize(entry, text: "지어낸 글", kind: .text, audioDuration: nil)
            #expect(entry.awaitingConnection == nil, "동의하지 않은 날엔 연결 대기 표시가 없다")
            organizer.resumeWaiting(in: context)
            #expect(!organizer.isRunning(entry))
        }
    }

    @Test func rewriteReplacesPendingText() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -505))
            context.insert(entry)
            let organizer = DayOrganizer(network: network(online: false), makeParser: { StubParser() }, usesPhotos: false)
            organizer.organize(entry, text: "처음 글", kind: .text, audioDuration: nil)

            organizer.rewrite(entry, text: "고친 글", kind: .text, audioDuration: nil)
            #expect(entry.pendingInput == "고친 글")
        }
    }

    /// 실패 · 연결 대기 카드의 삭제: 정리 못 한 글과 그 원문을 지우고, 이미 정리된 원문은 남긴다
    @Test func discardDropsPendingTextOnly() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -507))
            context.insert(entry)
            entry.inputs = [RawInput(createdAt: .now, kind: .text, text: "아침에 공원 산책")]

            let organizer = DayOrganizer(network: network(online: true), makeParser: { CountingParser() }, usesPhotos: false)
            organizer.organize(entry, text: "ㅋㅋㅋㅋ", kind: .text, audioDuration: nil)
            #expect(entry.failure == .unreadable)
            organizer.discard(entry)
            #expect(entry.pendingInput == nil)
            #expect(!entry.organizeFailed)
            #expect(entry.inputs.map(\.text) == ["아침에 공원 산책"])

            // 연결 대기도 지우면 다시 연결돼도 정리하지 않는다
            let offline = DayOrganizer(network: network(online: false), makeParser: { CountingParser() }, usesPhotos: false)
            offline.organize(entry, text: "점심은 국수", kind: .text, audioDuration: nil)
            #expect(entry.awaitingConnection == true)
            offline.discard(entry)
            #expect(entry.pendingInput == nil && entry.awaitingConnection == nil)
            #expect(entry.inputs.count == 1)
        }
    }

    /// 정리할 내용이 없는 글은 보내지 않고 입력 문제로 둔다 (오프라인이어도)
    @Test func meaninglessInputIsNotSent() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -506))
            context.insert(entry)
            let parser = CountingParser()
            let organizer = DayOrganizer(network: network(online: true), makeParser: { parser }, usesPhotos: false)

            organizer.organize(entry, text: "ㅋㅋㅋㅋ", kind: .text, audioDuration: nil)
            #expect(!organizer.isRunning(entry))
            #expect(parser.calls.value == 0)
            #expect(entry.failure == .unreadable)
            #expect(entry.pendingInput == "ㅋㅋㅋㅋ")

            let offline = DayOrganizer(network: network(online: false), makeParser: { parser }, usesPhotos: false)
            offline.organize(entry, text: "~!@", kind: .text, audioDuration: nil)
            #expect(entry.awaitingConnection == nil)
            #expect(entry.failure?.group == .badInput)

            // 다시 작성하기: 새 글로 바꿔 정리한다
            organizer.rewrite(entry, text: "공원 산책하고 국수 먹음", kind: .text, audioDuration: nil)
            await waitUntilDone(organizer, entry)
            #expect(parser.calls.value == 1)
            #expect(entry.pendingInput == nil)
            #expect(!entry.organizeFailed)
        }
    }

    /// 모델이 하루 이야기가 아니라고 하면 입력 문제
    @Test func notADayPatchIsBadInput() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -507))
            context.insert(entry)
            let organizer = DayOrganizer(network: network(online: true), makeParser: { NotADayParser() }, usesPhotos: false)

            organizer.organize(entry, text: "바나나 우주선 파란 냉장고", kind: .text, audioDuration: nil)
            await waitUntilDone(organizer, entry)
            #expect(entry.failure == .notADay)
            #expect(entry.failure?.group == .badInput)
            #expect(entry.blocks.isEmpty)
            #expect(entry.pendingInput != nil)
        }
    }
}

/// 몇 번 불렸는지 센다
private final class CallCount: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = 0
    var value: Int { lock.withLock { _value } }
    func add() { lock.withLock { _value += 1 } }
}

private struct CountingParser: DayParser {
    let calls = CallCount()

    @concurrent func parse(prompt: String) async throws -> DayPatch {
        calls.add()
        return DayPatch(summary: "지어낸 하루", changes: [BlockChange(action: .add, slot: PatchSlot.from(.morning), text: "공원 산책")])
    }
}

private struct NotADayParser: DayParser {
    @concurrent func parse(prompt: String) async throws -> DayPatch {
        DayPatch(summary: "", changes: [], notADay: true)
    }
}

@MainActor
struct RicherHintTests {
    @Test func onlyWhenFewSlotsAndOncePerDay() throws {
        let defaults = try #require(UserDefaults(suiteName: "RicherHintTests"))
        defaults.removePersistentDomain(forName: "RicherHintTests")
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 12))!
        #expect(DayOrganizer.richerHint(filledSlots: 3, now: day, defaults: defaults) == nil)
        #expect(DayOrganizer.richerHint(filledSlots: 2, now: day, defaults: defaults) == DayOrganizer.richerHintText)
        #expect(DayOrganizer.richerHint(filledSlots: 1, now: day, defaults: defaults) == nil, "같은 날 두 번은 안 뜬다")
        #expect(DayOrganizer.richerHint(filledSlots: 1, now: day.addingTimeInterval(86_400), defaults: defaults) != nil)
    }
}
