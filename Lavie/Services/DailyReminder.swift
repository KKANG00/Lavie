//
//  DailyReminder.swift
//  Lavie
//
//  "오늘 하루 남기기" 알림. 온보딩에서 기본으로 켜 두고(시작하기를 누를 때 권한을 묻는다), 설정에서 끄거나 시각을 바꾼다.
//  기기 안 로컬 알림이라 서버 · 계정이 필요 없다.
//  날마다 하나씩 앞으로 7일치를 미리 걸고, 그날 이미 기록했으면 그날 알림은 빼 둔다.
//  앱을 열 때 · 기록을 저장할 때 다시 건다.
//

import Foundation
import SwiftData
import UserNotifications

enum DailyReminder {
    static let enabledKey = "dailyReminderOn"
    /// 알림 시각 (자정부터 분). 기본 밤 9시
    static let minutesKey = "dailyReminderMinutes"
    static let defaultMinutes = 21 * 60
    private static let idPrefix = "dailyReminder-"
    private static let daysAhead = 7

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    static var minutes: Int {
        UserDefaults.standard.object(forKey: minutesKey) as? Int ?? defaultMinutes
    }

    /// 켤 때: 알림 권한을 묻고, 허용되면 건다. 거부되면 false
    @MainActor
    static func enable(in context: ModelContext) async -> Bool {
        let granted = await requestPermission()
        if granted { await reschedule(in: context) }
        return granted
    }

    /// 권한만 묻고 켬 · 끔을 저장한다. 알림은 하루 화면이 열릴 때 건다 (온보딩: 저장소가 아직 안 열렸다)
    static func requestPermission() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        UserDefaults.standard.set(granted, forKey: enabledKey)
        return granted
    }

    static func disable() async {
        UserDefaults.standard.set(false, forKey: enabledKey)
        await removeAll()
    }

    /// 앞으로 7일치 알림을 다시 건다 (꺼져 있으면 모두 뺀다)
    @MainActor
    static func reschedule(in context: ModelContext, now: Date = .now) async {
        await removeAll()
        guard isEnabled else { return }
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        let recorded = Set(((try? context.fetch(FetchDescriptor<DayEntry>())) ?? [])
            .filter { !$0.blocks.isEmpty || $0.pendingInput != nil }
            .map(\.date))
        for date in fireDates(now: now, minutes: minutes, recordedDays: recorded) {
            let content = UNMutableNotificationContent()
            content.title = "오늘 하루, 남겨 볼까요?"
            content.body = "한 줄이어도 괜찮아요."
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let request = UNNotificationRequest(
                identifier: idPrefix + OrganizeUsage.dayKey(date),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            )
            try? await center.add(request)
        }
    }

    /// 울릴 시각들: 오늘부터 7일, 이미 지난 시각 · 기록한 날은 뺀다
    static func fireDates(now: Date, minutes: Int, recordedDays: Set<Date>) -> [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        return (0..<daysAhead).compactMap { offset -> Date? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  !recordedDays.contains(day),
                  let fire = calendar.date(byAdding: .minute, value: minutes, to: day),
                  fire > now
            else { return nil }
            return fire
        }
    }

    private static func removeAll() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}
