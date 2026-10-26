//
//  DayDedupe.swift
//  Lavie
//
//  하루 하나 지키기. CloudKit은 고유 제약이 없어서 두 기기가 같은 날을 따로 만들면 둘이 된다.
//  만들 때는 findOrCreate로 있는 날을 쓰고, 그래도 겹치면(동기화로 들어온 날) merge로 하나로 합친다.
//  남길 쪽은 두 기기에서 똑같이 고르도록 동기화되는 값으로만 정한다 (서로 다른 쪽을 지우면 둘 다 사라진다).
//

import Foundation
import SwiftData

extension DayEntry {
    /// 그날 기록 (겹쳐 있으면 남길 쪽)
    static func find(_ date: Date, in context: ModelContext) -> DayEntry? {
        let day = date.startOfDay
        let found = (try? context.fetch(FetchDescriptor<DayEntry>(predicate: #Predicate { $0.date == day }))) ?? []
        return primary(of: found)
    }

    /// 그날 기록. 없으면 만들어 넣는다
    static func findOrCreate(_ date: Date, in context: ModelContext) -> DayEntry {
        if let found = find(date, in: context) { return found }
        let new = DayEntry(date: date)
        context.insert(new)
        return new
    }

    /// 같은 날 여럿 중 남길 쪽. @Query 결과에도 쓴다
    static func primary(of entries: [DayEntry]) -> DayEntry? {
        entries.filter { !$0.isDeleted }.min(by: keepsBefore)
    }

    /// 남길 순서: 먼저 만든 날(예전 기록은 맨 앞) → 첫 입력 id → 늦게 고친 날
    static func keepsBefore(_ a: DayEntry, _ b: DayEntry) -> Bool {
        let ca = a.createdAt ?? .distantPast
        let cb = b.createdAt ?? .distantPast
        if ca != cb { return ca < cb }
        let ia = a.inputs.map(\.id.uuidString).min() ?? ""
        let ib = b.inputs.map(\.id.uuidString).min() ?? ""
        if ia != ib { return ia < ib }
        return a.updatedAt > b.updatedAt
    }
}

enum DayDedupe {
    /// 같은 날짜가 둘 이상이면 하나로 합친다. 합친 날 수를 돌려준다.
    /// 정리 중인 날은 건드리지 않는다 (끝나면 다음 번에 합친다)
    @discardableResult
    static func run(in context: ModelContext, skipping busy: Set<Date> = []) -> Int {
        let all = (try? context.fetch(FetchDescriptor<DayEntry>())) ?? []
        let groups = Dictionary(grouping: all) { $0.date.startOfDay }
        var merged = 0
        for (date, entries) in groups where entries.count > 1 && !busy.contains(date) {
            let sorted = entries.sorted(by: DayEntry.keepsBefore)
            let keeper = sorted[0]
            for duplicate in sorted.dropFirst() {
                merge(duplicate, into: keeper)
                context.delete(duplicate)
            }
            merged += 1
        }
        if merged > 0 { try? context.save() }
        return merged
    }

    /// other의 블록 · 입력 · 값을 keeper로 옮긴다 (other는 지우지 않는다)
    static func merge(_ other: DayEntry, into keeper: DayEntry) {
        // 새 값이 이긴다: 늦게 고친 쪽
        let otherIsNewer = other.updatedAt > keeper.updatedAt

        // 블록: 옮기고 순서는 keeper 뒤로
        let keeperIDs = Set(keeper.blocks.map(\.id))
        var nextOrder = (keeper.blocks.map(\.order).max() ?? -1) + 1
        for block in other.blocks.sorted(by: { $0.order < $1.order }) {
            guard !keeperIDs.contains(block.id) else { continue }
            block.order = nextOrder
            nextOrder += 1
            block.day = keeper
        }
        other.blocks = []

        // 입력: 합치고 시간순
        let inputIDs = Set(keeper.inputs.map(\.id))
        keeper.inputs = (keeper.inputs + other.inputs.filter { !inputIDs.contains($0.id) })
            .sorted { $0.createdAt < $1.createdAt }

        // 출처가 있는 값: 사용자가 고친 값 → 새 값 → 있는 값
        keeper.weather = pick(keeper.weather, other.weather, otherIsNewer) { $0.source == .user }
        keeper.mood = pick(keeper.mood, other.mood, otherIsNewer) { $0.source == .user }
        keeper.song = pick(keeper.song, other.song, otherIsNewer) { $0.source == .user }

        // 나머지: 새 값 → 있는 값
        keeper.summary = pick(keeper.summary, other.summary, otherIsNewer)
        keeper.special = pick(keeper.special, other.special, otherIsNewer)
        keeper.specialSuggestion = keeper.special == nil
            ? pick(keeper.specialSuggestion, other.specialSuggestion, otherIsNewer) : nil

        // 색: 사용자가 고른 색 → 새 값 (색과 출처는 같이 옮긴다)
        let keeperUserColor = keeper.colorIsUser == true && keeper.colorHex != nil
        let otherUserColor = other.colorIsUser == true && other.colorHex != nil
        if (otherUserColor && (!keeperUserColor || otherIsNewer))
            || (!keeperUserColor && other.colorHex != nil && (keeper.colorHex == nil || otherIsNewer)) {
            keeper.colorHex = other.colorHex
            keeper.colorIsUser = other.colorIsUser
        }

        // 정리 못 한 원문: 둘 다 있으면 이어 붙이고, 상태는 새 쪽을 따른다
        if let otherPending = other.pendingInput {
            if let mine = keeper.pendingInput {
                if mine != otherPending { keeper.pendingInput = mine + "\n" + otherPending }
                if otherIsNewer { copyOrganizeState(from: other, to: keeper) }
            } else {
                keeper.pendingInput = otherPending
                copyOrganizeState(from: other, to: keeper)
            }
        }

        keeper.updatedAt = max(keeper.updatedAt, other.updatedAt)
    }

    private static func copyOrganizeState(from other: DayEntry, to keeper: DayEntry) {
        keeper.organizeError = other.organizeError
        keeper.organizeFailure = other.organizeFailure
        keeper.awaitingConnection = other.awaitingConnection
        keeper.awaitingQuota = other.awaitingQuota
    }

    private static func pick<T>(_ mine: T?, _ other: T?, _ otherIsNewer: Bool, preferred: (T) -> Bool = { _ in false }) -> T? {
        guard let other else { return mine }
        guard let mine else { return other }
        switch (preferred(mine), preferred(other)) {
        case (true, false): return mine
        case (false, true): return other
        default: return otherIsNewer ? other : mine
        }
    }
}
