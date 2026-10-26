//
//  DayEntry.swift
//  Lavie
//

import Foundation
import SwiftData

// iCloud(CloudKit) 동기화: 고유 제약 없음 · 모든 속성은 기본값이나 옵셔널.
// 하루 하나는 앱 코드가 지킨다 (DayEntry.findOrCreate, 겹치면 DayDedupe가 합친다)

@Model
final class DayEntry {
    /// 그날 0시(기기 타임존). 하루 하나 (findOrCreate로만 만든다)
    var date: Date = Date.distantPast
    /// 만든 시각. 같은 날이 두 기기에서 생겼을 때 남길 쪽을 정한다 (예전 기록은 nil)
    var createdAt: Date?
    var summary: String?
    var weather: Weather?
    /// 하루 기분. 달력에 표시된다.
    var mood: DayMood?
    /// 그날의 음악
    var song: Song?
    /// 특별한 날 (사용자가 별을 찍어야 확정)
    var special: SpecialDay?
    /// AI가 제안한 특별한 날. 사용자가 표시하거나 닫기 전까지 배너로 보인다
    var specialSuggestion: SpecialDay?
    /// 그날의 색 (#RRGGBB, 파스텔로 보정된 값). nil이면 기분 기본 색
    var colorHex: String?
    /// 사용자가 직접 고른 색이면 true (자동 계산이 덮어쓰지 않는다)
    var colorIsUser: Bool?
    /// 정리 중이거나 정리에 실패한 원문. 성공하면 nil (앱이 꺼져도 다시 시도할 수 있게 저장)
    var pendingInput: String?
    /// 마지막 정리 실패 메시지 (있으면 실패한 상태)
    var organizeError: String?
    /// 실패 원인 코드 (OrganizeFailure.rawValue, 디버깅용으로 화면엔 안 쓴다). 모르는 값 · 예전 기록은 우리 쪽 문제
    var organizeFailure: String?
    /// 오프라인이라 정리를 미뤄 둔 원문이면 true. 연결되면 알아서 정리한다
    var awaitingConnection: Bool?
    /// 오늘 정리 횟수(OrganizeQuota)를 다 써서 미뤄 둔 원문이면 true. 다음 날 알아서 정리한다
    var awaitingQuota: Bool?
    /// 더 이상 쓰지 않는다 (예전 "직접 칸에 넣기"). 저장소 이전 없이 두려고 남겨 둔 속성
    var manualNote: String?
    var inputs: [RawInput] = []
    /// CloudKit은 관계가 옵셔널이어야 한다. 저장 이름은 예전 그대로 blocks (originalName), 코드에서는 blocks를 쓴다
    @Relationship(deleteRule: .cascade, originalName: "blocks", inverse: \Block.day)
    var blockList: [Block]? = []
    var updatedAt: Date = Date.distantPast

    /// 직접 부르지 말고 findOrCreate를 쓴다 (테스트 · 빈 저장소에 넣는 샘플만 예외)
    init(date: Date) {
        self.date = date.startOfDay
        self.createdAt = .now
        self.inputs = []
        self.blockList = []
        self.updatedAt = .now
    }

    /// 지운 블록은 빼고 돌려준다 (모든 기록 지우기 직후 화면이 지운 블록을 읽다 꺼지지 않게)
    var blocks: [Block] {
        get { isDeleted ? [] : (blockList ?? []).filter { !$0.isDeleted } }
        set { blockList = newValue }
    }

    func blocks(in slot: Slot) -> [Block] {
        blocks
            .filter { $0.slot == slot }
            .sorted { ($0.approxMinutes ?? Int.max, $0.order) < ($1.approxMinutes ?? Int.max, $1.order) }
    }

    /// 시간순으로 정렬한 모든 블록
    var orderedBlocks: [Block] {
        Slot.allCases.flatMap { blocks(in: $0) }
    }

    var isSpecial: Bool { special != nil }

    /// 정리에 실패했는지 (원인은 failure)
    var organizeFailed: Bool { organizeError != nil || organizeFailure != nil }
    /// 실패 원인. 실패가 아니면 nil, 코드가 없거나 모르는 값이면 unknown
    var failure: OrganizeFailure? {
        guard organizeFailed else { return nil }
        return OrganizeFailure(code: organizeFailure ?? "")
    }

    func setColor(_ hex: String?, byUser: Bool) {
        colorHex = hex
        colorIsUser = byUser && hex != nil
        touch()
    }

    func setMood(_ emoji: String) {
        mood = DayMood(emoji: emoji, source: .user)
        touch()
    }

    /// 시간순 장소 (같은 장소가 연달아 나오면 하나로)
    var places: [Place] {
        var result: [Place] = []
        for place in orderedBlocks.compactMap(\.place) where result.last?.name != place.name {
            result.append(place)
        }
        return result
    }

    var photos: [PhotoRef] {
        orderedBlocks.flatMap(\.photos)
    }

    var foods: [String] {
        blocks.compactMap(\.foodName)
    }

    var people: [Person] {
        var seen = Set<String>()
        return orderedBlocks.flatMap(\.people).filter { seen.insert($0.name).inserted }
    }

    var isEmpty: Bool {
        blocks.isEmpty && inputs.isEmpty
    }

    func touch() {
        updatedAt = .now
    }

    /// 하루를 기록 전으로 되돌린다 (기록 지우기). 사진첩의 사진은 건드리지 않는다
    func wipe(in context: ModelContext) {
        for block in blocks { context.delete(block) }
        blocks = []
        inputs = []
        summary = nil
        weather = nil
        mood = nil
        song = nil
        special = nil
        specialSuggestion = nil
        colorHex = nil
        colorIsUser = nil
        pendingInput = nil
        organizeError = nil
        organizeFailure = nil
        awaitingConnection = nil
        awaitingQuota = nil
        manualNote = nil
        touch()
    }
}

@Model
final class Block {
    var id: UUID = UUID()
    var slot: Slot = Slot.morning
    /// 대략 시각: 0시부터 분. "12:20" → 740
    var approxMinutes: Int?
    var kind: BlockKind = BlockKind.activity
    var text: String = ""
    var foodName: String?
    var place: Place?
    var people: [Person] = []
    var photos: [PhotoRef] = []
    var source: ValueSource = ValueSource.user
    var needsReview: Bool = false
    /// 같은 시간대 안에서 시각이 없을 때 쓰는 순서
    var order: Int = 0
    var day: DayEntry?

    init(
        slot: Slot,
        approxMinutes: Int? = nil,
        kind: BlockKind? = nil,
        text: String,
        foodName: String? = nil,
        place: Place? = nil,
        people: [Person] = [],
        photos: [PhotoRef] = [],
        source: ValueSource = .user,
        needsReview: Bool = false,
        order: Int = 0
    ) {
        self.id = UUID()
        self.slot = slot
        self.approxMinutes = approxMinutes
        self.kind = kind ?? slot.defaultKind
        self.text = text
        self.foodName = foodName
        self.place = place
        self.people = people
        self.photos = photos
        self.source = source
        self.needsReview = needsReview
        self.order = order
    }

    var timeText: String? {
        approxMinutes.map(Self.format(minutes:))
    }

    static func format(minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}
