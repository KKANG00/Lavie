//
//  LavieTests.swift
//  LavieTests
//
//  Created by KKANG on 10/14/26.
//

import Foundation
import SwiftData
import Testing
@testable import Lavie

@MainActor
struct DayMergeTests {
    let container: ModelContainer
    let entry: DayEntry
    let date = Date.now.startOfDay

    init() throws {
        container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        entry = DayEntry(date: date)
        container.mainContext.insert(entry)
        entry.blocks = [
            Block(slot: .morning, approxMinutes: 600, text: "성수 카페에서 플랫화이트", place: Place(name: "성수 카페"), source: .ai, order: 0),
            Block(slot: .lunch, approxMinutes: 740, text: "제육볶음", source: .user, order: 1),
            Block(slot: .dinner, text: "을지로에서 맥주", people: [Person(name: "민지")], source: .ai, order: 2),
        ]
    }

    private func context(_ input: String = "") -> DayContext {
        DayContext.make(date: date, entry: entry, newInput: input, photos: [])
    }

    @Test func contextIsCompactAndMarksUserBlocks() {
        let prompt = context("준호도 왔어").prompt
        #expect(prompt.contains("b1|morning|10:00|성수 카페에서 플랫화이트|@성수 카페"))
        #expect(prompt.contains("b2|lunch|12:20|제육볶음!"))
        #expect(prompt.contains("b3|dinner||을지로에서 맥주|+민지"))
        #expect(!prompt.contains(entry.blocks[0].id.uuidString))
        #expect(prompt.hasSuffix("[새 입력]\n준호도 왔어"))
    }

    @Test func updateChangesOnlyGivenFields() {
        let ctx = context()
        let patch = DayPatch(summary: "", changes: [
            BlockChange(action: .update, target: "b3", slot: .dinner, kind: .meal, people: ["민지", "준호"]),
        ])
        DayComposer.apply(patch, to: entry, context: ctx, resolver: SamplePlaceResolver())

        let dinner = entry.blocks(in: .dinner)
        #expect(dinner.count == 1)
        #expect(dinner[0].text == "을지로에서 맥주")
        #expect(dinner[0].people.map(\.name) == ["민지", "준호"])
    }

    @Test func userEditedBlocksAreProtected() {
        let ctx = context()
        let patch = DayPatch(summary: "", changes: [
            BlockChange(action: .update, target: "b2", text: "김치찌개"),
            BlockChange(action: .remove, target: "b2"),
        ])
        DayComposer.apply(patch, to: entry, context: ctx, resolver: SamplePlaceResolver())

        #expect(entry.blocks(in: .lunch).map(\.text) == ["제육볶음"])
    }

    @Test func addAndRemove() {
        let ctx = context()
        let patch = DayPatch(summary: "새 요약", changes: [
            BlockChange(action: .remove, target: "b1"),
            BlockChange(action: .add, slot: .night, time: "23:10", text: "산책", place: "모르는 공원"),
        ], mood: "😌", songTitle: "밤편지", songArtist: "아이유")
        DayComposer.apply(patch, to: entry, context: ctx, resolver: SamplePlaceResolver())

        #expect(entry.blocks(in: .morning).isEmpty)
        let night = entry.blocks(in: .night)
        #expect(night.first?.approxMinutes == 23 * 60 + 10)
        #expect(night.first?.needsReview == true)
        #expect(entry.summary == "새 요약")
        #expect(entry.mood?.emoji == "😌")
        #expect(entry.song?.displayText == "밤편지 · 아이유")
    }

    @Test func userMoodAndSongAreProtected() {
        entry.setMood("😡")
        entry.song = Song(title: "내가 고른 노래", source: .user)
        let patch = DayPatch(summary: "", changes: [], mood: "😌", songTitle: "다른 노래")
        DayComposer.apply(patch, to: entry, context: context(), resolver: SamplePlaceResolver())
        #expect(entry.mood?.emoji == "😡")
        #expect(entry.song?.title == "내가 고른 노래")
    }

    @Test func contextIncludesDaySummary() {
        entry.mood = DayMood(emoji: "😊", source: .ai)
        entry.song = Song(title: "밤편지", artist: "아이유", source: .user)
        #expect(context().prompt.contains("[요약] 기분 😊 | 음악 밤편지 · 아이유!"))
    }

    @Test func photoSummaryGroupsByHalfHourAndArea() {
        let photos = [600, 605, 620, 700].map {
            PhotoRef(localIdentifier: "\($0)", takenAt: date.addingTimeInterval(TimeInterval($0 * 60)), latitude: 37.5427, longitude: 127.0560)
        }
        #expect(DayContext.summarize(photos) == ["10:00 37.54,127.06 ×3", "11:30 37.54,127.06"])
    }
}

