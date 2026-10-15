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

    /// 개발용 Claude API 키. 비어 있으면 nil → 가짜 파서를 쓴다.
    static var anthropicAPIKey: String? {
        guard let key = values["ANTHROPIC_API_KEY"] as? String, !key.isEmpty else { return nil }
        return key
    }
}
