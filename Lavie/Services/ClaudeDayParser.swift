//
//  ClaudeDayParser.swift
//  Lavie
//
//  Claude for Foundation Models로 DayPatch를 받는다.
//  인증: Debug는 API 키(Lavie/Config/Secrets.plist), 출시 빌드는 App Attest(키 없이 기기 인증).
//

import ClaudeForFoundationModels
import Foundation
import FoundationModels

nonisolated struct ClaudeDayParser: DayParser {
    /// 기본: Sonnet 5.5. 품질 비교(2026-10-15, 샘플 9개 × 3회)에서 정답률 99.6%로 가장 높고 빨랐다.
    /// thinking 설정은 보내지 않는다 → 모델 기본값(adaptive)으로 동작. 패키지 기본값인 display: summarized는 보내지 않는다.
    static let sonnet = ClaudeModel(
        id: ClaudeModel.sonnet5_5.id,
        capabilities: .init(effortLevels: ClaudeModel.sonnet5_5.capabilities.effortLevels, structuredOutput: true)
    )

    /// 비교용 Haiku 5.5 (약 1/12 비용, 덧붙이기 · 음악 처리가 약했다)
    static let haiku = ClaudeModel(
        id: ClaudeModel.haiku5_5.id,
        capabilities: .init(effortLevels: ClaudeModel.haiku5_5.capabilities.effortLevels, structuredOutput: true)
    )

    let auth: AuthMode
    var model: ClaudeModel = Self.sonnet
    /// 추론 강도. 속도 비교(2026-10-17, 9샘플 × 2회): medium이 기본(high) 대비 평균 4.3→3.4초,
    /// 정답률 99.4→98.8%로 거의 같아서 medium을 쓴다. nil이면 모델 기본값
    var effort: ClaudeModel.Effort? = .medium
    var instructions: String = DayContext.instructions
    /// 테스트 · 디버그용: 모델 원본 JSON
    var onRawResponse: (@Sendable (String) -> Void)?
    /// 테스트 · 디버그용: 토큰 사용량
    var onUsage: (@Sendable (String) -> Void)?

    /// 실측: 구조화 출력이 가끔 필수 필드를 빠뜨려 디코딩에 실패하고, 드물게 응답 없이 멈춘다.
    /// → 호출마다 자체 시간 제한을 두고, 실패하면 한 번 더 시도한다.
    static let maxAttempts = 2
    static let timeout: Duration = .seconds(30)

    @concurrent func parse(prompt: String) async throws -> DayPatch {
        var lastError: Error = DayParserError.emptyResult
        for attempt in 1...Self.maxAttempts {
            do {
                return try await withTimeout(Self.timeout) { try await parseOnce(prompt) }
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as ClaudeError where error.isCredentialProblem {
                OrganizeLog.attemptFailed(attempt, error)
                throw error
            } catch {
                OrganizeLog.attemptFailed(attempt, error)
                lastError = error
            }
        }
        throw lastError
    }

    @concurrent private func parseOnce(_ prompt: String) async throws -> DayPatch {
        let model = ClaudeLanguageModel(name: model, auth: auth, fixedEffort: effort)
        // 매 호출 새 세션: 이전 대화를 다시 보내지 않는다(토큰 절약)
        let session = LanguageModelSession(model: model, instructions: instructions)
        let response = try await session.respond(
            to: prompt,
            generating: DayPatch.self,
            options: GenerationOptions(maximumResponseTokens: 3_000)
        )
        onRawResponse?(response.rawContent.jsonString)
        onUsage?(String(describing: session.usage))
        try Self.validate(response.content)
        return response.content
    }

    /// 잘린 · 빈 응답을 거른다 (던지면 parse가 한 번 더 시도한다)
    nonisolated static func validate(_ patch: DayPatch) throws {
        // 하루 이야기가 아니라는 답은 changes · summary가 비어도 정상이다
        if patch.notADay { return }
        // 바뀐 블록이 없어도 정상일 수 있다: 기존 일에 감상만 덧붙인 입력 등 (실측 2026-10-22,
        // 이걸 실패로 보면 다시 시도해도 매번 같은 결과라 정리가 영영 안 끝났다). 잘린 · 빈 응답은 아래에서 거른다.
        // 스스로 센 개수의 절반도 못 내면 중간에 멈춘 것으로 본다 (실측: ±1은 흔해서 허용)
        if patch.changes.count * 2 < patch.changeCount {
            throw DayParserError.incomplete
        }
        // 실측: 모든 필드를 빈 값으로 채운 "빈 응답"이 가끔 온다 (스키마상 유효해서 따로 걸러야 한다)
        if patch.isBlank {
            throw DayParserError.incomplete
        }
    }
}

nonisolated enum DayParserError: LocalizedError {
    case emptyResult
    case incomplete
    case timedOut
    case unavailable
    /// 모델이 하루 이야기가 아니라고 답함 (DayPatch.notADay)
    case notADay

    var errorDescription: String? {
        switch self {
        case .emptyResult, .incomplete: "정리 결과가 비어 있어요. 다시 시도해 주세요."
        case .timedOut: "응답이 너무 오래 걸려요. 네트워크를 확인하고 다시 시도해 주세요."
        case .unavailable: "지금은 정리할 수 없어요. 원문은 저장되어 있어요."
        case .notADay: "정리할 내용을 찾지 못했어요."
        }
    }
}

/// 작업과 타이머를 경쟁시켜 먼저 끝나는 쪽을 쓴다.
/// TaskGroup은 취소를 무시하고 멈춘 작업을 끝까지 기다리므로, 먼저 온 결과로 바로 돌아간다.
/// 작업 · 타이머 모두 detached로 돌려 호출한 쪽(메인 등)이 바빠도 타이머가 울리게 한다.
nonisolated func withTimeout<T: Sendable>(
    _ limit: Duration,
    _ operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    let gate = ResumeOnce<T>()
    return try await withCheckedThrowingContinuation { continuation in
        gate.set(continuation)
        let work = Task.detached {
            do { gate.resume(with: .success(try await operation())) } catch { gate.resume(with: .failure(error)) }
        }
        Task.detached {
            try? await Task.sleep(for: limit)
            work.cancel()
            gate.resume(with: .failure(DayParserError.timedOut))
        }
    }
}

private nonisolated final class ResumeOnce<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Error>?

    func set(_ continuation: CheckedContinuation<T, Error>) {
        lock.withLock { self.continuation = continuation }
    }

    func resume(with result: Result<T, Error>) {
        let pending = lock.withLock { () -> CheckedContinuation<T, Error>? in
            defer { continuation = nil }
            return continuation
        }
        pending?.resume(with: result)
    }
}

