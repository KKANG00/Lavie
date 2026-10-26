//
//  EvalTests.swift
//  LavieTests
//
//  AI 정리 품질 비교. 평소에는 꺼져 있고, 환경변수로 켤 때만 API를 부른다.
//  TEST_RUNNER_LAVIE_EVAL=1 xcodebuild test ... -only-testing:LavieTests/EvalTests
//  선택: TEST_RUNNER_LAVIE_EVAL_SAMPLES=id1,id2   TEST_RUNNER_LAVIE_EVAL_MODELS=haiku,sonnet
//        TEST_RUNNER_LAVIE_EVAL_PROMPTS=v1,v2     TEST_RUNNER_LAVIE_EVAL_RUNS=3
//        TEST_RUNNER_LAVIE_EVAL_TONE=memo (하루요약 말투, SummaryTone rawValue. 없으면 기본)
//  결과: /tmp/claude-501/eval/results.jsonl (한 줄 = 한 번 실행), 샘플별 원본은 runs/
//

import ClaudeForFoundationModels
import Foundation
import SwiftData
import Testing
@testable import Lavie

private let env = ProcessInfo.processInfo.environment

@MainActor
@Suite(.enabled(if: env["LAVIE_EVAL"] == "1"))
struct EvalTests {
    static let outputDir = URL(fileURLWithPath: "/tmp/claude-501/eval")
    static var concurrency: Int { Int(env["LAVIE_EVAL_CONCURRENCY"] ?? "6") ?? 6 }
    static var tone: SummaryTone { env["LAVIE_EVAL_TONE"].flatMap(SummaryTone.init(rawValue:)) ?? .default }

    struct Job: Sendable {
        let sample: EvalSample
        let model: String
        let prompt: String
        let run: Int
    }

    @Test func run() async throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("samples.json")
        let samples = try JSONDecoder().decode(EvalSampleFile.self, from: Data(contentsOf: url)).samples
        let only = env["LAVIE_EVAL_SAMPLES"].map { Set($0.split(separator: ",").map(String.init)) }
        let models = (env["LAVIE_EVAL_MODELS"] ?? "haiku,sonnet").split(separator: ",").map(String.init)
        let prompts = (env["LAVIE_EVAL_PROMPTS"] ?? "v1,v2").split(separator: ",").map(String.init)
        let runs = Int(env["LAVIE_EVAL_RUNS"] ?? "1") ?? 1

        let runsDir = Self.outputDir.appendingPathComponent("runs")
        try FileManager.default.createDirectory(at: runsDir, withIntermediateDirectories: true)

        var jobs: [Job] = []
        for sample in samples where only?.contains(sample.id) ?? true {
            for model in models { for prompt in prompts { for run in 1...runs {
                jobs.append(Job(sample: sample, model: model, prompt: prompt, run: run))
            } } }
        }

        // 동시에 concurrency개씩
        var results: [EvalResult] = []
        var index = 0
        while index < jobs.count {
            let batch = jobs[index..<min(index + Self.concurrency, jobs.count)]
            index += batch.count
            await withTaskGroup(of: EvalResult.self) { group in
                for job in batch {
                    group.addTask { await Self.runOne(job) }
                }
                for await result in group { results.append(result) }
            }
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let lines = try results.map { String(decoding: try encoder.encode($0), as: UTF8.self) }
        try (lines.joined(separator: "\n") + "\n").write(
            to: Self.outputDir.appendingPathComponent("results.jsonl"), atomically: true, encoding: .utf8
        )
        for r in results {
            try r.transcript.write(
                to: runsDir.appendingPathComponent("\(r.sample)__\(r.model)_\(r.prompt)_\(r.run).txt"),
                atomically: true, encoding: .utf8
            )
        }
    }

