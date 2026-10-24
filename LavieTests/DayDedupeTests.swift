//
//  DayDedupeTests.swift
//  LavieTests
//
//  하루 하나 지키기: findOrCreate · 두 기기에서 같은 날이 생겼을 때 합치기 · CloudKit 호환 스키마
//

import Foundation
import SwiftData
import Testing
@testable import Lavie

@MainActor
struct DayDedupeTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    private func count(_ context: ModelContext) throws -> Int {
        try context.fetch(FetchDescriptor<DayEntry>()).count
    }

    @Test func findOrCreateReusesSameDay() throws {
        let context = try makeContext()
        let morning = Date.now.startOfDay.addingTimeInterval(9 * 3600)
        let a = DayEntry.findOrCreate(morning, in: context)
        let b = DayEntry.findOrCreate(morning.addingTimeInterval(10 * 3600), in: context)
        try context.save()
        #expect(a === b)
        #expect(a.date == morning.startOfDay)
        #expect(try count(context) == 1)
        #expect(DayEntry.find(morning.adding(days: 1), in: context) == nil)
    }

    @Test func findPicksSameKeeperAsDedupe() throws {
        let context = try makeContext()
        let date = Date.now.startOfDay.adding(days: -3)
        let old = DayEntry(date: date)
        old.createdAt = nil // 예전 기록
        let new = DayEntry(date: date)
        context.insert(new)
        context.insert(old)
        try context.save()
        #expect(DayEntry.find(date, in: context) === old)
        DayDedupe.run(in: context)
        let left = try context.fetch(FetchDescriptor<DayEntry>())
        #expect(left.count == 1 && left.first === old)
    }

    /// 두 기기가 같은 날을 따로 만든 경우: 블록 · 입력은 모두, 값은 사용자가 고친 것 → 새 것
    @Test func mergesTwoDevicesSameDay() throws {
        let context = try makeContext()
        let date = Date.now.startOfDay.adding(days: -10)

        let a = DayEntry(date: date)
        a.createdAt = date.addingTimeInterval(100)
        a.updatedAt = date.addingTimeInterval(200)
        a.inputs = [RawInput(createdAt: date.addingTimeInterval(100), kind: .text, text: "아침에 공원 산책")]
        a.blocks = [Block(slot: .morning, text: "공원 산책", order: 0)]
        a.mood = DayMood(emoji: "😊", source: .user)
        a.summary = "산책한 날"
        a.weather = Weather(condition: .rain, source: .api)

        let b = DayEntry(date: date)
        b.createdAt = date.addingTimeInterval(150)
        b.updatedAt = date.addingTimeInterval(500) // 더 늦게 고침
        b.inputs = [RawInput(createdAt: date.addingTimeInterval(400), kind: .voice, text: "저녁에 국수 먹음")]
        b.blocks = [Block(slot: .dinner, text: "칼국수", order: 0)]
        b.mood = DayMood(emoji: "😴", source: .ai)
        b.summary = "국수 먹은 날"
        b.song = Song(title: "지어낸 노래", source: .user)
        b.weather = Weather(condition: .clear, source: .user)
        b.colorHex = "#AABBCC"
        b.colorIsUser = true

        context.insert(b)
        context.insert(a)
        try context.save()

        #expect(DayDedupe.run(in: context) == 1)
        let days = try context.fetch(FetchDescriptor<DayEntry>())
        #expect(days.count == 1)
        let day = try #require(days.first)
        #expect(day === a, "먼저 만든 쪽을 남긴다")
        #expect(Set(day.blocks.map(\.text)) == ["공원 산책", "칼국수"])
        #expect(Set(day.blocks.map(\.order)).count == 2, "옮긴 블록은 순서가 겹치지 않는다")
        #expect(day.inputs.map(\.text) == ["아침에 공원 산책", "저녁에 국수 먹음"])
        #expect(day.mood?.emoji == "😊", "사용자가 고른 기분이 AI 값보다 우선")
        #expect(day.weather?.condition == .clear, "사용자 날씨가 우선")
        #expect(day.summary == "국수 먹은 날", "나머지는 새 값")
        #expect(day.song?.title == "지어낸 노래", "한쪽에만 있으면 그대로")
        #expect(day.colorHex == "#AABBCC" && day.colorIsUser == true)
        #expect(day.updatedAt == date.addingTimeInterval(500))
        #expect(try context.fetch(FetchDescriptor<Block>()).count == 2, "블록은 지워지지 않는다")
    }

    /// 두 기기가 같은 데이터로 각각 합쳐도 같은 쪽을 남겨야 한다 (다르면 서로 지워 둘 다 사라진다)
    @Test func keeperIsIndependentOfFetchOrder() throws {
        let date = Date.now.startOfDay
        func make() -> (DayEntry, DayEntry) {
            let x = DayEntry(date: date)
            let y = DayEntry(date: date)
            x.createdAt = date.addingTimeInterval(10)
            y.createdAt = date.addingTimeInterval(10)
            x.inputs = [RawInput(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, createdAt: date, kind: .text, text: "가")]
            y.inputs = [RawInput(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, createdAt: date, kind: .text, text: "나")]
            return (x, y)
        }
        let (x, y) = make()
        #expect(DayEntry.primary(of: [x, y]) === x)
        #expect(DayEntry.primary(of: [y, x]) === x)
    }

    @Test func mergesPendingInputs() throws {
        let context = try makeContext()
        let date = Date.now.startOfDay.adding(days: -2)
        let a = DayEntry(date: date)
        a.createdAt = date
        a.pendingInput = "정리 못 한 글 하나"
        let b = DayEntry(date: date)
        b.createdAt = date.addingTimeInterval(1)
        b.pendingInput = "정리 못 한 글 둘"
        b.awaitingConnection = true
        b.updatedAt = a.updatedAt.addingTimeInterval(10)
        context.insert(a)
        context.insert(b)
        DayDedupe.run(in: context)
        let day = try #require(try context.fetch(FetchDescriptor<DayEntry>()).first)
        #expect(day.pendingInput == "정리 못 한 글 하나\n정리 못 한 글 둘")
        #expect(day.awaitingConnection == true)
    }

    @Test func leavesDistinctDaysAlone() throws {
        let context = try makeContext()
        _ = DayEntry.findOrCreate(.now, in: context)
        _ = DayEntry.findOrCreate(Date.now.adding(days: -1), in: context)
        #expect(DayDedupe.run(in: context) == 0)
        #expect(try count(context) == 2)
    }

    @Test func skipsBusyDays() throws {
        let context = try makeContext()
        let date = Date.now.startOfDay
        context.insert(DayEntry(date: date))
        context.insert(DayEntry(date: date))
        #expect(DayDedupe.run(in: context, skipping: [date]) == 0)
        #expect(try count(context) == 2)
    }

    /// 스키마가 CloudKit 규칙(고유 제약 없음 · 기본값 · 옵셔널 관계)을 지키는지: CloudKit 저장소로 열어 본다
    @Test func schemaLoadsWithCloudKit() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "lavie-ck-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let config = ModelConfiguration(
            schema: CloudSync.schema,
            url: dir.appending(path: "test.store"),
            cloudKitDatabase: .private(CloudSync.containerID)
        )
        let container = try ModelContainer(for: CloudSync.schema, configurations: [config])
        let context = ModelContext(container)
        _ = DayEntry.findOrCreate(.now, in: context)
        try context.save()
        #expect(try count(context) == 1)
    }
}
