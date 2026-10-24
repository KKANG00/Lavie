//
//  InputCheck.swift
//  Lavie
//
//  보내기 전 검사: 정리할 내용이 없는 글("ㅁㄴㅇ" · "~!@" · "ㅋㅋㅋㅋ")은 보내지 않는다 (비용 · 하루 한도 절약).
//  뜻 있는 글자 = 완성형 한글(가~힣) + 라틴 문자. 자모 · 이모지 · 기호 · 숫자는 세지 않는다.
//  한 번에 정리할 글 길이도 여기서 정한다 (길면 정리가 시도당 시간 제한에 걸린다). 자르지 않고 막기만 한다.
//

import Foundation

nonisolated enum InputCheck {
    /// 뜻 있는 글자가 이보다 적으면 정리할 게 없다고 본다
    static let minMeaningful = 2
    /// 공백 뺀 글자 중 뜻 있는 글자 비율이 이보다 낮으면 (ㅋㅋ · 이모지 · 기호뿐) 정리할 게 없다고 본다
    static let minRatio = 0.2

    /// 한 번 기록에 정리할 수 있는 글자 수. 바꾸려면 여기만
    static let maxLength = 1_000
    /// 이 글자 수부터 남은 길이를 보여 준다 (상한의 80%)
    static var counterFrom: Int { maxLength * 4 / 5 }

    /// 기록 길이 (앞뒤 공백 빼고, 보이는 글자 단위)
    static func length(_ text: String) -> Int {
        text.trimmingCharacters(in: .whitespacesAndNewlines).count
    }

    static func isTooLong(_ text: String) -> Bool { length(text) > maxLength }
    static func showsCounter(_ text: String) -> Bool { length(text) >= counterFrom }

    /// "850 / 1,000"
    static func counterText(_ text: String) -> String {
        "\(grouped(length(text))) / \(grouped(maxLength))"
    }

    private static func grouped(_ n: Int) -> String {
        n.formatted(.number.locale(Locale(identifier: "ko_KR")))
    }

    static var tooLongMessage: String {
        "한 번에 \(grouped(maxLength))자까지 정리할 수 있어요. 나눠서 기록해 주세요."
    }

    /// 정리를 보내 볼 만한 글인지
    static func hasContent(_ text: String) -> Bool {
        let (meaningful, nonSpace) = counts(text)
        guard meaningful >= minMeaningful else { return false }
        return Double(meaningful) >= Double(nonSpace) * minRatio
    }

    /// (뜻 있는 글자 수, 공백 뺀 글자 수)
    static func counts(_ text: String) -> (meaningful: Int, nonSpace: Int) {
        var meaningful = 0, nonSpace = 0
        // 받아쓰기 등에서 풀어 쓴 한글(자모 조합)도 완성형으로 센다
        for character in text.precomposedStringWithCanonicalMapping {
            if character.isWhitespace { continue }
            nonSpace += 1
            if character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first, isMeaningful(scalar) {
                meaningful += 1
            }
        }
        return (meaningful, nonSpace)
    }

    private static func isMeaningful(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0xAC00...0xD7A3: true // 한글 음절
        case 0x41...0x5A, 0x61...0x7A: true // A-Z a-z
        case 0xC0...0x24F: scalar.properties.isAlphabetic // 악센트 붙은 라틴 문자 (×÷ 제외)
        default: false
        }
    }
}