private extension ClaudeError {
    /// 키 · 기기 인증 문제는 재시도해도 소용없다
    nonisolated var isCredentialProblem: Bool {
        switch self {
        case .missingCredential, .attestationUnsupported, .attestationFailed: true
        default: false
        }
    }
}

enum DayParsers {
    /// API 키는 시뮬레이터 전용이다: Secrets.plist는 기기용 빌드(Debug 포함)와 Release에서 빠진다.
    /// - 기기: App Attest (Debug · Release 모두)
    /// - 시뮬레이터: 키가 있으면 키, 없으면 가짜 파서 (App Attest는 시뮬레이터에서 안 된다)
    /// - Release에서 클라이언트 ID가 없으면 가짜 결과 대신 에러
    static func make() -> DayParser {
        #if DEBUG
        // 시뮬레이터 확인용: -LVMockParser YES → API를 부르지 않고 가짜 결과
        if UserDefaults.standard.bool(forKey: "LVMockParser") { return MockDayParser() }
        if let key = Secrets.anthropicAPIKey {
            return ClaudeDayParser(auth: .apiKey(key))
        }
        #endif
        #if targetEnvironment(simulator)
        return MockDayParser()
        #else
        if let clientID = Secrets.anthropicClientID {
            return ClaudeDayParser(auth: .appAttest(clientID: clientID))
        }
        #if DEBUG
        return MockDayParser()
        #else
        return UnavailableDayParser()
        #endif
        #endif
    }
}

/// 출시 빌드에서 인증 설정이 빠졌을 때. 가짜 결과를 보여주지 않는다.
nonisolated struct UnavailableDayParser: DayParser {
    @concurrent func parse(prompt: String) async throws -> DayPatch {
        throw DayParserError.unavailable
    }
}
