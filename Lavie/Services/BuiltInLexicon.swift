//
//  BuiltInLexicon.swift
//  Lavie
//
//  처음 쓰는 사람도 기록 화면 하이라이트를 보게 하는 기본 단어장 (기기 안에서만).
//  음식: 흔한 이름 목록 · 장소: 끝말(○○카페 · ○○역 · ○○공원…)과 흔한 장소 · 사람: 관계를 나타내는 말.
//  지난 기록 단어장(EntityLexicon)과 합쳐 쓴다. 한 번 정리되면 그 이름은 지난 기록 단어장에도 들어간다.
//  (Apple NaturalLanguage는 한국어 이름 찾기를 지원하지 않아 쓰지 않는다)
//

import Foundation

enum BuiltInLexicon {
    static let foods: [String] = [
        "김치찌개", "된장찌개", "순두부찌개", "부대찌개", "김치볶음밥", "볶음밥", "비빔밥", "제육볶음", "불고기", "갈비",
        "삼겹살", "닭갈비", "닭강정", "치킨", "족발", "보쌈", "떡볶이", "순대", "튀김", "김밥",
        "라면", "짜장면", "짬뽕", "탕수육", "냉면", "국수", "칼국수", "우동", "쌀국수", "파스타",
        "피자", "햄버거", "샌드위치", "샐러드", "스테이크", "초밥", "회", "돈가스", "카레", "덮밥",
        "국밥", "설렁탕", "삼계탕", "감자탕", "해장국", "순댓국", "곰탕", "만두", "전", "감자전",
        "파전", "떡", "빵", "소금빵", "베이글", "크루아상", "케이크", "쿠키", "마카롱", "아이스크림",
        "빙수", "도넛", "토스트", "와플", "커피", "아메리카노", "라떼", "카페라떼", "플랫화이트", "에스프레소",
        "녹차", "밀크티", "주스", "스무디", "맥주", "소주", "와인", "막걸리", "하이볼", "노가리",
        "닭가슴살", "요거트", "시리얼", "과일", "딸기", "사과", "바나나", "귤", "수박", "포도",
        "마라탕", "마라샹궈", "탕후루", "타코", "쌀밥", "죽", "오므라이스", "카레라이스", "주먹밥", "도시락",
    ]

    static let people: [String] = [
        "엄마", "아빠", "어머니", "아버지", "동생", "언니", "오빠", "누나", "할머니", "할아버지",
        "친구", "남자친구", "여자친구", "남친", "여친", "남편", "아내", "와이프", "아들", "딸",
        "선배", "후배", "동료", "팀장님", "부장님", "사장님", "선생님", "교수님", "이모", "삼촌",
    ]

    /// 혼자서도 장소인 말
    static let places: [String] = [
        "회사", "학교", "헬스장", "도서관", "카페", "편의점", "마트", "백화점", "병원", "공원",
        "영화관", "극장", "미술관", "박물관", "공항", "호텔", "숙소", "시장", "바다", "한강",
        "빵집", "식당", "술집", "국숫집", "분식집",
    ]

    /// 이걸로 끝나면 장소 (앞에 이름이 붙은 경우만: "망원 한강공원", "강릉역")
    static let placeSuffixes: [String] = [
        "카페", "역", "공원", "시장", "해변", "해수욕장", "식당", "마트", "백화점", "도서관",
        "미술관", "박물관", "공항", "터미널", "거리", "호텔", "숲", "산", "섬", "빵집", "국숫집", "술집",
    ]

    /// 다른 말 안에 든 경우 칠하지 않는다 ("카페인"의 "카페", "국수주의"의 "국수")
    static let blocked: [String] = ["카페인", "국수주의", "전화", "전에", "회의", "회사원", "빵빵", "떡하니", "죽겠", "죽을"]

    /// 단어 끝에 붙는 조사 (장소 끝말을 볼 때 떼어 낸다)
    private static let particles = ["에서는", "에서도", "에서", "으로", "까지", "부터", "이랑", "하고", "에는", "에도", "에", "로", "을", "를", "은", "는", "이", "가", "랑", "도", "의"]

    /// 글에서 찾은 기본 단어 (두 글자 이상). 장소는 끝말로, 음식 · 사람은 목록으로
    static func find(in text: String) -> [TranscriptEntity] {
        var result: [TranscriptEntity] = []
        var seen = Set<String>()
        func add(_ word: String, _ kind: TranscriptEntity.Kind) {
            guard word.count >= EntityLexicon.minLength, seen.insert(word).inserted else { return }
            result.append(TranscriptEntity(text: word, kind: kind))
        }
        let masked = blocked.reduce(text) { $0.replacingOccurrences(of: $1, with: String(repeating: " ", count: $1.count)) }
        for food in foods where masked.contains(food) { add(food, .food) }
        for person in people where masked.contains(person) { add(person, .person) }
        for place in places where masked.contains(place) { add(place, .place) }
        // "강릉역까지" → "강릉역", "망원 한강공원에서" → "한강공원"
        let words = masked.components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        for raw in words where !raw.isEmpty {
            let word = stripParticle(raw)
            if let suffix = placeSuffixes.first(where: { word.hasSuffix($0) }), word.count > suffix.count {
                add(word, .place)
            }
        }
        return result
    }

    private static func stripParticle(_ word: String) -> String {
        for particle in particles where word.hasSuffix(particle) && word.count > particle.count + 1 {
            return String(word.dropLast(particle.count))
        }
        return word
    }
}

extension EntityLexicon {
    /// 하이라이트할 항목: 지난 기록 단어장 + 기본 단어장. 겹치면 지난 기록 쪽, 긴 것부터
    static func entities(in text: String, lexicon: [TranscriptEntity]) -> [TranscriptEntity] {
        let known = lexicon.filter { text.contains($0.text) }
        let knownTexts = Set(known.map(\.text))
        let extra = BuiltInLexicon.find(in: text).filter { !knownTexts.contains($0.text) }
        return (known + extra).sorted { $0.text.count > $1.text.count }
    }
}
