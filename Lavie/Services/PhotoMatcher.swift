//
//  PhotoMatcher.swift
//  Lavie
//
//  그날 사진을 블록에 자동으로 붙인다 (PRD §4.5).
//  - 블록 시각이 있으면 가장 가까운 블록(±90분)
//  - 시각이 없으면 사진 시각의 시간대와 같은 시간대의 블록
//  - 블록마다 최대 2장, 이미 붙은 사진은 건너뛴다
//

import Foundation

enum PhotoMatcher {
    static let maxPerBlock = 2
    static let maxGapMinutes = 90

    /// 붙인 사진 수를 돌려준다
    @discardableResult
    static func attach(_ photos: [PhotoRef], to blocks: [Block]) -> Int {
        let attached = Set(blocks.flatMap(\.photos).map(\.localIdentifier))
        var count = 0
        for photo in photos.sorted(by: { $0.takenAt < $1.takenAt }) where !attached.contains(photo.localIdentifier) {
            guard let block = bestBlock(for: photo, in: blocks) else { continue }
            block.photos.append(photo)
            count += 1
        }
        return count
    }

    static func bestBlock(for photo: PhotoRef, in blocks: [Block]) -> Block? {
        let minutes = photo.takenAt.minutesOfDay
        let open = blocks.filter { $0.photos.count < maxPerBlock }

        // 1) 시각이 있는 블록 중 가장 가까운 것
        let timed = open.compactMap { block in block.approxMinutes.map { (block, abs($0 - minutes)) } }
        if let nearest = timed.min(by: { $0.1 < $1.1 }), nearest.1 <= maxGapMinutes {
            return nearest.0
        }
        // 2) 같은 시간대 블록 (식사 시간대면 식사 블록 우선)
        let slot = Slot.from(minutes: minutes)
        let sameSlot = open.filter { $0.slot == slot }.sorted { $0.order < $1.order }
        return sameSlot.first { $0.kind == slot.defaultKind } ?? sameSlot.first
    }
}
