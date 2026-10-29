//
//  DayOrganizer.swift
//  Lavie
//
//  기록 정리를 화면과 분리해 백그라운드에서 돌린다.
//  원문을 먼저 저장하고 기록 화면은 바로 닫는다. 하루 보기에는 "정리하고 있어요" 배너가 보이고,
//  결과가 오면 블록이 채워진다. 실패하면 원문이 남아 "다시 시도"할 수 있다.
//  하루 정리에 동의하지 않았으면 원문만 저장하고 아무것도 보내지 않는다(OrganizeConsent).
//  오프라인이면 보내지 않고 원문만 두었다가, 연결되면(앱 실행 · 복귀 포함) 알아서 정리한다.
//  진짜 실패(OrganizeFailure)는 비용이 반복되지 않게 자동으로 다시 하지 않는다.
//  정리할 내용이 없는 글(InputCheck)은 보내지 않고 바로 입력 문제로 둔다.
//  오늘 정리 횟수를 다 썼으면(OrganizeQuota) 원문만 두었다가, 다음 날 실행 · 복귀 때 오래된 것부터 상한까지 정리한다.
//

import Foundation
import SwiftData

@MainActor
@Observable
final class DayOrganizer {
    static let shared = DayOrganizer()

    /// 지금 정리 중인 날짜(0시)
    private(set) var running: Set<Date> = []
    /// 정리를 시작한 시각 (오래 걸리면 하루 보기 안내 문구가 바뀐다)
    private(set) var startedAt: [Date: Date] = [:]
    /// 다시 연결돼서 알아서 정리하는 날짜
    private(set) var resumed: Set<Date> = []
    /// 정리 횟수가 다시 생겨 미뤄 둔 글을 정리하는 날짜
    private(set) var resumedFromQuota: Set<Date> = []
    /// 잠깐 띄울 알림 ("연결돼서 하루를 정리했어요")
    var toast: String?

    private let network: NetworkMonitor
    private let makeParser: () -> DayParser
    /// 정리할 때 그날 사진 · 장소 위치 찾기를 쓸지 (테스트에서는 끈다)
    private let usesPhotos: Bool
    private let quota: OrganizeQuota

    init(network: NetworkMonitor = .shared, makeParser: @escaping () -> DayParser = DayParsers.make, usesPhotos: Bool = true, quota: OrganizeQuota = .shared) {
        self.network = network
        self.makeParser = makeParser
        self.usesPhotos = usesPhotos
        self.quota = quota
    }

    func isRunning(_ entry: DayEntry) -> Bool {
        running.contains(entry.date)
    }

    /// 이 날 정리를 시작한 시각. 정리 중이 아니면 nil
    func startTime(of entry: DayEntry) -> Date? {
        startedAt[entry.date]
    }

    func isResumed(_ entry: DayEntry) -> Bool {
        resumed.contains(entry.date)
    }

    /// 새 입력: 원문을 저장하고 정리를 시작한다.
    /// 아직 정리하지 않은 원문(동의 전 · 실패 · 오프라인)이 있으면 이어 붙여 함께 정리한다
    func organize(_ entry: DayEntry, text: String, kind: InputKind, audioDuration: TimeInterval?) {
        entry.inputs.append(RawInput(createdAt: .now, kind: kind, text: text, audioDuration: audioDuration))
        let combined = [entry.pendingInput, text].compactMap { $0 }.joined(separator: "\n")
        start(entry, text: combined)
    }

    /// 다시 작성하기: 정리 못 한 원문을 새로 쓴 글로 바꿔 정리한다
    func rewrite(_ entry: DayEntry, text: String, kind: InputKind, audioDuration: TimeInterval?) {
        entry.inputs.append(RawInput(createdAt: .now, kind: kind, text: text, audioDuration: audioDuration))
        start(entry, text: text)
    }

