//
//  ClaudeParserTests.swift
//  LavieTests
//
//  실제 Claude API를 부른다. Secrets.plist에 키가 없으면 건너뛴다.
//

import ClaudeForFoundationModels
import Foundation
import SwiftData
import Testing
@testable import Lavie

@MainActor
@Suite(.enabled(if: Secrets.anthropicAPIKey != nil))
struct ClaudeParserTests {
    @Test func organizeThenAppend() async throws {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let date = Date.now.startOfDay
        let entry = DayEntry(date: date)
        container.mainContext.insert(entry)
        var parser = ClaudeDayParser(auth: .apiKey(Secrets.anthropicAPIKey!))
        let started = Date.now
        parser.onUsage = { probeLog("── 토큰", $0) }
        defer { probeLog("소요", Date.now.timeIntervalSince(started)) }
        parser.onRawResponse = { probeLog("── RAW", $0.prefix(300)) }


        // 1) 하루 정리
        let first = DayContext.make(date: date, entry: entry, newInput: SampleData.demoTranscript, photos: [])
        let patch1 = try await parser.parse(first)
        DayComposer.apply(patch1, to: entry, context: first, resolver: SamplePlaceResolver())
        probeLog("── 1차 프롬프트\n\(first.prompt)\n── 결과 요약: \(entry.summary ?? "-")")
        entry.orderedBlocks.forEach { probeLog(DayContext.line(id: "-", block: $0)) }
        probeLog("기분:", entry.mood?.emoji ?? "-", "음악:", entry.song?.displayText ?? "-")
        #expect(entry.song?.title.contains("밤편지") == true)
        #expect(entry.mood != nil)
        #expect(entry.blocks.count >= 4)

        // 2) 덧붙이기: 기존 블록 보충 + 새 일
        let before = entry.blocks.count
        let second = DayContext.make(date: date, entry: entry, newInput: "아 저녁에 수진이도 왔었어. 그리고 자기 전에 비가 엄청 왔어.", photos: [])
        let patch2 = try await parser.parse(second)
        probeLog("── 2차 프롬프트\n\(second.prompt)\n── 2차 changes")
        patch2.changes.forEach { probeLog($0.action, $0.target ?? "-", $0.text ?? "", $0.people ?? []) }
        probeLog("날씨:", String(describing: patch2.weather))
        DayComposer.apply(patch2, to: entry, context: second, resolver: SamplePlaceResolver())
        entry.orderedBlocks.forEach { probeLog(DayContext.line(id: "-", block: $0)) }

        #expect(entry.blocks.flatMap(\.people).contains { $0.name.contains("수진") })
        #expect(entry.blocks.count <= before + 1, "수진은 기존 저녁 블록 update여야 한다")
    }

    /// 기존 일에 감상만 덧붙인 입력: 바뀐 게 적어도 실패하면 안 된다 (2026-10-22 "정리 결과가 비어 있어요" 반복)
    @Test func reactionToExistingEvent() async throws {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let date = Date.now.startOfDay
        let entry = DayEntry(date: date)
        container.mainContext.insert(entry)
        entry.blocks = [
            Block(slot: .morning, text: "한강 러닝", source: .ai, order: 0),
            Block(slot: .afternoon, text: "카페에서 공부", source: .ai, order: 1),
            Block(slot: .dinner, text: "친구랑 사진전 관람", source: .ai, order: 2),
        ]
        entry.mood = DayMood(emoji: "😊", source: .ai)
        entry.summary = "러닝으로 시작해 공부하고 저녁엔 사진전을 봤다."

        var parser = ClaudeDayParser(auth: .apiKey(Secrets.anthropicAPIKey!))
        parser.onRawResponse = { probeLog("── 감상 RAW", $0.prefix(400)) }
        let context = DayContext.make(date: date, entry: entry, newInput: "사진전 생각보다 훨씬 좋았어.", photos: [])
        let patch = try await parser.parse(context)
        DayComposer.apply(patch, to: entry, context: context, resolver: SamplePlaceResolver())
        entry.orderedBlocks.forEach { probeLog(DayContext.line(id: "-", block: $0)) }

        #expect(entry.blocks.count == 3, "새 블록 없이 기존 사진전 블록에 반영")
        #expect(entry.blocks.contains { $0.text.contains("사진전") && $0.text.contains("좋") })
    }

    /// 보내기 전 검사는 지나지만 하루 이야기가 아닌 글: 블록을 만들지 않아야 한다
    @Test func meaninglessSentenceIsNotADay() async throws {
        let input = "바나나 우주선 파란 냉장고 금요일 춤"
        #expect(InputCheck.hasContent(input))
        var parser = ClaudeDayParser(auth: .apiKey(Secrets.anthropicAPIKey!))
        parser.onRawResponse = { probeLog("── notADay RAW", $0.prefix(400)) }
        let context = DayContext.make(date: .now.startOfDay, entry: nil, newInput: input, photos: [])
        let patch = try await parser.parse(context)
        probeLog("notADay:", patch.notADay, "changes:", patch.changes.count)
        #expect(patch.notADay || patch.changes.isEmpty)
    }
}

/// 시뮬레이터 프로세스는 Mac 파일시스템에 쓸 수 있다. 결과 확인용 로그.
nonisolated func probeLog(_ items: Any...) {
    let line = items.map { "\($0)" }.joined(separator: " ") + "\n"
    let url = URL(fileURLWithPath: "/tmp/claude-501/claude_probe.log")
    if let handle = try? FileHandle(forWritingTo: url) {
        handle.seekToEndOfFile(); handle.write(line.data(using: .utf8)!); try? handle.close()
    } else {
        try? line.write(to: url, atomically: true, encoding: .utf8)
    }
}
