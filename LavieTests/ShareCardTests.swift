//
//  ShareCardTests.swift
//  LavieTests
//
//  공유 카드: 요약은 그대로 · A는 사진 3장까지 · C는 시간대별 사진만(글 없음) · 원문 빼기. 내용은 모두 지어낸 것
//

import Foundation
import SwiftData
import Testing
import UIKit
@testable import Lavie

@MainActor
struct ShareCardTests {
    private func makeDay() throws -> (ModelContext, DayEntry) {
        let container = try ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let day = DayEntry(date: .now)
        context.insert(day)
        day.summary = "아침 산책, 저녁엔 하린과 국수."
        day.inputs = [RawInput(createdAt: .now, kind: .text, text: "원문: 하린이랑 국수 먹음", audioDuration: nil)]
        day.blocks.append(Block(slot: .morning, approxMinutes: 8 * 60, text: "동네 산책"))
        day.blocks.append(Block(slot: .dinner, approxMinutes: 19 * 60, text: "하린과 잔치국수", people: [Person(name: "하린")]))
        return (context, day)
    }

    private func photo(_ slot: Slot) -> ShareCardContent.SlotPhoto {
        .init(slot: slot, image: UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in })
    }

    @Test func summaryKeepsNames() throws {
        let (_, day) = try makeDay()
        let content = ShareCardContent.make(entry: day, options: ShareOptions(template: .a), artwork: nil)
        #expect(content.summary == "아침 산책, 저녁엔 하린과 국수.")
    }

    @Test func templateCHasPhotosPerSlotOnly() throws {
        let (_, day) = try makeDay()
        let photos = [photo(.morning), photo(.dinner), photo(.dinner), photo(.dinner), photo(.dinner)]
        let content = ShareCardContent.make(entry: day, options: ShareOptions(template: .c), artwork: nil, photos: photos)
        #expect(content.slots.count == Slot.allCases.count)
        #expect(content.slots.first { $0.slot == .morning }?.photos.count == 1)
        #expect(content.slots.first { $0.slot == .dinner }?.photos.count == ShareCardRenderer.maxPhotosPerSlot)
        #expect(content.slots.first { $0.slot == .lunch }?.photos.isEmpty == true)
        #expect(content.photos.isEmpty, "C는 따로 사진 줄을 두지 않는다")
    }

    @Test func templateAPhotosAndToggles() throws {
        let (_, day) = try makeDay()
        day.song = Song(title: "지어낸 노래", artist: nil, source: .user)
        var options = ShareOptions(template: .a)
        options.showsSong = false
        let photos = (0..<5).map { _ in photo(.lunch) }
        var content = ShareCardContent.make(entry: day, options: options, artwork: nil, photos: photos)
        #expect(content.song == nil)
        #expect(content.slots.isEmpty, "A에는 시간대가 없다")
        #expect(content.photos.count == ShareCardRenderer.maxPhotos)
        options.showsPhotos = false
        content = ShareCardContent.make(entry: day, options: options, artwork: nil, photos: photos)
        #expect(content.photos.isEmpty)
        // 원문은 어디에도 들어가지 않는다
        #expect(!(content.summary ?? "").contains("원문"))
    }
}