struct DayPatchGuardTests {
    @Test func blankResponsesAreDetected() {
        #expect(DayPatch(summary: "", changes: []).isBlank)
        #expect(DayPatch(summary: "요약", changes: [BlockChange(action: .add)]).isBlank)
        #expect(DayPatch(summary: "요약", changes: [BlockChange(action: .update, target: "b6", slot: .dinner)]).isBlank)
        #expect(!DayPatch(summary: "요약", changes: [BlockChange(action: .update, target: "b6", people: ["수진"])]).isBlank)
        #expect(!DayPatch(summary: "요약", changes: [BlockChange(action: .remove, target: "b3")]).isBlank)
    }

    /// 하루 이야기가 아니라는 답은 비어 있어도 다시 시도하지 않는다
    @Test func notADayPassesValidation() throws {
        try ClaudeDayParser.validate(DayPatch(summary: "", changeCount: 0, changes: [], notADay: true))
        try ClaudeDayParser.validate(DayPatch(summary: "", changeCount: 3, changes: [], notADay: true))
        #expect(throws: DayParserError.self) { try ClaudeDayParser.validate(DayPatch(summary: "", changes: [])) }
    }
}

@MainActor
struct SpecialDayTests {
    @Test func aiOnlySuggestsSpecialDay() throws {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let entry = DayEntry(date: .now)
        container.mainContext.insert(entry)
        let context = DayContext.make(date: .now, entry: entry, newInput: "", photos: [])
        let patch = DayPatch(summary: "콘서트 다녀옴", changes: [], special: .concert, specialTitle: "데이식스 콘서트")
        DayComposer.apply(patch, to: entry, context: context, resolver: SamplePlaceResolver())

        #expect(entry.special == nil)
        #expect(entry.specialSuggestion == SpecialDay(kind: .concert, title: "데이식스 콘서트"))
    }

    @Test func confirmedSpecialDayIsNotReSuggested() throws {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let entry = DayEntry(date: .now)
        container.mainContext.insert(entry)
        entry.special = SpecialDay(kind: .anniversary, title: "생일")
        let context = DayContext.make(date: .now, entry: entry, newInput: "", photos: [])
        DayComposer.apply(DayPatch(summary: "요약", changes: [], special: .concert), to: entry, context: context, resolver: SamplePlaceResolver())
        #expect(entry.specialSuggestion == nil)
        #expect(entry.special?.kind == .anniversary)
    }
}

@MainActor
struct PhotoMatcherTests {
    private func photo(_ id: String, _ minutes: Int) -> PhotoRef {
        PhotoRef(localIdentifier: id, takenAt: Date.now.startOfDay.addingTimeInterval(TimeInterval(minutes * 60)))
    }

    @Test func attachesToNearestTimedBlockAndCapsAtTwo() {
        let cafe = Block(slot: .morning, approxMinutes: 600, text: "카페")
        let lunch = Block(slot: .lunch, approxMinutes: 740, kind: .meal, text: "점심")
        let count = PhotoMatcher.attach([photo("a", 605), photo("b", 610), photo("c", 615), photo("d", 745)], to: [cafe, lunch])

        #expect(cafe.photos.map(\.localIdentifier) == ["a", "b"])
        // 세 번째 카페 사진은 가까운 블록이 꽉 차서 90분 안의 다음 블록(점심, 125분 차이)에도 못 들어간다
        #expect(lunch.photos.map(\.localIdentifier) == ["d"])
        #expect(count == 3)
    }

    @Test func fallsBackToSameSlotAndSkipsAttached() {
        let dinner = Block(slot: .dinner, kind: .meal, text: "저녁")
        let walk = Block(slot: .dinner, kind: .activity, text: "산책", order: 1)
        dinner.photos = [photo("x", 1150)]
        PhotoMatcher.attach([photo("x", 1150), photo("y", 1160)], to: [walk, dinner])

        #expect(dinner.photos.map(\.localIdentifier) == ["x", "y"])
        #expect(walk.photos.isEmpty)
    }
}

