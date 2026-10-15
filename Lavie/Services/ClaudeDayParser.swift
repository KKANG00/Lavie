//
//  ClaudeDayParser.swift
//  Lavie
//
//  Claude for Foundation Models로 DayPatch를 받는다.
//  개발 중에는 API 키(Lavie/Config/Secrets.plist), TestFlight 전에 App Attest로 바꾼다.
//

import ClaudeForFoundationModels
import Foundation
import FoundationModels

struct ClaudeDayParser: DayParser {
    /// Haiku 5.5에서 adaptive thinking을 끈 선언(실측: thinking 켜면 결과가 더 불안정).
    /// 정리 작업엔 추론이 필요 없고, 패키지(0.2.3)는 max_tokens 도달 시 잘린 JSON을 오류 없이 반환한다.
    static let model = ClaudeModel(
        id: ClaudeModel.haiku5_5.id,
        capabilities: .init(effortLevels: ClaudeModel.haiku5_5.capabilities.effortLevels, structuredOutput: true)
    )

    let apiKey: String
    /// 테스트 · 디버그용: 모델 원본 JSON
    var onRawResponse: ((String) -> Void)?
    /// 테스트 · 디버그용: 토큰 사용량
    var onUsage: ((String) -> Void)?

    /// 실측: 구조화 출력이 가끔 필수 필드를 빠뜨려 디코딩에 실패하고, 드물게 응답 없이 멈춘다.
    /// → 호출마다 자체 시간 제한을 두고, 실패하면 한 번 더 시도한다.
    static let maxAttempts = 2
    static let timeout: Duration = .seconds(30)

    func parse(_ context: DayContext) async throws -> DayPatch {
        var lastError: Error = DayParserError.emptyResult
        for _ in 0..<Self.maxAttempts {
            do {
                return try await withTimeout(Self.timeout) { try await parseOnce(context) }
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as ClaudeError where error.isCredentialProblem {
                throw error
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private func parseOnce(_ context: DayContext) async throws -> DayPatch {
        let model = ClaudeLanguageModel(name: Self.model, auth: .apiKey(apiKey))
        // 매 호출 새 세션: 이전 대화를 다시 보내지 않는다(토큰 절약)
        let session = LanguageModelSession(model: model, instructions: DayContext.instructions)
        let response = try await session.respond(
            to: context.prompt,
            generating: DayPatch.self,
            options: GenerationOptions(maximumResponseTokens: 3_000)
        )
        onRawResponse?(response.rawContent.jsonString)
        onUsage?(String(describing: session.usage))
        let patch = response.content
        // 잘린 응답 방어: 새 입력이 있는데 바뀐 게 하나도 없으면 실패로 본다
        if patch.changes.isEmpty && patch.mood.isEmpty && patch.songTitle.isEmpty && patch.weather == nil {
            throw DayParserError.emptyResult
        }
        // 스스로 센 개수보다 적게 내면 중간에 멈춘 것으로 본다
        if patch.changes.count < patch.changeCount {
            throw DayParserError.incomplete
        }
        return patch
    }
}

enum DayParserError: LocalizedError {
    case emptyResult
    case incomplete
    case timedOut

    var errorDescription: String? {
        switch self {
        case .emptyResult, .incomplete: "정리 결과가 비어 있어요. 다시 시도해 주세요."
        case .timedOut: "응답이 너무 오래 걸려요. 네트워크를 확인하고 다시 시도해 주세요."
        }
    }
}

/// 작업과 타이머를 경쟁시켜 먼저 끝나는 쪽을 쓴다.
/// TaskGroup은 취소를 무시하고 멈춘 작업을 끝까지 기다리므로, 먼저 온 결과로 바로 돌아간다.
func withTimeout<T: Sendable>(_ limit: Duration, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
    let gate = ResumeOnce<T>()
    return try await withCheckedThrowingContinuation { continuation in
        gate.set(continuation)
        let work = Task {
            do { gate.resume(with: .success(try await operation())) } catch { gate.resume(with: .failure(error)) }
        }
        Task {
            try? await Task.sleep(for: limit)
            work.cancel()
            gate.resume(with: .failure(DayParserError.timedOut))
        }
    }
}

private final class ResumeOnce<T>: @unchecked Sendable {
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
    /// 키 문제는 재시도해도 소용없다
    var isCredentialProblem: Bool {
        if case .missingCredential = self { return true }
        return false
    }
}

enum DayParsers {
    /// 키가 있으면 Claude, 없으면 가짜 파서
    static func make() -> DayParser {
        if let key = Secrets.anthropicAPIKey {
            return ClaudeDayParser(apiKey: key)
        }
        return MockDayParser()
    }
}
