//
//  Secrets.swift
//  Lavie
//
//  Lavie/Config/Secrets.plist(git 제외)에서 비밀 값을 읽는다.
//  예시 파일: Config/Secrets.example.plist
//

import Foundation

enum Secrets {
    private static let values: [String: Any] = {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return [:] }
        return dict
    }()

    /// 개발용 Claude API 키. 출시 빌드에는 Secrets.plist가 빠진다(EXCLUDED_SOURCE_FILE_NAMES).
    /// 비어 있으면 nil → App Attest 또는 가짜 파서를 쓴다.
    static var anthropicAPIKey: String? {
        guard let key = values["ANTHROPIC_API_KEY"] as? String, !key.isEmpty else { return nil }
        return key
    }

    /// Anthropic 콘솔(App integrations)에 팀 ID · 번들 ID를 등록하면 받는 App Attest 클라이언트 ID.
    /// 공개 값이라 앱에 넣어도 된다.
    /// 2026-10-22 등록: 팀 QN943833XG · 번들 com.kkang.lavie.app (콘솔 통합 이름 "Lavie")
    static let anthropicClientID: String? = "clid_01X2J42yxiFk77oCp84RsyWS"
}
