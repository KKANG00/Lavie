//
//  AttestTrace.swift
//  Lavie
//
//  App Attest 인증 요청(/v1/oauth/…)의 응답 코드만 최근 몇 건 남긴다.
//  라이브러리가 실패를 attestationFailed 하나로 묶어서, 서버가 401 · 429 중 무엇으로 거절했는지 보려고 둔다.
//  주소 경로 · 상태 코드 · Retry-After만 남기고 요청 · 응답 내용은 남기지 않는다.
//

import Foundation

nonisolated final class AttestTrace: URLProtocol, @unchecked Sendable {
    static let key = "attestTrace"
    private static let handledKey = "AttestTrace.handled"
    private static let lock = NSLock()
    private static let forwarder = URLSession(configuration: .default)
    private var forwardTask: URLSessionDataTask?

    /// 앱 시작 때 한 번. 라이브러리의 인증 요청은 URLSession.shared로 나간다
    static func install() {
        URLProtocol.registerClass(AttestTrace.self)
    }

    static var entries: [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    private static func record(_ line: String) {
        lock.withLock {
            let stamp = Date.now.formatted(date: .omitted, time: .standard)
            let list = (entries + ["\(stamp) \(line)"]).suffix(12)
            UserDefaults.standard.set(Array(list), forKey: key)
        }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        guard let path = request.url?.path, path.contains("/v1/oauth/") else { return false }
        return property(forKey: handledKey, in: request) == nil
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let mutable = (request as NSURLRequest).mutableCopy() as! NSMutableURLRequest
        URLProtocol.setProperty(true, forKey: Self.handledKey, in: mutable)
        let path = request.url?.path ?? "?"
        forwardTask = Self.forwarder.dataTask(with: mutable as URLRequest) { [weak self] data, response, error in
            guard let self else { return }
            if let error {
                Self.record("\(path) error \((error as NSError).code)")
                self.client?.urlProtocol(self, didFailWithError: error)
                return
            }
            if let http = response as? HTTPURLResponse {
                let retry = http.value(forHTTPHeaderField: "Retry-After").map { " retry-after=\($0)" } ?? ""
                Self.record("\(path) \(http.statusCode)\(retry)")
            }
            if let response { self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed) }
            if let data { self.client?.urlProtocol(self, didLoad: data) }
            self.client?.urlProtocolDidFinishLoading(self)
        }
        forwardTask?.resume()
    }

    override func stopLoading() {
        forwardTask?.cancel()
    }
}
