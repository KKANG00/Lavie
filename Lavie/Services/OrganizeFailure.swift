//
//  OrganizeFailure.swift
//  Lavie
//
//  정리 실패 분류. 화면에는 두 갈래만 보인다 (디자인 FailA):
//  - 우리 쪽 문제: 다시 시도 · 다시 작성하기(원문으로 채움)
//  - 입력 문제: 정리할 내용이 없는 글 → 다시 작성하기(빈 화면)만
//  연결이 끊겨 실패한 건 실패가 아니라 "연결되면 정리할게요"로 돌린다 (디자인 OfflineA).
//  세부 원인 코드는 디버깅용으로 DayEntry.organizeFailure에만 남기고 화면에는 쓰지 않는다.
//

import ClaudeForFoundationModels
import Foundation
import FoundationModels

/// DayEntry.organizeFailure에 rawValue로 저장한다. 모르는 값(예전 기록 포함)은 unknown → 우리 쪽 문제
nonisolated enum OrganizeFailure: String, CaseIterable, Sendable {
    /// 오래 걸림
    case slow
    /// 결과가 비었거나 덜 옴 (다시 해도 계속)
    case incomplete
    /// 잠시 쓸 수 없음 · 요청이 많음
    case unavailable
    /// 앱 확인(기기 인증 · 키) 문제
    case verification
    /// 원인 모름
    case unknown
    /// 보내기 전 검사에서 걸림 (InputCheck)
    case unreadable
    /// 모델이 하루 이야기가 아니라고 함 (DayPatch.notADay)
    case notADay

    /// 화면에 보이는 갈래
    enum Group: Equatable, Sendable {
        /// 우리 쪽 문제: 다시 시도할 수 있다
        case ourSide
        /// 입력 문제: 다시 써야 한다
        case badInput
    }

    var group: Group {
        switch self {
        case .unreadable, .notADay: .badInput
        default: .ourSide
        }
    }

    /// 저장된 코드 → 원인. 모르는 값은 unknown
    init(code: String) {
        self = OrganizeFailure(rawValue: code) ?? .unknown
    }

    /// 정리 실패를 어떻게 다룰지
    enum Outcome: Equatable, Sendable {
        /// 연결이 없어서 못 함 → 연결되면 알아서 다시
        case offline
        /// 진짜 실패 → 갈래에 따라 다시 시도 · 다시 작성하기
        case failed(OrganizeFailure)
    }

    static func classify(_ error: Error, isOnline: Bool) -> Outcome {
        // 하루 이야기가 아니라는 답은 연결과 상관없다
        if case DayParserError.notADay = error { return .failed(.notADay) }
        if !isOnline || isConnectionLoss(error) { return .offline }
        return .failed(cause(of: error))
    }

    static func cause(of error: Error) -> OrganizeFailure {
        switch error {
        case let error as DayParserError:
            switch error {
            case .timedOut: return .slow
            case .emptyResult, .incomplete: return .incomplete
            case .unavailable: return .unavailable
            case .notADay: return .notADay
            }
        case is ClaudeError:
            return .verification
        case let error as URLError where error.code == .timedOut:
            return .slow
        case let error as LanguageModelError:
            switch error {
            case .timeout: return .slow
            case .rateLimited: return .unavailable
            default: return .unknown
            }
        case let error as LanguageModelSession.GenerationError:
            switch error {
            case .decodingFailure: return .incomplete
            case .rateLimited, .concurrentRequests, .assetsUnavailable: return .unavailable
            default: return .unknown
            }
        case is DecodingError:
            return .incomplete
        default:
            return .unknown
        }
    }

    /// 요청 중에 연결이 끊겼거나 처음부터 없었는지
    static func isConnectionLoss(_ error: Error) -> Bool {
        let codes: Set<URLError.Code> = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff]
        if let error = error as? URLError { return codes.contains(error.code) }
        let ns = error as NSError
        return ns.domain == NSURLErrorDomain && codes.contains(URLError.Code(rawValue: ns.code))
    }
}

extension OrganizeFailure.Group {
    var title: String {
        switch self {
        case .ourSide: "이번엔 정리를 못 했어요"
        case .badInput: "정리할 내용을 찾지 못했어요"
        }
    }

    var message: String {
        switch self {
        case .ourSide: "쓴 글은 그대로 있어요. 조금 뒤 다시 시도해 주세요."
        case .badInput: "있었던 일을 조금 더 들려주세요."
        }
    }
}

#if DEBUG
extension OrganizeFailure {
    /// 시뮬레이터 확인용: -LVForceFailure ourSide|badInput|offline
    /// 정리를 보내지 않고 이 갈래의 오류를 낸다
    static var forcedError: Error? {
        switch UserDefaults.standard.string(forKey: "LVForceFailure") {
        case "ourSide": DayParserError.timedOut
        case "badInput": DayParserError.notADay
        case "offline": URLError(.notConnectedToInternet)
        default: nil
        }
    }
}
#endif
