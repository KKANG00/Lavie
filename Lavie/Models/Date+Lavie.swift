//
//  Date+Lavie.swift
//  Lavie
//

import Foundation

extension Date {
    var startOfDay: Date {
        Calendar.current.startOfDay(for: self)
    }

    func adding(days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: self)!
    }

    var isToday: Bool {
        Calendar.current.isDateInToday(self)
    }

    /// 하루 중 분(0~1439)
    var minutesOfDay: Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: self)
        return c.hour! * 60 + c.minute!
    }

    /// 한국어 고정 포맷. 예: "M월 d일 EEEE"
    func koString(_ format: String) -> String {
        let formatter = DateFormatter.lavie
        formatter.dateFormat = format
        return formatter.string(from: self)
    }
}

private extension DateFormatter {
    static let lavie: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        return f
    }()
}
