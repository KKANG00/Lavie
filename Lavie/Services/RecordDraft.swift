//
//  RecordDraft.swift
//  Lavie
//
//  기록하기 임시저장: 쓰다가(말하다가) 닫을 때 저장해 두고, 그날 기록하기를 다시 열면 채워 연다.
//  날짜마다 하나. 이 기기에만 둔다(iCloud에 올리지 않는다). 정리하거나 버리면 지운다.
//

import Foundation

enum RecordDraft {
    private static func key(_ date: Date) -> String { "recordDraft." + OrganizeUsage.dayKey(date) }

    static func load(for date: Date, defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: key(date)).flatMap { $0.isEmpty ? nil : $0 }
    }

    static func save(_ text: String, for date: Date, defaults: UserDefaults = .standard) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { clear(for: date, defaults: defaults) } else { defaults.set(text, forKey: key(date)) }
    }

    static func clear(for date: Date, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key(date))
    }
}
