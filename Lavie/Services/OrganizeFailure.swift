//
//  OrganizeFailure.swift
//  Lavie
//
//  정리 실패 원인 (디자인 FailA "원인별"). 원인마다 카드의 제목 · 설명 두 줄만 바뀐다.
//  연결이 끊겨 실패한 건 실패가 아니라 "연결되면 정리할게요"로 돌린다 (디자인 OfflineA).
//

import ClaudeForFoundationModels
import Foundation
import FoundationModels

/// DayEntry.organizeFailure에 rawValue로 저장한다. nil이면 원인을 모르는 실패(예전 기록 포함)
nonisolated enum OrganizeFailure: String, CaseIterable, Sendable {
    /// 오래 걸림
    case slow
    /// 결과가 비었거나 덜 옴
    case incomplete
    /// 잠시 쓸 수 없음
    case unavailable
    /// 앱 확인(기기 인증 · 키) 문제
    case verification

    /// 정리 실패를 어떻게 다룰지
    enum Outcome: Equatable, Sendable {
        /// 연결이 없어서 못 함 → 연결되면 알아서 다시
        case offline
        /// 진짜 실패 → 사용자가 "다시 시도". nil이면 원인 모름
        case failed(OrganizeFailure?)
    }

    static func classify(_ error: Error, isOnline: Bool) -> Outcome {
        if !isOnline || isConnectionLoss(error) { return .offline }
        return .failed(cause(of: error))
    }

    static func cause(of error: Error) -> OrganizeFailure? {
        switch error {
        case let error as DayParserError:
            switch error {
            case .timedOut: return .slow
            case .emptyResult, .incomplete: return .incomplete
            case .unavailable: return .unavailable
            }
        case is ClaudeError:
            return .verification
        case let error as URLError where error.code == .timedOut:
            return .slow
        case let error as LanguageModelError:
            switch error {
            case .timeout: return .slow
            case .rateLimited: return .unavailable
            default: return nil
            }
        case let error as LanguageModelSession.GenerationError:
            switch error {
            case .decodingFailure: return .incomplete
            case .rateLimited, .concurrentRequests, .assetsUnavailable: return .unavailable
            default: return nil
            }
        case is DecodingError:
            return .incomplete
        default:
            return nil
        }
    }

    /// 요청 중에 연결이 끊겼거나 처음부터 없었는지
    static func isConnectionLoss(_ error: Error) -> Bool {
        let codes: Set<URLError.Code> = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff]
        if let error = error as? URLError { return codes.contains(error.code) }
        let ns = error as NSError
        return ns.domain == NSURLErrorDomain && codes.contains(URLError.Code(rawValue: ns.code))
    }

    // MARK: - 문구 (원인별로 두 줄만 바뀐다)

    var title: String {
        switch self {
        case .slow: "정리가 오래 걸려서 멈췄어요"
        case .incomplete: "정리가 끝까지 되지 않았어요"
        case .unavailable: "지금은 정리를 할 수 없어요"
        case .verification: "이 iPhone에서 정리를 시작하지 못했어요"
        }
    }

    var message: String {
        switch self {
        case .slow: "연결이 느렸던 것 같아요. 쓴 글은 그대로 있어요."
        // 디자인은 "저절로 다시 해 볼게요"였지만, 진짜 실패는 비용 때문에 자동으로 다시 하지 않는다
        case .unavailable: "잠시 뒤에 다시 해 주세요. 쓴 글은 그대로 있어요."
        case .incomplete: "가끔 이럴 때가 있어요. 다시 하면 대부분 잘 돼요."
        case .verification: "앱을 최신 버전으로 바꾸면 대부분 해결돼요. 쓴 글은 그대로 있어요."
        }
    }

    /// 글을 고쳐도 소용없는 원인 (고치기 대신 직접 넣기를 권한다)
    var editingHelps: Bool { self != .verification }
}

#if DEBUG
extension OrganizeFailure {
    /// 시뮬레이터 확인용: -LVForceFailure slow|incomplete|unavailable|verification|generic|offline
    /// 정리를 보내지 않고 이 원인의 오류를 낸다
    static var forcedError: Error? {
        switch UserDefaults.standard.string(forKey: "LVForceFailure") {
        case "slow": DayParserError.timedOut
        case "incomplete": DayParserError.incomplete
        case "unavailable": DayParserError.unavailable
        case "verification": ClaudeError.attestationFailed
        case "generic": CocoaError(.featureUnsupported)
        case "offline": URLError(.notConnectedToInternet)
        default: nil
        }
    }
}
#endif
