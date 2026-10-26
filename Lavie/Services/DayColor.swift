//
//  DayColor.swift
//  Lavie
//
//  그날의 색 (PRD §4.6.1): 사용자 지정 > 앨범아트 대표 색 > (사진, 이후) > 기분 기본 색.
//  모든 색은 글자 대비를 위해 파스텔로 보정해서 저장한다.
//

import SwiftUI
import UIKit

enum DayColor {
    /// 사용자가 고를 수 있는 파스텔 팔레트
    static let palette = [
        "#CFE3F0", "#D4E4E8", "#DCE9D5", "#EDF0C9", "#F2E2B8", "#F3E6C4",
        "#F6D9C9", "#F5DDE6", "#E9DCCB", "#E4DCF2", "#D9D4EC", "#E3E1DA",
    ]

    /// 기분 이모지별 기본 색 (앨범아트 · 사진이 없을 때)
    private static let moodColors: [String: String] = [
        "😊": "#F3E6C4", "😋": "#F2E2B8", "🥰": "#F5DDE6", "😌": "#DCE9D5",
        "🤩": "#E4DCF2", "😴": "#D9D4EC", "😮‍💨": "#E3E1DA", "🥱": "#E3E1DA",
        "😐": "#E3E1DA", "😢": "#CFE3F0", "😡": "#F6D9C9", "🤒": "#D4E4E8",
        "😩": "#E9DCCB", "🙂": "#EDF0C9", "😔": "#D4E4E8",
    ]

    static let neutralHex = "#EFEEEA"

    /// 화면에 쓸 그날의 색
    static func hex(for entry: DayEntry?) -> String {
        guard let entry else { return neutralHex }
        return entry.colorHex ?? entry.mood.flatMap { moodColors[$0.emoji] } ?? neutralHex
    }

    static func color(for entry: DayEntry?) -> Color {
        Color(dayHex: hex(for: entry))
    }

    /// 노래가 있는데 앨범아트 · 그날의 색이 아직 없으면 채운다 (하루 보기 · 모아보기 공통)
    static func fillIfNeeded(_ entry: DayEntry) async {
        guard let song = entry.song else { return }
        if song.artworkURL == nil, song.artworkSearched != true {
            let match = try? await MusicArtwork.search(title: song.title, artist: song.artist)
            guard entry.song?.title == song.title else { return }
            entry.song?.artworkURL = match?.artworkURL
            entry.song?.trackURL = match?.trackURL
            entry.song?.artworkSearched = true
        }
        if entry.colorIsUser != true, entry.colorHex == nil, let url = entry.song?.artworkURL,
           let hex = await extract(from: url), entry.song?.title == song.title {
            entry.setColor(hex, byUser: false)
        }
    }

    /// 앨범아트를 받아 대표 색을 파스텔로 보정해 돌려준다
    nonisolated static func extract(from url: URL) async -> String? {
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data)?.cgImage
        else { return nil }
        return dominantPastel(of: image)
    }

    /// 24×24로 줄여 채도 가중 색상 히스토그램에서 가장 많은 색상을 고른다
    nonisolated static func dominantPastel(of image: CGImage) -> String? {
        let size = 24
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let context = CGContext(
            data: &pixels, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))

        var buckets = [(weight: Double, h: Double, s: Double)](repeating: (0, 0, 0), count: 12)
        var grayWeight = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let color = UIColor(red: CGFloat(pixels[i]) / 255, green: CGFloat(pixels[i + 1]) / 255,
                                blue: CGFloat(pixels[i + 2]) / 255, alpha: 1)
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0
            color.getHue(&h, saturation: &s, brightness: &b, alpha: nil)
            if s < 0.15 || b < 0.15 { grayWeight += 1; continue }
            let index = min(Int(h * 12), 11)
            let w = Double(s * b)
            buckets[index].weight += w
            buckets[index].h += Double(h) * w
            buckets[index].s += Double(s) * w
        }
        guard let best = buckets.max(by: { $0.weight < $1.weight }), best.weight > grayWeight * 0.05 else {
            return neutralHex // 흑백에 가까운 커버
        }
        let hue = best.h / best.weight
        // 파스텔 보정: 채도 낮추고 밝게 (글자 대비 확보)
        let pastel = UIColor(hue: hue, saturation: min(best.s / best.weight, 0.2), brightness: 0.95, alpha: 1)
        return pastel.hexString
    }
}

extension UIColor {
    nonisolated var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: nil)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

extension Color {
    init(hexString: String) {
        let value = UInt32(hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xEFEEEA
        self.init(hex: value)
    }

    /// 그날의 색: 밝은 화면은 파스텔 그대로, 어두운 화면은 어두운 바탕에 파스텔을 옅게 섞은 색 (글자 대비 유지)
    init(dayHex: String) {
        let value = UInt32(dayHex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xEFEEEA
        self.init(uiColor: UIColor { traits in
            guard traits.userInterfaceStyle == .dark else { return UIColor(hex: value) }
            let base: (CGFloat, CGFloat, CGFloat) = (0x1D / 255, 0x1D / 255, 0x1B / 255)
            let mix: CGFloat = 0.22
            func channel(_ shift: UInt32, _ b: CGFloat) -> CGFloat { b * (1 - mix) + CGFloat((value >> shift) & 0xFF) / 255 * mix }
            return UIColor(red: channel(16, base.0), green: channel(8, base.1), blue: channel(0, base.2), alpha: 1)
        })
    }
}
