//
//  DayOrganizer.swift
//  Lavie
//
//  기록 정리를 화면과 분리해 백그라운드에서 돌린다.
//  원문을 먼저 저장하고 기록 화면은 바로 닫는다. 하루 보기에는 "정리하고 있어요" 배너가 보이고,
//  결과가 오면 블록이 채워진다. 실패하면 원문이 남아 "다시 시도"할 수 있다.
//

import Foundation

@MainActor
@Observable
final class DayOrganizer {
    static let shared = DayOrganizer()

    /// 지금 정리 중인 날짜(0시)
    private(set) var running: Set<Date> = []

    func isRunning(_ entry: DayEntry) -> Bool {
        running.contains(entry.date)
    }

    /// 새 입력: 원문을 저장하고 정리를 시작한다
    func organize(_ entry: DayEntry, text: String, kind: InputKind, audioDuration: TimeInterval?) {
        entry.inputs.append(RawInput(createdAt: .now, kind: kind, text: text, audioDuration: audioDuration))
        run(entry, text: text)
    }

    /// 실패했거나 앱이 꺼져 멈춘 정리를 다시 시도한다
    func retry(_ entry: DayEntry) {
        guard let text = entry.pendingInput, !isRunning(entry) else { return }
        run(entry, text: text)
    }

    private func run(_ entry: DayEntry, text: String) {
        entry.pendingInput = text
        entry.organizeError = nil
        entry.touch()
        running.insert(entry.date)

        Task {
            defer { running.remove(entry.date) }
            do {
                // 그날 사진: 처음이면 여기서 권한을 묻는다. 시각 · 대략 위치만 정리에 쓰고, 정리 후 블록에 붙인다
                if PhotoLibrary.access == .notDetermined { _ = await PhotoLibrary.requestAccess() }
                let dayPhotos = PhotoLibrary.dayPhotos(for: entry.date)
                let context = DayContext.make(date: entry.date, entry: entry, newInput: text, photos: dayPhotos)
                let patch = try await DayParsers.make().parse(context)
                DayComposer.apply(patch, to: entry, context: context, resolver: SamplePlaceResolver())
                PhotoMatcher.attach(dayPhotos, to: entry.blocks)
                entry.pendingInput = nil
                entry.touch()
                await PhotoLibrary.fillThumbnails(in: entry.blocks)
            } catch {
                entry.organizeError = error.localizedDescription
                entry.touch()
            }
        }
    }
}
