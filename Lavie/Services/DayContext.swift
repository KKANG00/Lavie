//
//  DayContext.swift
//  Lavie
//
//  AI에 보내는 입력을 짧은 텍스트로 만든다(토큰 절약).
//  - 기존 블록: UUID · JSON 대신 한 줄 요약 + 짧은 id(b1…)
//  - 이전 원문은 보내지 않는다. 기존 블록이 이미 그 내용을 담고 있다.
//  - 사진: 30분 · 소수 둘째 자리 좌표로 묶어서 개수만 (최대 maxPhotoLines줄)
//  - 요약 말투: 여기(매 호출 프롬프트)에 한 줄. instructions는 캐시되니 건드리지 않는다
//

import Foundation

struct DayContext {
    /// 모델에 보내는 사용자 프롬프트
    let prompt: String
    /// 짧은 id → 블록
    let blocksByID: [String: Block]

    static let maxPhotoLines = 12

    /// 시스템 지시문. 매 호출 같으므로 프롬프트 캐시 대상.
    /// 예시의 키는 알파벳 순서 · 모든 필드로 쓴다: 패키지(0.2.3)가 스키마 키를 알파벳순으로 보내서
    /// 출력 순서가 그렇게 강제되고, 예시 순서가 다르면 빈 응답이 잦다(실측 2026-10-22, 첫 기록 약 30% → 0%).
    /// DayPatch · BlockChange 필드를 바꾸면 예시도 같이 맞춘다.
    nonisolated static let instructions = """
    하루 기록을 시간대 블록으로 정리한다. 한국어.
    시간대: morning(~11:30) lunch afternoon dinner night. 배치: 말 속 시간 표현 > 사진 시각 > 문장 순서.
    [기존] 줄 형식 "id|시간대|시각|내용|@장소|#음식|+사람". "!"로 끝나면 사용자가 고친 블록이라 건드리지 않는다.

    규칙
    - [새 입력]의 일을 빠짐없이 블록으로. 장소나 할 일이 바뀌면 블록을 나눈다(하루 이야기면 보통 5개 이상).
    - 장소 · 음식 · 사람이 말에 나오면 place · food · people을 반드시 채운다. 점심 · 저녁 식사는 kind=meal.
    - place는 말한 이름 그대로 쓴다(줄이거나 바꾸지 않는다).
    - 음악 · 날씨 이야기는 블록으로 만들지 않는다(songTitle · weather로).
    - 시각은 말에 시각 표현이 있을 때만 채운다. 추측하지 않는다.
    - 기존 블록과 같은 일이면 update(target=id, 바뀐 필드만. people은 기존+새 전체). 새 일이면 add. 취소한 일이면 remove.
    - 감상 · 느낌은 지우지 않는다. 그 일의 블록 text 끝에 짧게 남긴다(예: 등산, 힘들었지만 뿌듯했음). 기존 일에 감상만 덧붙이면 그 블록을 update.
    - mood: 하루 전체 기분 얼굴 이모지 하나. [요약]에 기분이 있고 새 입력으로 바뀌지 않으면 빈 문자열.
    - songTitle · songArtist: 말에 노래 · 음악이 나올 때만.
    - special · specialTitle: 공연 · 전시 · 경기 · 생일/기념일 · 처음 해본 일처럼 특별한 날일 때만. 평범한 날은 none.
    - weather: 날씨 언급이 있을 때만.
    - notADay: [새 입력]이 의미 없는 글자이거나 있었던 일 이야기가 아닐 때만 true, changes는 빈 배열. 짧은 감상 · 한 가지 일도 하루 이야기다.

    예) [기존] b1|dinner||을지로에서 맥주|@을지로|#맥주|+민지
    [새 입력] 저녁에 준호도 왔어. 밤엔 집에서 넷플릭스.
    → changes: [{"action":"update","food":"","kind":"activity","people":["민지","준호"],"place":"","slot":"dinner","target":"b1","text":"","time":""},{"action":"add","food":"","kind":"activity","people":[],"place":"집","slot":"night","target":"","text":"집에서 넷플릭스","time":""}]
    """

    static func make(date: Date, entry: DayEntry?, newInput: String, photos: [PhotoRef], tone: SummaryTone = .default) -> DayContext {
        var lines = ["날짜 \(date.koString("yyyy-MM-dd EEE"))", tone.promptLine]
        var map: [String: Block] = [:]

        // 하루 요약: 기분 · 음악이 이미 있으면 한 줄로 알려준다
        var summaryParts: [String] = []
        if let mood = entry?.mood { summaryParts.append("기분 \(mood.emoji)" + (mood.source == .user ? "!" : "")) }
        if let song = entry?.song { summaryParts.append("음악 \(song.displayText)" + (song.source == .user ? "!" : "")) }
        if !summaryParts.isEmpty {
            lines.append("[요약] " + summaryParts.joined(separator: " | "))
        }

        let blocks = entry?.orderedBlocks ?? []
        if !blocks.isEmpty {
            lines.append("[기존]")
            for (index, block) in blocks.enumerated() {
                let id = "b\(index + 1)"
                map[id] = block
                lines.append(line(id: id, block: block))
            }
        }

        let photoLines = summarize(photos)
        if !photoLines.isEmpty {
            lines.append("[사진]")
            lines.append(contentsOf: photoLines)
        }

        lines.append("[새 입력]")
        lines.append(newInput.trimmingCharacters(in: .whitespacesAndNewlines))
        return DayContext(prompt: lines.joined(separator: "\n"), blocksByID: map)
    }

    static func line(id: String, block: Block) -> String {
        var fields = [id, block.slot.rawValue, block.timeText ?? "", block.text]
        if let place = block.place?.name { fields.append("@\(place)") }
        if let food = block.foodName { fields.append("#\(food)") }
        if !block.people.isEmpty { fields.append("+" + block.people.map(\.name).joined(separator: ",")) }
        return fields.joined(separator: "|") + (block.source == .user ? "!" : "")
    }

    /// "10:30 37.54,127.06 ×2" — 30분 · 약 1km 단위로 묶는다
    static func summarize(_ photos: [PhotoRef]) -> [String] {
        struct Key: Hashable { let halfHour: Int; let lat: Int?; let lon: Int? }
        var counts: [Key: Int] = [:]
        for photo in photos {
            let key = Key(
                halfHour: photo.takenAt.minutesOfDay / 30,
                lat: photo.latitude.map { Int(($0 * 100).rounded()) },
                lon: photo.longitude.map { Int(($0 * 100).rounded()) }
            )
            counts[key, default: 0] += 1
        }
        return counts.keys
            .sorted { $0.halfHour < $1.halfHour }
            .prefix(maxPhotoLines)
            .map { key in
                var text = Block.format(minutes: key.halfHour * 30)
                if let lat = key.lat, let lon = key.lon {
                    text += String(format: " %.2f,%.2f", Double(lat) / 100, Double(lon) / 100)
                }
                let count = counts[key]!
                return count > 1 ? "\(text) ×\(count)" : text
            }
    }
}
