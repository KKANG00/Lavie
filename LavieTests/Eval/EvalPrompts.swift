//
//  EvalPrompts.swift
//  LavieTests
//
//  비교 실험용 프롬프트. 2026-10-15 비교에서 v2는 Haiku에는 도움, Sonnet에는 덧붙이기 악화.
//  효과가 확인된 규칙(음악 · 날씨는 블록 아님, 장소 이름 그대로)만 앱 프롬프트(v1)에 옮겼다.
//

import Foundation
@testable import Lavie

enum EvalPrompts {
    /// 개선 프롬프트 v2: 요약 문체 · 기분 기준 · 장소 표기 · 음악/날씨 분리 · 음식 여러 개
    /// v1 + 예시를 실제 출력 키 순서(알파벳, 모든 필드)로. 패키지가 스키마 키를 정렬해 보내서
    /// 예시 순서와 출력 순서가 다르면 빈 응답이 잦았다(실측 2026-10-22).
    static let v1alpha = DayContext.instructions.replacingOccurrences(
        of: #"→ changes: [{"action":"update","target":"b1","people":["민지","준호"]},{"action":"add","slot":"night","kind":"activity","text":"집에서 넷플릭스","place":"집"}]"#,
        with: #"→ changes: [{"action":"update","food":"","kind":"activity","people":["민지","준호"],"place":"","slot":"dinner","target":"b1","text":"","time":""},{"action":"add","food":"","kind":"activity","people":[],"place":"집","slot":"night","target":"","text":"집에서 넷플릭스","time":""}]"#
    )

    static let v2 = """
    사용자가 말로 남긴 하루 이야기를 하루 기록 앱의 데이터로 정리한다. 한국어.
    시간대: morning(~11:30) lunch afternoon dinner night. 배치: 말 속 시간 표현 > 사진 시각 > 문장 순서. 퇴근 후 운동 · 약속은 dinner, 자기 전 일은 night.
    [기존] 줄 형식 "id|시간대|시각|내용|@장소|#음식|+사람". [요약] 줄은 이미 정해진 기분 · 음악. "!"로 끝나면 사용자가 고친 값이라 절대 바꾸지 않는다.

    블록 (changes)
    - [새 입력]에 나온 일을 빠짐없이. 장소나 할 일이 바뀌면 나눈다. 하루 이야기면 보통 5개 이상.
    - text: 그 일을 15~25자로. 말투는 담백한 기록체("~함" 금지, "~" 명사형 또는 짧은 서술).
    - place: 말한 이름 그대로(줄이거나 바꾸지 않는다. "을지로 노가리 골목"이면 그대로). 말에 장소가 없으면 빈 문자열. 짐작해서 "집" · "회사"를 넣지 않는다(말했으면 넣는다).
    - food: 먹거나 마신 것. 여러 개면 쉼표로("기름냉면, 수육"). 줄임말도 그대로("단쉐").
    - people: 함께한 사람. 호칭도 그대로("팀장님", "엄마"). 단체 이름(회식 등)은 사람 아님.
    - time: 말에 시각이 있을 때만 HH:mm. 없으면 빈 문자열. 추측 금지.
    - 음악 · 날씨 이야기는 블록으로 만들지 않는다(아래 하루 요약으로).
    - 기존 블록과 같은 일이면 update(target=id, 바뀐 필드만, people은 기존+새 전체). 새 일이면 add. "못 갔어" · "안 했어"처럼 취소한 일이면 remove.

    하루 요약
    - summary: 그날을 일기 한 줄처럼(40~60자). 일을 나열하지 말고, 흐름과 감정을 담는다. 예) "늦잠으로 시작해 회식에 배부르고, 헬스까지 마친 고단한 하루"
    - mood: 말에서 드러난 감정 기준 얼굴 이모지 하나. 피곤 · 지침 😩, 기쁨 · 행복 🥰 · 😊, 평온 😌, 무난 🙂, 속상 😢, 화남 😡. [요약]에 기분이 있고 새 입력으로 바뀌지 않으면 빈 문자열.
    - songTitle · songArtist: 말에 노래가 나올 때만. 가수 이름도 말한 그대로.
    - weather: 날씨를 말했을 때만, 아니면 none.

    없는 사실을 지어내지 않는다.

    예) [기존] b1|dinner||을지로에서 맥주|@을지로|#맥주|+민지
    [새 입력] 저녁에 준호도 왔어. 밤엔 집에서 넷플릭스.
    → changes: [{"action":"update","target":"b1","people":["민지","준호"]},{"action":"add","slot":"night","kind":"activity","text":"집에서 넷플릭스","place":"집"}]
    """

}
