//
//  SpeechRecorder.swift
//  Lavie
//
//  실시간 받아쓰기. SpeechAnalyzer + SpeechTranscriber(기기 내 인식, ko-KR).
//  SpeechTranscriber가 한국어를 지원하지 않으면 DictationTranscriber, 그것도 안 되면 SFSpeechRecognizer(기기 내)로 대체한다
//  (실측 2026-10-17: 시뮬레이터는 SpeechTranscriber 지원 언어 0개, DictationTranscriber는 ko-KR 지원).
//  처음 한 번 한국어 인식 모델을 내려받는다. 오디오는 저장하지 않는다.
//

import AVFoundation
import Foundation
import Speech

@MainActor
@Observable
final class SpeechRecorder {
    enum Phase: Equatable {
        case idle
        case preparing(String)
        case recording
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    /// 확정된 문장
    private(set) var finalizedText = ""
    /// 아직 바뀔 수 있는 문장 (말하는 중)
    private(set) var volatileText = ""
    /// 0~1 입력 레벨 (파형 표시용)
    private(set) var level: Float = 0

    var text: String { finalizedText + volatileText }
    var isRecording: Bool { phase == .recording }

    private let engine = AVAudioEngine()
    private var analyzer: SpeechAnalyzer?
    private var feeder: AudioFeeder?
    private var resultsTask: Task<Void, Never>?
    private var legacyRequest: SFSpeechAudioBufferRecognitionRequest?
    private var legacyTask: SFSpeechRecognitionTask?
    private var legacyFinished = false

    static let locale = Locale(identifier: "ko-KR")

    func start() async {
        guard phase == .idle || phase.isFailure else { return }
        finalizedText = ""
        volatileText = ""

        guard await AVAudioApplication.requestRecordPermission() else {
            phase = .failed("마이크 권한이 필요해요. 설정 앱에서 허용해 주세요.")
            return
        }
        // 1) SpeechTranscriber · DictationTranscriber  2) 안 되면 기존 SFSpeechRecognizer(기기 내만, 서버 인식은 쓰지 않음)
        if await startAnalyzer() { return }
        await startLegacy()
    }

    /// SpeechAnalyzer 경로. 준비가 안 되면 false (대체 경로로 넘어간다)
    private func startAnalyzer() async -> Bool {
        guard let (module, results) = await Self.makeTranscriber() else { return false }
        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
                phase = .preparing("한국어 음성 인식을 준비하고 있어요…")
                try await request.downloadAndInstall()
            }
            // 실측: 시뮬레이터의 DictationTranscriber는 형식이 nil
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
                phase = .idle
                return false
            }

            let analyzer = SpeechAnalyzer(modules: [module])
            let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
            self.analyzer = analyzer

            resultsTask = Task { [weak self] in
                do {
                    for try await result in results {
                        let piece = result.text
                        guard let self else { return }
                        if result.isFinal {
                            self.finalizedText += piece
                            self.volatileText = ""
                        } else {
                            self.volatileText = piece
                        }
                    }
                } catch {
                    self?.phase = .failed("받아쓰기가 중단됐어요. 다시 시도해 주세요.")
                }
            }
            try await analyzer.start(inputSequence: stream)
            try activateSession()

