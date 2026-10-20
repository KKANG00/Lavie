//
//  AppleModelProbeTests.swift
//  LavieTests
//
//  Apple Foundation Models(온디바이스 · PCC) 사용 가능 여부 확인용.
//  TEST_RUNNER_LAVIE_PROBE=1 일 때만 돈다.
//

import Foundation
import FoundationModels
import Testing
@testable import Lavie

@Suite(.enabled(if: ProcessInfo.processInfo.environment["LAVIE_PROBE"] == "1"))
struct AppleModelProbeTests {
    @Test func onDeviceAvailability() {
        let model = SystemLanguageModel.default
        probeLog("── 온디바이스 availability:", String(describing: model.availability))
        probeLog("── 지원 언어 ko 포함:", model.supportedLanguages.contains { $0.languageCode?.identifier == "ko" })
    }
}

/// Apple Foundation Models(온디바이스. 나중에 PCC도 같은 모양)로 DayPatch를 받는 비교용 파서
nonisolated struct AppleDayParser: DayParser {
    var instructions: String = DayContext.instructions

    @concurrent func parse(prompt: String) async throws -> DayPatch {
        let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: instructions)
        let response = try await session.respond(to: prompt, generating: DayPatch.self)
        return response.content
    }
}

import AVFoundation
import Speech

/// 한국어 받아쓰기 확인: Mac `say -v Yuna`로 만든 음성 파일을 SpeechTranscriber에 넣는다
@Suite(.enabled(if: ProcessInfo.processInfo.environment["LAVIE_PROBE"] == "1"))
struct SpeechProbeTests {
    @Test func localeSupport() async {
        let ko = Locale(identifier: "ko-KR")
        probeLog("── SpeechTranscriber 지원 언어 수:", await SpeechTranscriber.supportedLocales.count,
                 "ko:", String(describing: await SpeechTranscriber.supportedLocale(equivalentTo: ko)))
        probeLog("── DictationTranscriber 지원 언어 수:", await DictationTranscriber.supportedLocales.count,
                 "ko:", String(describing: await DictationTranscriber.supportedLocale(equivalentTo: ko)))
        let legacy = SFSpeechRecognizer(locale: ko)
        probeLog("── SFSpeechRecognizer ko:", legacy != nil, "available:", legacy?.isAvailable ?? false,
                 "onDevice:", legacy?.supportsOnDeviceRecognition ?? false)
    }

    @Test func transcribeKoreanFile() async throws {
        let url = URL(fileURLWithPath: "/tmp/claude-501/audio/sample.wav")
        // 앱과 같은 선택 로직 (SpeechTranscriber → DictationTranscriber)
        guard let (module, results) = await SpeechRecorder.makeTranscriber() else {
            probeLog("── 받아쓰기: ko-KR 미지원"); return
        }
        probeLog("── 받아쓰기 모듈:", String(describing: type(of: module)))
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            probeLog("── 받아쓰기: 모델 내려받는 중")
            try await request.downloadAndInstall()
        }
        let started = Date.now
        let analyzer = SpeechAnalyzer(modules: [module])
        let format = try #require(await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]))
        probeLog("── 인식기 형식:", format.description)
        let collect = Task {
            var text = ""
            for try await piece in results where piece.isFinal {
                text += piece.text
            }
            return text
        }
        // 앱과 같은 경로: 파일을 버퍼로 읽어 AudioFeeder로 변환해 넣는다
        let file = try AVAudioFile(forReading: url)
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        let feeder = AudioFeeder(from: file.processingFormat, to: format, continuation: continuation) { _ in }
        try await analyzer.start(inputSequence: stream)
        while file.framePosition < file.length {
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096))
            try file.read(into: buffer)
            feeder.feed(buffer)
        }
        feeder.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        let text = try await collect.value
        probeLog("── 받아쓰기 (\(String(format: "%.1f", Date.now.timeIntervalSince(started)))초):", text)
        #expect(text.contains("헬스장") || text.contains("기름"))
    }
}

@Suite(.enabled(if: ProcessInfo.processInfo.environment["LAVIE_PROBE"] == "1"))
struct LegacySpeechProbeTests {
    /// 대체 경로(SFSpeechRecognizer, 기기 내) 한국어 받아쓰기 확인
    @Test func transcribeKoreanFileLegacy() async throws {
        let recognizer = try #require(SFSpeechRecognizer(locale: Locale(identifier: "ko-KR")))
        let request = SFSpeechURLRecognitionRequest(url: URL(fileURLWithPath: "/tmp/claude-501/audio/sample.wav"))
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request.addsPunctuation = true
        let started = Date.now
        let text: String = try await withCheckedThrowingContinuation { continuation in
            var done = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !done else { return }
                if let result, result.isFinal {
                    done = true
                    continuation.resume(returning: result.bestTranscription.formattedString)
                } else if let error {
                    done = true
                    continuation.resume(throwing: error)
                }
            }
        }
        probeLog("── 대체 경로 받아쓰기 (\(String(format: "%.1f", Date.now.timeIntervalSince(started)))초, 기기 내 \(request.requiresOnDeviceRecognition)):", text)
        #expect(text.contains("헬스장") || text.contains("냉면"))
    }
}

import CoreLocation

/// WeatherKit 동작 확인 (시뮬레이터에서도 새 팀 · 앱 ID 설정이 맞으면 응답한다)
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["LAVIE_PROBE"] == "1"))
struct WeatherProbeTests {
    @Test func fetchSeoulWeather() async throws {
        let seoul = CLLocation(latitude: 37.5446, longitude: 127.0592)
        for date in [Date.now.startOfDay.adding(days: -7), Date.now.startOfDay] {
            do {
                let weather = try await WeatherFill.fetch(date: date, location: seoul)
                probeLog("── 날씨", date.koString("M/d"), weather.condition.label, weather.tempHigh ?? -99, weather.tempLow ?? -99, weather.locationName ?? "-")
            } catch {
                probeLog("── 날씨 실패", date.koString("M/d"), String(describing: error))
                throw error
            }
        }
    }
}