    @MainActor
    static func runOne(_ job: Job) async -> EvalResult {
        var result = EvalResult(sample: job.sample.id, model: job.model, prompt: job.prompt, run: job.run)
        result.tone = tone.rawValue
        var lastRaw = TextBox()
        do {
            let container = try ModelContainer(
                for: DayEntry.self, Block.self, Trip.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            )
            let entry = job.sample.makeEntry(in: container.mainContext)
            let before = Snapshot(entry: entry)

            var parser = ClaudeDayParser(auth: .apiKey(Secrets.anthropicAPIKey ?? ""))
            parser.model = job.model == "haiku" ? ClaudeDayParser.haiku : ClaudeDayParser.sonnet
            parser.instructions = job.prompt == "v2" ? EvalPrompts.v2 : job.prompt == "v1alpha" ? EvalPrompts.v1alpha : DayContext.instructions
            let rawBox = TextBox(), usageBox = TextBox()
            lastRaw = rawBox
            parser.onRawResponse = { rawBox.value = $0 }
            parser.onUsage = { usageBox.value = $0 }
            // 속도 실험 설정: medium = 추론 강도 medium, compact = 한 줄 형식
            parser.effort = job.model.contains("medium") || job.model.contains("Medium") ? .medium : nil

            let context = DayContext.make(date: entry.date, entry: entry, newInput: job.sample.input, photos: [], tone: tone)
            let started = Date.now
            let patch: DayPatch
            if job.model == "ondevice" {
                patch = try await withTimeout(.seconds(60)) {
                    try await AppleDayParser(instructions: DayContext.instructions).parse(prompt: context.prompt)
                }
            } else if job.model == "ondeviceCompact" {
                patch = try await AppleCompactParser().parse(context)
            } else if job.model.hasPrefix("compact") {
                var compact = CompactClaudeParser(auth: .apiKey(Secrets.anthropicAPIKey ?? ""), effort: parser.effort)
                compact.onRawResponse = { rawBox.value = $0 }
                compact.onUsage = { usageBox.value = $0 }
                patch = try await compact.parse(context)
            } else {
                patch = try await parser.parse(context)
            }
            result.seconds = Date.now.timeIntervalSince(started)
            result.notADay = patch.notADay
            DayComposer.apply(patch, to: entry, context: context, resolver: SamplePlaceResolver())

            let raw = rawBox.value, usage = usageBox.value
            let tokens = usage.matches(of: /totalTokenCount: (\d+)/).compactMap { Int($0.output.1) }
            result.inputTokens = tokens.first ?? 0
            result.outputTokens = tokens.dropFirst().first ?? 0

            let grade = EvalGrader.grade(sample: job.sample, before: before, entry: entry)
            result.passed = grade.passed
            result.total = grade.total
            result.failures = grade.failures
            result.summary = entry.summary ?? ""
            result.mood = entry.mood?.emoji ?? ""
            result.transcript = (["# \(job.sample.id) · \(job.model) · \(job.prompt) · \(tone.rawValue) · run \(job.run)",
                                  "요약 \(result.summary)",
                                  "기분 \(result.mood)  음악 \(entry.song?.displayText ?? "-")  날씨 \(entry.weather?.condition.label ?? "-")",
                                  "실패 \(grade.failures.joined(separator: " / "))",
                                  "── 블록"]
                                 + entry.orderedBlocks.enumerated().map { DayContext.line(id: "\($0.offset + 1)", block: $0.element) }
                                 + ["── 사용량 (캐시 확인용)", usage, "── RAW", raw]).joined(separator: "\n")
        } catch {
            result.error = String(describing: error)
            result.transcript = "실패: \(error)\n── 마지막 RAW\n\(lastRaw.value)"
        }
        return result
    }
}

struct EvalResult: Codable, Sendable {
    var sample: String
    var model: String
    var prompt: String
    var run: Int
    var passed = 0
    var total = 0
    var failures: [String] = []
    var seconds: Double = 0
    var inputTokens = 0
    var outputTokens = 0
    var summary = ""
    var mood = ""
    var tone = ""
    /// 하루 이야기가 아니라고 답했는지 (실제 기록 샘플이면 잘못 걸러진 것)
    var notADay = false
    var error: String?
    var transcript = ""

    init(sample: String, model: String, prompt: String, run: Int) {
        self.sample = sample; self.model = model; self.prompt = prompt; self.run = run
    }

    enum CodingKeys: String, CodingKey {
        case sample, model, prompt, run, passed, total, failures, seconds, inputTokens, outputTokens, summary, mood, tone, notADay, error
    }
}

/// @Sendable 콜백에서 값을 받아 두는 상자
final class TextBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = ""
    var value: String {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}
