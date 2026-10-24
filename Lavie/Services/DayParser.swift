//
//  DayParser.swift
//  Lavie
//
//  원문 → DayPatch. 3단계에서 Claude for Foundation Models(`LanguageModelSession` + `DayPatch`) 구현을 붙인다.
//

import Foundation
import SwiftData

/// 모델 호출은 메인 스레드 밖에서 한다(네트워크가 멈춰도 화면 · 시간 제한 타이머가 살아 있도록).
/// 프롬프트 문자열만 받아 DayPatch를 돌려주고, 하루에 적용하는 건 메인에서 DayComposer가 한다.
nonisolated protocol DayParser: Sendable {
    @concurrent func parse(prompt: String) async throws -> DayPatch
}

extension DayParser {
    func parse(_ context: DayContext) async throws -> DayPatch {
        try await parse(prompt: context.prompt)
    }
}

/// 화면 작업용 가짜 파서. 데모 원문이면 샘플 하루를, 아니면 문장 하나를 블록 하나로 만든다.
nonisolated struct MockDayParser: DayParser {
    @concurrent func parse(prompt: String) async throws -> DayPatch {
        try await Task.sleep(for: .seconds(1.2))
        let input = prompt.components(separatedBy: "[새 입력]\n").last ?? ""
        if input.contains("성수 카페") {
            return SampleData.demoPatch
        }
        let sentences = input
            .split(whereSeparator: { ".!?\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let minutes = Calendar.current.dateComponents([.hour, .minute], from: .now)
        let slot = PatchSlot.from(Slot.from(minutes: minutes.hour! * 60 + minutes.minute!))
        return DayPatch(
            summary: sentences.first ?? "",
            changes: sentences.map { BlockChange(action: .add, slot: slot, text: $0) }
        )
    }
}

/// 장소 이름 → Place. 좌표는 정리 뒤에 PlaceLocator가 사진 위치 · 지도 검색으로 채운다
@MainActor
protocol PlaceResolver {
    func resolve(_ name: String) -> Place
}

/// 실제 기록: 이름만 두고 "확인 필요". 좌표는 PlaceLocator가 채운다
struct NamePlaceResolver: PlaceResolver {
    func resolve(_ name: String) -> Place {
        Place(name: name, confirmed: false)
    }
}

/// 샘플 장소만 좌표를 알고, 나머지는 "확인 필요"
struct SamplePlaceResolver: PlaceResolver {
    func resolve(_ name: String) -> Place {
        SampleData.knownPlaces.first { $0.name == name } ?? Place(name: name, confirmed: false)
    }
}

enum DayComposer {
    /// DayPatch를 하루에 적용한다. 사용자가 고친 값(source == .user)은 건드리지 않는다.
    static func apply(_ patch: DayPatch, to entry: DayEntry, context: DayContext, resolver: PlaceResolver) {
        if !patch.summary.isEmpty {
            entry.summary = patch.summary
        }

        var nextOrder = (entry.blocks.map(\.order).max() ?? -1) + 1
        for change in patch.changes {
            switch change.action {
            case .add:
                guard !change.text.isEmpty else { continue }
                let block = Block(slot: change.slot.slot, kind: change.kind.kind, text: change.text, source: .ai, order: nextOrder)
                nextOrder += 1
                update(block, with: change, resolver: resolver)
                entry.blocks.append(block)

            case .update:
                guard let block = context.blocksByID[change.target], block.source != .user else { continue }
                if !change.text.isEmpty { block.text = change.text }
                // update에서 slot · kind는 항상 오므로 그대로 반영한다
                block.slot = change.slot.slot
                block.kind = change.kind.kind
                update(block, with: change, resolver: resolver)

            case .remove:
                guard let block = context.blocksByID[change.target], block.source != .user else { continue }
                entry.blocks.removeAll { $0.id == block.id }
                block.modelContext?.delete(block)
            }
        }

        if !patch.mood.isEmpty, entry.mood?.source != .user {
            entry.mood = DayMood(emoji: patch.mood, source: .ai)
        }

        // 특별한 날은 제안만 한다. 확정은 사용자가 별을 찍어야 한다 (PRD §4.6.2)
        if let kind = patch.special.kind, entry.special == nil {
            let title = patch.specialTitle.trimmingCharacters(in: .whitespaces)
            entry.specialSuggestion = SpecialDay(kind: kind, title: title.isEmpty ? nil : title)
        }

        if !patch.songTitle.isEmpty, entry.song?.source != .user {
            if entry.colorIsUser != true, entry.song?.title != patch.songTitle { entry.colorHex = nil }
            entry.song = Song(title: patch.songTitle, artist: patch.songArtist.isEmpty ? nil : patch.songArtist, source: .ai)
        }

        if let condition = patch.weather.condition, entry.weather?.source != .user {
            entry.weather = Weather(condition: condition, source: .ai, locationName: entry.weather?.locationName)
        }
        entry.touch()
    }

    /// add · update 공통: 빈 값은 "그대로"
    private static func update(_ block: Block, with change: BlockChange, resolver: PlaceResolver) {
        if let minutes = minutes(from: change.time) { block.approxMinutes = minutes }
        if !change.food.isEmpty { block.foodName = change.food }
        if !change.people.isEmpty { block.people = change.people.map(Person.init(name:)) }
        if !change.place.isEmpty, block.place?.name != change.place {
            block.place = resolver.resolve(change.place)
        }
        block.needsReview = block.place?.confirmed == false
    }

    /// "12:20" → 740
    static func minutes(from text: String) -> Int? {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }
}

extension PatchSlot {
    nonisolated static func from(_ slot: Slot) -> PatchSlot {
        switch slot {
        case .morning: .morning
        case .lunch: .lunch
        case .afternoon: .afternoon
        case .dinner: .dinner
        case .night: .night
        }
    }
}