struct CompactFormatTests {
    @Test func parsesCompactLines() {
        let change = CompactFormat.change(from: "add||lunch|12:30|meal|김밥천국에서 라볶이|라볶이|회사 근처 김밥천국|민지, 준호")
        #expect(change?.action == .add)
        #expect(change?.slot == .lunch)
        #expect(change?.time == "12:30")
        #expect(change?.kind == .meal)
        #expect(change?.place == "회사 근처 김밥천국")
        #expect(change?.people == ["민지", "준호"])
        let update = CompactFormat.change(from: "update|b1|dinner||meal||||민지,수진")
        #expect(update?.target == "b1")
        #expect(update?.text == "")
        #expect(CompactFormat.change(from: "잘못된 줄") == nil)
    }
}

/// 하루 정리 동의 전에는 아무것도 보내지 않고 원문만 쌓는다
@MainActor
@Suite(.serialized)
struct OrganizeConsentTests {
    /// 시뮬레이터 앱의 개발용 설정(정리 실패 흉내 · 상한 끄기 등)이 테스트 호스트에 남아 있으면 결과가 바뀐다 → 매번 지운다
    init() {
        for key in ["LVForceFailure", "LVMockParser", "LVOffline", "LVOfflineFor", "LVQuotaOff", "LVQuotaUsed", "LVSlowOrganize"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        // 시뮬레이터에서 오늘 정리 횟수를 다 썼으면 상한에 걸려 다른 상태를 못 본다
        OrganizeQuota.shared.resetToday()
    }

    @Test func declinedKeepsRawTextWithoutRunning() throws {
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: OrganizeConsent.key)
        defer { defaults.set(saved, forKey: OrganizeConsent.key) }
        defaults.set(OrganizeConsent.declined.rawValue, forKey: OrganizeConsent.key)

        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let entry = DayEntry(date: Date.now.startOfDay.adding(days: -400))
        container.mainContext.insert(entry)
        let organizer = DayOrganizer()

        organizer.organize(entry, text: "첫 글", kind: .text, audioDuration: nil)
        organizer.organize(entry, text: "둘째 글", kind: .text, audioDuration: nil)
        organizer.retry(entry)

        #expect(!organizer.isRunning(entry))
        #expect(entry.inputs.count == 2)
        #expect(entry.pendingInput == "첫 글\n둘째 글")
        #expect(entry.organizeError == nil)
        #expect(entry.blocks.isEmpty)
    }
}

/// 하루요약 말투: 매 호출 프롬프트에 한 줄만 더해지고, 캐시되는 instructions는 그대로
@MainActor
struct SummaryToneTests {
    let date = Date(timeIntervalSince1970: 1_790_000_000).startOfDay

    @Test func promptHasToneLineForEachPreset() {
        for tone in SummaryTone.allCases {
            let prompt = DayContext.make(date: date, entry: nil, newInput: "산책했어", photos: [], tone: tone).prompt
            let lines = prompt.components(separatedBy: "\n")
            #expect(lines[1] == tone.promptLine)
            #expect(lines[1].hasPrefix("[요약 말투] "))
            #expect(lines[1].contains(tone.example))
            #expect(lines.filter { $0.hasPrefix("[요약 말투]") }.count == 1)
            #expect(!DayContext.instructions.contains("[요약 말투]"))
        }
    }

    @Test func toneOnlyAddsOneLine() {
        let plain = DayContext.make(date: date, entry: nil, newInput: "산책했어", photos: []).prompt
        let withoutTone = plain.components(separatedBy: "\n").filter { !$0.hasPrefix("[요약 말투]") }
        // 예전 프롬프트: 날짜 · [새 입력] · 글
        #expect(withoutTone == ["날짜 \(date.koString("yyyy-MM-dd EEE"))", "[새 입력]", "산책했어"])
        for tone in SummaryTone.allCases {
            let other = DayContext.make(date: date, entry: nil, newInput: "산책했어", photos: [], tone: tone).prompt
            #expect(other.replacingOccurrences(of: tone.promptLine, with: SummaryTone.default.promptLine) == plain)
        }
    }

    @Test func storedToneFallsBackToDefault() {
        let defaults = UserDefaults.standard
        let saved = defaults.string(forKey: SummaryTone.key)
        defer { defaults.set(saved, forKey: SummaryTone.key) }
        defaults.set("memo", forKey: SummaryTone.key)
        #expect(SummaryTone.current == .memo)
        defaults.set("없는값", forKey: SummaryTone.key)
        #expect(SummaryTone.current == .default)
        defaults.removeObject(forKey: SummaryTone.key)
        #expect(SummaryTone.current == .default)
    }

    @Test func namesAreUniqueAndFriendly() {
        let names = SummaryTone.allCases.map(\.name)
        #expect(Set(names).count == 5)
        #expect(!names.contains { $0.contains("체") })
    }
}
