//
//  AttestProbe.swift
//  Lavie
//
//  기기 확인용 (DEBUG): -LVAttestProbe YES → App Attest를 Apple 단계와 Claude 단계로 나눠 시험하고 콘솔에 남긴다.
//  정리가 "App attestation failed"로 실패할 때 어느 쪽이 거절하는지 보려고 둔다.
//

#if DEBUG
import ClaudeForFoundationModels
import CryptoKit
import DeviceCheck
import Foundation

enum AttestProbe {
    static func runIfRequested() {
        guard UserDefaults.standard.bool(forKey: "LVAttestProbe") else { return }
        Task.detached { await run() }
    }

    private static func run() async {
        let service = DCAppAttestService.shared
        print("[AttestProbe] isSupported=\(service.isSupported)")
        do {
            let keyID = try await service.generateKey()
            print("[AttestProbe] generateKey ok")
            let hash = Data(SHA256.hash(data: Data(UUID().uuidString.utf8)))
            let attestation = try await service.attestKey(keyID, clientDataHash: hash)
            print("[AttestProbe] Apple attestKey ok (\(attestation.count) bytes)")
        } catch let error as DCError {
            print("[AttestProbe] Apple DCError code=\(error.code.rawValue) \(error.localizedDescription)")
        } catch {
            print("[AttestProbe] Apple error \(error)")
        }
        guard let clientID = Secrets.anthropicClientID else { return }
        let model = ClaudeLanguageModel(name: ClaudeDayParser.haiku, auth: .appAttest(clientID: clientID))
        do {
            try await model.authenticateIfNeeded()
            print("[AttestProbe] Claude authenticate ok")
        } catch {
            print("[AttestProbe] Claude authenticate failed: \(error)")
        }
    }
}
#endif