    /// 정리 못 한 글 버리기 (실패 · 연결 대기 · 횟수 대기 카드의 삭제). 정리 중이면 하지 않는다.
    /// 버린 글은 원문 기록(inputs)에서도 뺀다: 뒤에서부터 정리 못 한 글에 들어 있는 것만
    func discard(_ entry: DayEntry) {
        guard let pending = entry.pendingInput, !isRunning(entry) else { return }
        while let last = entry.inputs.last, pending.contains(last.text) {
            entry.inputs.removeLast()
        }
        clearPending(entry)
        forgetResume(entry)
        entry.touch()
    }

    /// 실패했거나 앱이 꺼져 멈춘 정리를 다시 시도한다
    func retry(_ entry: DayEntry) {
        guard let text = entry.pendingInput, !isRunning(entry) else { return }
        run(entry, text: text)
    }

    /// 연결됐을 때 · 앱 실행 · 복귀: 오프라인 · 횟수 상한으로 미뤄 둔 날만 알아서 정리한다 (실패한 날은 건드리지 않는다).
    /// 오래 기다린 글부터, 오늘 남은 횟수까지만. 남은 글은 다시 기다린다
    func resumeWaiting(in context: ModelContext) {
        guard network.isOnline, OrganizeConsent.isAccepted else { return }
        let waiting = (try? context.fetch(FetchDescriptor<DayEntry>(predicate: #Predicate {
            $0.pendingInput != nil && ($0.awaitingConnection == true || $0.awaitingQuota == true)
        }))) ?? []
        for entry in Self.oldestFirst(waiting) where !isRunning(entry) {
            if entry.awaitingQuota == true {
                // 아직 상한이면 그대로 둔다 (다시 저장하지 않게)
                guard !quota.isCapped(inFlight: running.count) else { continue }
                resumedFromQuota.insert(entry.date)
            } else {
                resumed.insert(entry.date)
            }
            retry(entry)
        }
    }

    /// 기다리기 시작한 순서 (마지막 원문을 쓴 시각 → 날짜)
    static func oldestFirst(_ entries: [DayEntry]) -> [DayEntry] {
        entries.sorted {
            let a = $0.inputs.map(\.createdAt).max() ?? $0.date
            let b = $1.inputs.map(\.createdAt).max() ?? $1.date
            return a != b ? a < b : $0.date < $1.date
        }
    }

    private func start(_ entry: DayEntry, text: String) {
        guard OrganizeConsent.isAccepted else {
            // 동의 전: 원문만 남긴다. 하루 보기에 그대로 보이고, 동의하면 retry로 정리한다
            entry.pendingInput = text
            entry.organizeError = nil
            entry.organizeFailure = nil
            entry.awaitingConnection = nil
            entry.awaitingQuota = nil
            entry.touch()
            return
        }
        run(entry, text: text)
    }

    private func clearPending(_ entry: DayEntry) {
        entry.pendingInput = nil
        entry.organizeError = nil
        entry.organizeFailure = nil
        entry.awaitingConnection = nil
        entry.awaitingQuota = nil
    }

    private func run(_ entry: DayEntry, text: String) {
        // 동의 없이는 보내지 않는다 (모든 정리 경로가 여기를 지난다)
        guard OrganizeConsent.isAccepted else {
            forgetResume(entry)
            return
        }
        entry.pendingInput = text
        entry.organizeError = nil
        entry.organizeFailure = nil
        // 정리할 내용이 없는 글: 보내지 않는다 (연결과 상관없이 바로 알린다)
        guard InputCheck.hasContent(text) else {
            entry.organizeFailure = OrganizeFailure.unreadable.rawValue
            entry.organizeError = "정리할 내용을 찾지 못했어요."
            entry.awaitingConnection = nil
            entry.awaitingQuota = nil
            forgetResume(entry)
            entry.touch()
            return
        }
        // 오늘 정리 횟수를 다 씀: 보내지 않고 다음 날을 기다린다 (지금 정리 중인 것도 곧 센다)
        guard !quota.isCapped(inFlight: running.count) else {
            entry.awaitingQuota = true
            entry.awaitingConnection = nil
            forgetResume(entry)
            entry.touch()
            return
        }
        entry.awaitingQuota = nil
        // 오프라인: 보내지 않고 연결을 기다린다
        guard network.isOnline else {
            entry.awaitingConnection = true
            forgetResume(entry)
            entry.touch()
            return
        }
        entry.awaitingConnection = nil
        entry.touch()
        running.insert(entry.date)
        startedAt[entry.date] = .now

        Task {
            defer {
                running.remove(entry.date)
                startedAt[entry.date] = nil
                forgetResume(entry)
            }
            do {
                #if DEBUG
                if let forced = OrganizeFailure.forcedError {
                    try await Task.sleep(for: .seconds(1))
                    throw forced
                }
                // 시뮬레이터 확인용: -LVSlowOrganize N → N초 늦게 정리한다 (오래 걸릴 때 안내 문구 확인)
                let slow = UserDefaults.standard.double(forKey: "LVSlowOrganize")
                if slow > 0 { try await Task.sleep(for: .seconds(slow)) }
                #endif
                // 그날 사진: 처음이면 여기서 권한을 묻는다. 시각 · 대략 위치만 정리에 쓰고, 정리 후 블록에 붙인다
                if usesPhotos, PhotoLibrary.access == .notDetermined { _ = await PhotoLibrary.requestAccess() }
                let dayPhotos = usesPhotos ? PhotoLibrary.dayPhotos(for: entry.date) : []
                let context = DayContext.make(date: entry.date, entry: entry, newInput: text, photos: dayPhotos, tone: .current)
                let patch = try await makeParser().parse(context)
                if patch.notADay { throw DayParserError.notADay }
                DayComposer.apply(patch, to: entry, context: context, resolver: NamePlaceResolver())
                PhotoMatcher.attach(dayPhotos, to: entry.blocks)
                clearPending(entry)
                entry.touch()
                // 결과가 붙은 정리만 센다 (안에서 다시 시도한 건 한 번)
                quota.recordSuccess()
                if resumed.contains(entry.date) { toast = "연결돼서 하루를 정리했어요" }
                else if resumedFromQuota.contains(entry.date) { toast = "미뤄 둔 기록을 정리했어요" }
                else if let hint = Self.richerHint(filledSlots: Set(entry.blocks.map(\.slot)).count) { toast = hint }
                if usesPhotos {
                    // 장소 좌표: 블록 사진 위치 → 지도 검색 후보. 정리 중 표시를 붙잡지 않게 따로 돈다
                    Task { await PlaceLocator.shared.fill([entry], dayPhotos: dayPhotos) }
                    await PhotoLibrary.fillThumbnails(in: entry.blocks)
                }
            } catch {
                // 긴 글을 Claude가 읽고 "하루 기록이 아님"이라 답한 건 한 번으로 센다 (짧은 글은 비용이 적어 세지 않는다)
                if case DayParserError.notADay = error, OrganizeQuota.countsNotADay(text) {
                    quota.recordSuccess()
                }
                switch OrganizeFailure.classify(error, isOnline: network.isOnline) {
                case .offline:
                    // 연결이 끊겨 못 한 건 실패로 보지 않는다
                    OrganizeLog.failed(cause: "offline", error)
                    entry.awaitingConnection = true
                case .failed(let cause):
                    OrganizeLog.failed(cause: cause.rawValue, error)
                    entry.organizeFailure = cause.rawValue
                    entry.organizeError = error.localizedDescription
                }
                entry.touch()
            }
        }
    }

    static let richerHintText = "더 많이 들려주시면 하루 기록이 더 풍부해져요"
    private static let richerHintKey = "richerHintDay"

    /// 정리가 끝났는데 칸이 2개 이하로만 찼으면 하루 한 번만 살짝 권한다
    static func richerHint(filledSlots: Int, now: Date = .now, defaults: UserDefaults = .standard) -> String? {
        guard filledSlots <= 2 else { return nil }
        let today = OrganizeUsage.dayKey(now)
        guard defaults.string(forKey: richerHintKey) != today else { return nil }
        defaults.set(today, forKey: richerHintKey)
        return richerHintText
    }

    private func forgetResume(_ entry: DayEntry) {
        resumed.remove(entry.date)
        resumedFromQuota.remove(entry.date)
    }
}