            let input = engine.inputNode
            let inputFormat = input.outputFormat(forBus: 0)
            // 녹음을 멈추면 feeder를 놓으므로 순환 참조는 그때 끊긴다
            let feeder = AudioFeeder(from: inputFormat, to: format, continuation: continuation) { level in
                Task { @MainActor in self.level = level }
            }
            self.feeder = feeder
            input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { buffer, _ in
                feeder.feed(buffer)
            }
            engine.prepare()
            try engine.start()
            phase = .recording
            return true
        } catch {
            await stop()
            phase = .idle
            return false
        }
    }

    /// 기존 SFSpeechRecognizer 경로 (기기 내 인식이 되면 기기 내로)
    private func startLegacy() async {
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else {
            phase = .failed("음성 인식 권한이 필요해요. 설정 앱에서 허용해 주세요.")
            return
        }
        // 기기 안에서만 받아쓴다. 기기 내 인식을 못 하면 Apple 서버로 보내지 않고 글로 쓰기를 권한다
        guard let recognizer = SFSpeechRecognizer(locale: Self.locale), recognizer.isAvailable,
              recognizer.supportsOnDeviceRecognition else {
            phase = .failed("이 기기에서는 한국어 음성 인식을 쓸 수 없어요. 글로 쓰기를 이용해 주세요.")
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = true
        legacyRequest = request
        legacyFinished = false

        // 콜백마다 지금까지 말한 전체가 온다
        legacyTask = recognizer.recognitionTask(with: request) { result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil && result == nil
            Task { @MainActor in
                if let text { self.volatileText = text }
                if isFinal || failed { self.legacyFinished = true }
            }
        }

        do {
            try activateSession()
            let input = engine.inputNode
            let inputFormat = input.outputFormat(forBus: 0)
            input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { buffer, _ in
                request.append(buffer)
                let level = AudioFeeder.rmsLevel(buffer)
                Task { @MainActor in self.level = level }
            }
            engine.prepare()
            try engine.start()
            phase = .recording
        } catch {
            await stop()
            phase = .failed("음성 인식을 시작하지 못했어요. (\(error.localizedDescription))")
        }
    }

    private func activateSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
    }

    /// 녹음을 멈추고 남은 말까지 확정한다
    func stop() async {
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        feeder?.finish()
        feeder = nil
        try? await analyzer?.finalizeAndFinishThroughEndOfInput()
        analyzer = nil
        await resultsTask?.value
        resultsTask = nil

        if let legacyRequest {
            legacyRequest.endAudio()
            // 마지막 결과를 최대 2초 기다린다
            for _ in 0..<20 where !legacyFinished {
                try? await Task.sleep(for: .milliseconds(100))
            }
            legacyTask?.cancel()
            legacyTask = nil
            self.legacyRequest = nil
        }

        finalizedText += volatileText
        volatileText = ""
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if phase == .recording || phase.isPreparing { phase = .idle }
    }

    typealias Piece = (text: String, isFinal: Bool)

    /// 한국어를 지원하는 받아쓰기 모듈: SpeechTranscriber 우선, 없으면 DictationTranscriber
    static func makeTranscriber() async -> (any SpeechModule, AsyncThrowingStream<Piece, Error>)? {
        if let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Self.locale) {
            let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
            return (transcriber, pieces(transcriber.results) { (String($0.text.characters), $0.isFinal) })
        }
        if let locale = await DictationTranscriber.supportedLocale(equivalentTo: Self.locale) {
            let transcriber = DictationTranscriber(locale: locale, preset: .progressiveLongDictation)
            return (transcriber, pieces(transcriber.results) { (String($0.text.characters), $0.isFinal) })
        }
        return nil
    }

    private static func pieces<S: AsyncSequence & Sendable>(
        _ sequence: S,
        _ transform: @escaping @Sendable (S.Element) -> Piece
    ) -> AsyncThrowingStream<Piece, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await element in sequence { continuation.yield(transform(element)) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func reset() {
        finalizedText = ""
        volatileText = ""
        if phase.isFailure { phase = .idle }
    }
}

private extension SpeechRecorder.Phase {
    var isFailure: Bool { if case .failed = self { true } else { false } }
    var isPreparing: Bool { if case .preparing = self { true } else { false } }
}

/// 오디오 스레드에서 마이크 버퍼를 인식기 형식으로 바꿔 넘긴다
nonisolated final class AudioFeeder: @unchecked Sendable {
    private let converter: AVAudioConverter?
    private let outputFormat: AVAudioFormat
    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private let onLevel: @Sendable (Float) -> Void

    init(from input: AVAudioFormat, to output: AVAudioFormat,
         continuation: AsyncStream<AnalyzerInput>.Continuation,
         onLevel: @escaping @Sendable (Float) -> Void) {
        self.converter = input == output ? nil : AVAudioConverter(from: input, to: output)
        self.outputFormat = output
        self.continuation = continuation
        self.onLevel = onLevel
    }

    func feed(_ buffer: AVAudioPCMBuffer) {
        onLevel(Self.rmsLevel(buffer))
        guard let converter else {
            continuation.yield(AnalyzerInput(buffer: buffer))
            return
        }
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1
        guard let converted = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }
        var consumed = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        if error == nil, converted.frameLength > 0 {
            continuation.yield(AnalyzerInput(buffer: converted))
        }
    }

    func finish() {
        continuation.finish()
    }

    static func rmsLevel(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
        let rms = (sum / Float(buffer.frameLength)).squareRoot()
        return min(1, rms * 12)
    }
}
