//
//  CompactFormat.swift
//  LavieTests
//
//  속도 실험: 블록을 JSON 객체 대신 "한 줄 문자열"로 받아 앱에서 쪼갠다(출력 토큰 절감).
//  결과가 좋으면 앱으로 옮긴다.
//

import ClaudeForFoundationModels
import Foundation
import FoundationModels
@testable import Lavie

@Generable
nonisolated struct CompactDayPatch: Sendable {
    @Guide(description: "새 입력에서 블록으로 만들거나 고칠 일의 개수")
    var changeCount: Int = 0

    @Guide(description: "블록 변경 한 줄씩. 형식: action|target|slot|HH:mm|kind|text|food|place|사람1,사람2")
    var changes: [String] = []

    @Guide(description: "하루 전체를 한 문장(60자 이내)으로 요약")
    var summary: String

    @Guide(description: "하루 기분 얼굴 이모지 하나. 바뀌지 않으면 빈 문자열")
    var mood: String = ""

    @Guide(description: "노래 제목|가수. 없으면 빈 문자열")
    var song: String = ""

    var weather: PatchWeather = .none

    @Guide(description: "특별한 날이면 종류|제목, 아니면 빈 문자열. 종류: concert exhibition sports anniversary first other")
    var special: String = ""
}

enum CompactFormat {
    static let instructions = DayContext.instructions + """

    [출력 형식] changes는 블록 하나당 한 줄 문자열:
    action|target|slot|HH:mm|kind|text|food|place|사람1,사람2
    - action: add update remove / target: update · remove일 때 기존 id, add면 빈칸
    - slot: morning lunch afternoon dinner night / kind: activity meal
    - 모르는 칸은 비운다(구분자 |는 그대로 둔다). 음식 여러 개는 쉼표.
    예) add||lunch|12:30|meal|김밥천국에서 라볶이|라볶이|회사 근처 김밥천국|
    예) update|b1|dinner||meal||||민지,준호
    song은 "제목|가수", special은 "종류|제목".
    """

    /// 한 줄 → BlockChange (칸이 모자라면 nil)
    static func change(from line: String) -> BlockChange? {
        let f = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard f.count >= 6 else { return nil }
        func at(_ i: Int) -> String { i < f.count ? f[i] : "" }
        let action: PatchAction
        switch at(0) {
        case "add": action = .add
        case "update": action = .update
        case "remove": action = .remove
        default: return nil
        }
        let slot: PatchSlot = switch at(2) {
        case "morning": .morning
        case "lunch": .lunch
        case "dinner": .dinner
        case "night": .night
        default: .afternoon
        }
        let people = at(8).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return BlockChange(
            action: action, target: at(1), slot: slot, time: at(3),
            kind: at(4) == "meal" ? .meal : .activity,
            text: at(5), food: at(6), place: at(7), people: people
        )
    }

    static func patch(from compact: CompactDayPatch) -> DayPatch {
        let song = compact.song.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let special = compact.special.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        let kind: PatchSpecial = switch special.first ?? "" {
        case "concert": .concert
        case "exhibition": .exhibition
        case "sports": .sports
        case "anniversary": .anniversary
        case "first": .first
        case "other": .other
        default: .none
        }
        return DayPatch(
            summary: compact.summary,
            changeCount: compact.changeCount,
            changes: compact.changes.compactMap(change(from:)),
            mood: compact.mood,
            songTitle: song.first ?? "",
            songArtist: song.count > 1 ? song[1] : "",
            special: kind,
            specialTitle: special.count > 1 ? special[1] : "",
            weather: compact.weather
        )
    }
}

/// 짧은 형식으로 받는 비교용 파서 (재시도 · 빈 응답 처리는 앱 파서와 같게)
nonisolated struct CompactClaudeParser: DayParser {
    let auth: AuthMode
    var effort: ClaudeModel.Effort?
    var onRawResponse: (@Sendable (String) -> Void)?
    var onUsage: (@Sendable (String) -> Void)?

    @concurrent func parse(prompt: String) async throws -> DayPatch {
        var lastError: Error = DayParserError.emptyResult
        for _ in 0..<ClaudeDayParser.maxAttempts {
            do {
                return try await withTimeout(ClaudeDayParser.timeout) { try await parseOnce(prompt) }
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    @concurrent private func parseOnce(_ prompt: String) async throws -> DayPatch {
        let model = ClaudeLanguageModel(name: ClaudeDayParser.sonnet, auth: auth, fixedEffort: effort)
        let session = LanguageModelSession(model: model, instructions: CompactFormat.instructions)
        let response = try await session.respond(
            to: prompt, generating: CompactDayPatch.self,
            options: GenerationOptions(maximumResponseTokens: 3_000)
        )
        onRawResponse?(response.rawContent.jsonString)
        onUsage?(String(describing: session.usage))
        let patch = CompactFormat.patch(from: response.content)
        if patch.isBlank || patch.changes.count * 2 < patch.changeCount { throw DayParserError.incomplete }
        return patch
    }
}

/// 온디바이스 모델(SystemLanguageModel)로 짧은 형식을 받는 비교용 파서
nonisolated struct AppleCompactParser: DayParser {
    @concurrent func parse(prompt: String) async throws -> DayPatch {
        try await withTimeout(.seconds(60)) {
            let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: CompactFormat.instructions)
            let response = try await session.respond(to: prompt, generating: CompactDayPatch.self)
            return CompactFormat.patch(from: response.content)
        }
    }
}
