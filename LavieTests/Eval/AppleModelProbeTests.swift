//
//  AppleModelProbeTests.swift
//  LavieTests
//
//  Apple Foundation Models(온디바이스 · PCC) 사용 가능 여부 확인용.
//  TEST_RUNNER_LAVIE_PROBE=1 일 때만 돈다.
//

import Foundation
import FoundationModels
import Testing
@testable import Lavie

@Suite(.enabled(if: ProcessInfo.processInfo.environment["LAVIE_PROBE"] == "1"))
struct AppleModelProbeTests {
    @Test func onDeviceAvailability() {
        let model = SystemLanguageModel.default
        probeLog("── 온디바이스 availability:", String(describing: model.availability))
        probeLog("── 지원 언어 ko 포함:", model.supportedLanguages.contains { $0.languageCode?.identifier == "ko" })
    }
}

/// Apple Foundation Models(온디바이스. 나중에 PCC도 같은 모양)로 DayPatch를 받는 비교용 파서
nonisolated struct AppleDayParser: DayParser {
    var instructions: String = DayContext.instructions

    @concurrent func parse(prompt: String) async throws -> DayPatch {
        let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: instructions)
        let response = try await session.respond(to: prompt, generating: DayPatch.self)
        return response.content
    }
}
