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
        #expect(OrganizeFailure.classify(CocoaError(.featureUnsupported), isOnline: true) == .failed(nil))
    }

    @Test func connectionLossIsOfflineNotFailure() {
        #expect(OrganizeFailure.classify(URLError(.notConnectedToInternet), isOnline: true) == .offline)
        #expect(OrganizeFailure.classify(URLError(.networkConnectionLost), isOnline: true) == .offline)
        #expect(OrganizeFailure.classify(NSError(domain: NSURLErrorDomain, code: URLError.Code.notConnectedToInternet.rawValue), isOnline: true) == .offline)
        // 연결이 없을 때 난 오류는 원인과 상관없이 오프라인으로 본다
        #expect(OrganizeFailure.classify(DayParserError.timedOut, isOnline: false) == .offline)
    }

    @MainActor
    @Test func legacyErrorStringHasNoCause() {
        let entry = DayEntry(date: .now)
        entry.pendingInput = "지어낸 글"
        entry.organizeError = "예전 실패 메시지"
        #expect(entry.organizeFailed)
        #expect(entry.failure == nil)
        entry.organizeFailure = "unknown-code"
        #expect(entry.failure == nil)
        entry.organizeFailure = OrganizeFailure.slow.rawValue
        #expect(entry.failure == .slow)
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
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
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

    @Test func reviseReplacesPendingText() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -505))
            context.insert(entry)
            let organizer = DayOrganizer(network: network(online: false), makeParser: { StubParser() }, usesPhotos: false)
            organizer.organize(entry, text: "처음 글", kind: .text, audioDuration: nil)

            organizer.revise(entry, text: "고친 글", kind: .text, audioDuration: nil)
            #expect(entry.pendingInput == "고친 글")
        }
    }

    @Test func keepForManualMovesTextOutOfPending() async throws {
        try await withConsent(.accepted) {
            let context = try makeContext()
            let entry = DayEntry(date: Date.now.startOfDay.adding(days: -506))
            context.insert(entry)
            let organizer = DayOrganizer(network: network(online: true), makeParser: { StubParser(error: DayParserError.incomplete) }, usesPhotos: false)
            organizer.organize(entry, text: "지어낸 글", kind: .text, audioDuration: nil)
            await waitUntilDone(organizer, entry)

            organizer.keepForManual(entry)
            #expect(entry.pendingInput == nil)
            #expect(!entry.organizeFailed)
            #expect(entry.manualNote == "지어낸 글")
        }
    }
}
