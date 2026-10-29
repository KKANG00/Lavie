//
//  OrganizeLog.swift
//  Lavie
//
//  정리 실패를 남긴다: 시스템 로그(콘솔 앱에서 "organize"로 검색)와 마지막 실패 한 건(설정 › 버전 10번 탭).
//  TestFlight 기기에서 원인(App Attest · 시간 초과 · 서버 거절 등)을 보려고 둔다. 쓴 글 내용은 남기지 않는다.
//

import Foundation
import os

nonisolated enum OrganizeLog {
    static let logger = Logger(subsystem: "com.kkang.lavie.app", category: "organize")
    static let lastFailureKey = "lastOrganizeFailure"

    /// 한 번의 시도가 실패함 (parse가 한 번 더 시도할 수 있다)
    static func attemptFailed(_ attempt: Int, _ error: Error) {
        logger.error("attempt \(attempt, privacy: .public) failed: \(String(reflecting: error), privacy: .public)")
    }

    /// 정리가 최종 실패함
    static func failed(cause: String, _ error: Error) {
        let detail = String(reflecting: error)
        logger.error("organize failed [\(cause, privacy: .public)]: \(detail, privacy: .public)")
        let stamp = Date.now.formatted(date: .numeric, time: .standard)
        UserDefaults.standard.set("\(stamp) [\(cause)] \(detail)", forKey: lastFailureKey)
    }

    static var lastFailure: String? {
        UserDefaults.standard.string(forKey: lastFailureKey)
    }
}
