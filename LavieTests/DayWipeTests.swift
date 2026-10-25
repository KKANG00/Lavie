//
//  DayWipeTests.swift
//  LavieTests
//

import Foundation
import SwiftData
import Testing
@testable import Lavie

@MainActor
struct DayWipeTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    @Test func testDayThenWipeLeavesEmptyDay() throws {
        let context = try makeContext()
        let date = Date.now.startOfDay.adding(days: -30)
        SampleData.fillTestDay(date, in: context)
        let day = try #require(try context.fetch(FetchDescriptor<DayEntry>()).first)
        #expect(day.blocks.count >= 4)
        #expect(day.summary != nil)

        day.wipe(in: context)
        try context.save()
        #expect(day.blocks.isEmpty && day.inputs.isEmpty && day.summary == nil && day.mood == nil && day.song == nil)
        #expect(try context.fetch(FetchDescriptor<Block>()).isEmpty, "지운 블록이 남지 않는다")
    }

    @Test func fillTestDayReplacesExisting() throws {
        let context = try makeContext()
        let date = Date.now.startOfDay
        SampleData.fillTestDay(date, in: context)
        SampleData.fillTestDay(date, in: context)
        try context.save()
        #expect(try context.fetch(FetchDescriptor<DayEntry>()).count == 1)
        let blocks = try context.fetch(FetchDescriptor<Block>()).count
        #expect(blocks == SampleData.demoPatch.changes.count)
    }

    @Test func deleteAllRemovesDaysBlocksAndTrips() throws {
        let context = try makeContext()
        SampleData.seed(into: context)
        try context.save()
        #expect(try !context.fetch(FetchDescriptor<DayEntry>()).isEmpty)
        #expect(try !context.fetch(FetchDescriptor<Trip>()).isEmpty)

        RecordWipe.deleteAll(in: context)
        #expect(try context.fetch(FetchDescriptor<DayEntry>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<Block>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<Trip>()).isEmpty)
    }
}

struct RecordDraftTests {
    @Test func savesPerDayAndClears() throws {
        let defaults = try #require(UserDefaults(suiteName: "RecordDraftTests"))
        defaults.removePersistentDomain(forName: "RecordDraftTests")
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 20))!
        let other = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 21))!

        RecordDraft.save("공원 산책하고", for: day, defaults: defaults)
        #expect(RecordDraft.load(for: day, defaults: defaults) == "공원 산책하고")
        #expect(RecordDraft.load(for: day.addingTimeInterval(3600 * 20), defaults: defaults) == "공원 산책하고", "같은 날이면 시각과 상관없다")
        #expect(RecordDraft.load(for: other, defaults: defaults) == nil)

        // 빈 글로 저장하면 지운다
        RecordDraft.save("  \n", for: day, defaults: defaults)
        #expect(RecordDraft.load(for: day, defaults: defaults) == nil)

        RecordDraft.save("국수 먹음", for: day, defaults: defaults)
        RecordDraft.clear(for: day, defaults: defaults)
        #expect(RecordDraft.load(for: day, defaults: defaults) == nil)
    }
}
