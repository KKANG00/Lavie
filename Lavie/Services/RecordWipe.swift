//
//  RecordWipe.swift
//  Lavie
//
//  설정 › 모든 기록 지우기. 하루 기록 · 블록 · 여행을 모두 지운다.
//  한 개씩 지워야 iCloud(CloudKit)에도 지운 게 그대로 올라간다 (한꺼번에 지우기는 동기화에 안 실릴 수 있다)
//

import SwiftData

enum RecordWipe {
    static func deleteAll(in context: ModelContext) {
        for block in (try? context.fetch(FetchDescriptor<Block>())) ?? [] { context.delete(block) }
        for day in (try? context.fetch(FetchDescriptor<DayEntry>())) ?? [] { context.delete(day) }
        for trip in (try? context.fetch(FetchDescriptor<Trip>())) ?? [] { context.delete(trip) }
        try? context.save()
    }
}
