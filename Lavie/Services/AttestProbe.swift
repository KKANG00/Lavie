//
//  AttestProbe.swift
//  Lavie
//
//  App Attest를 Apple 단계와 Claude 단계로 나눠 시험한다.
//  정리가 attestationFailed로 실패할 때 어느 쪽이 거절하는지 보려고 둔다.
//  - 설정 › 버전 길게 누르기 › "기기 인증 점검" (TestFlight 기기 확인용)
//  - DEBUG: -LVAttestProbe YES → 실행 때 콘솔에
//

import ClaudeForFoundationModels
import CryptoKit
import DeviceCheck
import Foundation

nonisolated enum AttestProbe {
    #if DEBUG
    static func runIfRequested() {
        guard UserDefaults.standard.bool(forKey: "LVAttestProbe") else { return }
        Task.detached { print("[AttestProbe]\n" + (await run())) }
    }
    #endif

    /// 단계별 결과를 줄마다 돌려준다. Apple 단계는 등록하지 않는 새 키로만 시험한다
    static func run() async -> String {
        var lines: [String] = []
        let service = DCAppAttestService.shared
        lines.append("Apple isSupported=\(service.isSupported)")
        do {
            let keyID = try await service.generateKey()
            let hash = Data(SHA256.hash(data: Data(UUID().uuidString.utf8)))
            let attestation = try await service.attestKey(keyID, clientDataHash: hash)
            lines.append("Apple attestKey ok (\(attestation.count) bytes)")
        } catch let error as DCError {
            lines.append("Apple DCError code=\(error.code.rawValue) \(error.localizedDescription)")
        } catch {
            lines.append("Apple error \(String(reflecting: error))")
        }
        guard let clientID = Secrets.anthropicClientID else {
            lines.append("clientID 없음")
            return lines.joined(separator: "\n")
        }
        let model = ClaudeLanguageModel(name: ClaudeDayParser.haiku, auth: .appAttest(clientID: clientID))
        do {
            try await model.authenticateIfNeeded()
            lines.append("Claude authenticate ok")
        } catch {
            lines.append("Claude authenticate failed: \(String(reflecting: error))")
        }
        return lines.joined(separator: "\n")
    }
}
