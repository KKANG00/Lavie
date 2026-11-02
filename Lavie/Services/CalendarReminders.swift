//
//  CalendarReminders.swift
//  Lavie
//
//  기록할 때 그날 캘린더 일정을 리마인드로 보여준다(PRD §4.1.1).
//  일정은 AI에 자동으로 넘기지 않는다. 사용자가 칩을 탭해야 기록 내용에 들어간다.
//  장소 · 좌표는 쓰지 않는다.
//

import EventKit
import Foundation

struct CalendarReminder: Identifiable, Hashable {
    let id: String
    let title: String
    /// 종일 일정이면 nil
    let start: Date?

    var timeText: String? {
        start?.koString("HH:mm")
    }

    /// 기록 내용에 넣을 문장. 예: "18:00 엄마랑 데이트"
    var insertText: String {
        [timeText, title].compactMap { $0 }.joined(separator: " ")
    }
}

@MainActor
@Observable
final class CalendarReminders {
    enum Access { case notDetermined, granted, denied }

    private let store = EKEventStore()
    private(set) var access: Access = .notDetermined
    private(set) var reminders: [CalendarReminder] = []

    init() {
        access = Self.currentAccess()
    }

    static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestAccess() async {
        let granted = (try? await store.requestFullAccessToEvents()) ?? false
        access = granted ? .granted : .denied
        NotificationCenter.default.post(name: .permissionsChanged, object: nil)
    }

    /// 그 날짜의 일정. 종일 일정 먼저, 그다음 시작 시간 순
    func load(for date: Date) {
        #if DEBUG
        // 시뮬레이터 확인용: -LVFakeEvents YES → 종일 2개 + 시간 일정 2개 (권한 없이)
        if UserDefaults.standard.bool(forKey: "LVFakeEvents") {
            access = .granted
            let at = { (h: Int) in date.startOfDay.addingTimeInterval(TimeInterval(h * 3600)) }
            reminders = [
                CalendarReminder(id: "f1", title: "친구 생일", start: nil),
                CalendarReminder(id: "f2", title: "연차", start: nil),
                CalendarReminder(id: "f3", title: "치과", start: at(10)),
                CalendarReminder(id: "f4", title: "저녁 약속", start: at(19)),
            ]
            return
        }
        #endif
        // 다른 쪽 · 설정 앱에서 바뀌었을 수 있어서 불러올 때마다 다시 읽는다
        access = Self.currentAccess()
        guard access == .granted else { reminders = []; return }
        let start = date.startOfDay
        let predicate = store.predicateForEvents(withStart: start, end: start.adding(days: 1), calendars: nil)
        reminders = store.events(matching: predicate)
            .filter { $0.title?.isEmpty == false }
            .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
            .map { event in
                CalendarReminder(
                    id: event.eventIdentifier ?? UUID().uuidString,
                    title: event.title,
                    start: event.isAllDay ? nil : event.startDate
                )
            }
    }
}
