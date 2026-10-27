//
//  ShareCard.swift
//  Lavie
//
//  하루 카드: 템플릿 심플(요약 · 기분 · 날씨 · 음악) · 지도(그날 다닌 길 + 요약), 스토리 9:16 · 피드 4:5.
//  디자인 시안 "하루 카드 템플릿 · 심플 / 지도". ImageRenderer로 그리므로 버튼 · 팁 · AsyncImage 없이 정적으로.
//  쓴 글 원문(entry.inputs)은 넣지 않는다.
//

import SwiftUI
import UIKit

// MARK: - 옵션

enum ShareTemplate: String, CaseIterable, Identifiable {
    case simple, map
    var id: String { rawValue }
    var title: String { self == .simple ? "심플" : "지도" }
}

enum ShareSize: String, CaseIterable, Identifiable {
    case story, feed

    var id: String { rawValue }

    var title: String { self == .story ? "스토리" : "피드" }

    /// 화면 단위 크기. 3배로 그려 1080×1920 · 1080×1350
    var canvas: CGSize { self == .story ? CGSize(width: 360, height: 640) : CGSize(width: 360, height: 450) }

    var pixelText: String { self == .story ? "1080×1920" : "1080×1350" }
}

enum ShareBackground: String, CaseIterable, Identifiable {
    case dayColor, paper, morning, lunch, dinner, night

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dayColor: "그날의 색"
        case .paper: "흰 종이"
        case .morning: "아침 하늘색"
        case .lunch: "점심 노란색"
        case .dinner: "저녁 살구색"
        case .night: "밤 보라색"
        }
    }

    func color(day: Color) -> Color {
        switch self {
        case .dayColor: day
        case .paper: Theme.background
        case .morning: Slot.morning.tint
        case .lunch: Slot.lunch.tint
        case .dinner: Slot.dinner.tint
        case .night: Slot.night.tint
        }
    }
}

struct ShareOptions: Equatable {
    var template: ShareTemplate = .simple
    var size: ShareSize = .story
    var background: ShareBackground = .dayColor
    var showsMood = true
    var showsWeather = true
    var showsSong = true
}

// MARK: - 카드에 넣을 값 (옵션을 적용한 결과)

struct ShareCardContent {
    /// 지도: 그날 다닌 곳 (번호 · 이름 · 시각)
    struct Stop: Identifiable {
        let number: Int
        let name: String
        let time: String?
        var id: Int { number }
    }

    var date: Date
    var summary: String?
    var mood: DayMood?
    var weather: Weather?
    var song: Song?
    var artwork: UIImage?
    var dayColor: Color
    /// 지도 템플릿: 미리 그린 경로 지도 · 다닌 곳
    var map: UIImage?
    var stops: [Stop] = []

    static func make(entry: DayEntry, options: ShareOptions, artwork: UIImage?, map: UIImage? = nil) -> ShareCardContent {
        var content = ShareCardContent(
            date: entry.date,
            summary: entry.summary,
            mood: options.showsMood ? entry.mood : nil,
            weather: options.showsWeather ? entry.weather : nil,
            song: options.showsSong ? entry.song : nil,
            artwork: options.showsSong ? artwork : nil,
            dayColor: DayColor.color(for: entry)
        )
        if options.template == .map {
            content.map = map
            content.stops = RouteStop.stops(for: entry).enumerated().map { i, stop in
                Stop(number: i + 1, name: stop.name, time: stop.block?.timeText)
            }
        }
        return content
    }

    var moodLabel: String? {
        mood.map { Self.moodNames[$0.emoji] ?? "오늘 기분" }
    }

    var weatherValue: String? {
        guard let weather else { return nil }
        return [weather.condition.label, temperature].compactMap { $0 }.joined(separator: " ")
    }

    var temperature: String? {
        guard let high = weather?.tempHigh, let low = weather?.tempLow else { return nil }
        return "\(Int(high))°/\(Int(low))°"
    }

    var weatherCaption: String {
        guard let weather else { return "날씨" }
        let location = weather.locationName.map { " · \($0)" } ?? ""
        // 자동으로 채운 날씨는 Apple 날씨 표시 (WeatherKit 이용 조건, 하루 보기와 같게)
        return (weather.source == .api ? "\u{F8FF} Weather" : "날씨") + location
    }

    /// 기분 이모지 → 짧은 말 (공유 카드에만 쓴다)
    private static let moodNames: [String: String] = [
        "😊": "좋음", "😋": "맛있음", "🥰": "행복함", "😌": "편안함", "🤩": "신남", "😴": "졸림",
        "😮‍💨": "지침", "🥱": "피곤함", "😐": "그저 그럼", "😢": "슬픔", "😡": "화남", "🤒": "아픔",
        "🙂": "무난함", "😔": "울적함",
    ]
}

// MARK: - 카드

struct ShareCardView: View {
    let content: ShareCardContent
    let options: ShareOptions

    private var story: Bool { options.size == .story }
    private var background: Color { options.background.color(day: content.dayColor) }

    var body: some View {
        Group {
            switch options.template {
            case .simple: fitted(top: story ? 62 : 40) { layout(density: $0) }
            case .map: fitted(top: story ? 62 : 20) { mapLayout(density: $0) }
            }
        }
        .padding(.horizontal, story ? 20 : 18)
        .frame(width: options.size.canvas.width, height: options.size.canvas.height, alignment: .top)
        .background(background)
        .overlay(alignment: .bottomTrailing) { watermark }
        .environment(\.colorScheme, .light)
    }

    /// 내용이 넘치면 촘촘한 배치로. 스토리는 인스타 안전 영역(위 10% ~ 아래 88%) 안에, 피드는 워터마크 위까지
    private func fitted<V: View>(top: CGFloat, @ViewBuilder _ variant: @escaping (Int) -> V) -> some View {
        let canvas = options.size.canvas.height
        let bottom = story ? canvas * 0.88 : canvas - 38
        return ViewThatFits(in: .vertical) {
            variant(0)
            variant(1)
            variant(2)
        }
        .frame(height: bottom - top, alignment: .top)
        .padding(.top, top)
    }

    private var watermark: some View {
        LavieWatermark(height: 14)
            .padding(.trailing, 22)
            .padding(.bottom, story ? 20 : 14)
    }

    // MARK: 심플: 요약 · 기분 · 날씨 · 음악

    /// density 0: 시안 그대로, 1 · 2: 내용이 넘치면 점점 촘촘하게
    private func layout(density: Int) -> some View {
        let compact = density > 0
        return VStack(spacing: story ? 14 : 10) {
            if story {
                dateRow(size: 23)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(content.date.koString("M월 d일 EEEE"))
                        .font(LVFont.sans(18, .bold)).foregroundStyle(Theme.ink)
                    Spacer(minLength: 8)
                    if let inline = moodWeatherInline {
                        Text(inline)
                            .font(LVFont.sans(12, .semibold)).foregroundStyle(Theme.ink)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .padding(.horizontal, 4)
            }
            card(radius: story ? 22 : 18, shadow: story ? Theme.ink.opacity(0.06) : .clear) {
                summaryBlock(pad: story ? 18 : 16, top: story ? 16 : 12, bottom: story ? 14 : 10,
                             label: story ? 11 : 10, text: story ? 15 : 13, lines: story ? (compact ? 3 : 4) : (compact ? 2 : 3))
                if story {
                    moodWeatherRow(vertical: 11, horizontal: 18, emoji: 24, caption: 11, value: 14)
                }
                if let song = content.song {
                    if story {
                        songBlock(song, side: [120, 100, 84][density], title: 16, pad: [18, 14, 12][density], gap: [10, 8, 6][density])
                    } else {
                        // 피드: 남은 높이를 음악 칸이 채운다
                        songBlock(song, side: [132, 108, 84][density], title: 16, pad: [14, 12, 10][density], gap: [10, 8, 6][density])
                            .frame(maxHeight: .infinity)
                            .background(content.dayColor)
                    }
                }
            }
            .frame(maxHeight: !story && content.song != nil ? .infinity : nil, alignment: .top)
        }
    }

    /// 지도: 날짜 + [경로 지도 · 요약 · (스토리) 다닌 곳 · 기분 · 날씨]
    private func mapLayout(density: Int) -> some View {
        VStack(spacing: story ? 14 : 10) {
            if story { dateRow(size: 23) } else { dateRow(size: 18) }
            card(radius: story ? 22 : 18, shadow: story ? Theme.ink.opacity(0.06) : .clear) {
                if story {
                    mapImage.frame(height: [200, 170, 140][density]).clipped()
                    summaryBlock(pad: 16, top: 12, bottom: 10, label: 10, text: 14, lines: density == 0 ? 3 : 2)
                    if !content.stops.isEmpty {
                        Rectangle().fill(Theme.segment).frame(height: 1).padding(.horizontal, 16)
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(content.stops.prefix([5, 4, 3][density])) { stop in
                                HStack(spacing: 8) {
                                    Text("\(stop.number)")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 18, height: 18)
                                        .background(Theme.accent, in: .circle)
                                    Text(stop.name).font(LVFont.sans(12)).foregroundStyle(Theme.ink).lineLimit(1)
                                    Spacer(minLength: 4)
                                    if let time = stop.time {
                                        Text(time).font(LVFont.mono(11)).foregroundStyle(Theme.muted)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                    moodWeatherRow(vertical: 10, horizontal: 16, emoji: 22, caption: 10, value: 13)
                } else {
                    HStack(spacing: 0) {
                        mapImage.frame(width: 150, height: 150).clipped()
                        summaryBlock(pad: 14, top: 12, bottom: 10, label: 10, text: 13, lines: 5)
                    }
                    moodWeatherRow(vertical: 9, horizontal: 14, emoji: 20, caption: 10, value: 12)
                }
            }
        }
    }

    @ViewBuilder
    private var mapImage: some View {
        if let map = content.map {
            Color.clear.overlay { Image(uiImage: map).resizable().scaledToFill() }
        } else {
            Theme.chip
        }
    }

    // MARK: 부품

    private func dateRow(size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(content.date.koString("M월 d일 EEEE"))
                .font(LVFont.sans(size, .bold)).tracking(size > 20 ? -0.5 : 0).foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            Text(content.date.koString("yyyy"))
                .font(LVFont.mono(story ? 12 : 11)).tracking(1).foregroundStyle(Theme.ink2)
        }
        .padding(.horizontal, 4)
    }

    private func card<Inner: View>(radius: CGFloat, shadow: Color, @ViewBuilder _ inner: () -> Inner) -> some View {
        VStack(spacing: 0, content: inner)
            .background(Theme.card)
            .clipShape(.rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Theme.border))
            .compositingGroup()
            .shadow(color: shadow, radius: 14, y: story ? 14 : 12)
    }

    private func summaryBlock(pad: CGFloat, top: CGFloat, bottom: CGFloat, label: CGFloat, text: CGFloat, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: story ? 8 : 6) {
            Text("하루 요약")
                .font(LVFont.sans(label, .semibold)).tracking(1).foregroundStyle(Theme.muted)
            Text(content.summary ?? "")
                .font(LVFont.sans(text, .medium))
                .lineSpacing(text * 0.32)
                .foregroundStyle(Theme.ink)
                .lineLimit(lines)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, pad)
        .padding(.top, top)
        .padding(.bottom, bottom)
    }

    @ViewBuilder
    private func moodWeatherRow(vertical: CGFloat, horizontal: CGFloat, emoji: CGFloat, caption: CGFloat, value: CGFloat) -> some View {
        let cells: [(String, String, String)] = [
            content.mood.map { ($0.emoji, "기분", content.moodLabel ?? "") },
            content.weather.map { ($0.condition.emoji, content.weatherCaption, content.weatherValue ?? "") },
        ].compactMap { $0 }
        if !cells.isEmpty {
            Rectangle().fill(Theme.segment).frame(height: 1).padding(.horizontal, horizontal)
            HStack(spacing: 0) {
                ForEach(cells.indices, id: \.self) { i in
                    if i > 0 { Rectangle().fill(Theme.segment).frame(width: 1) }
                    HStack(spacing: emoji > 24 ? 10 : 8) {
                        Text(cells[i].0).font(.system(size: emoji))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(cells[i].1).font(LVFont.sans(caption)).foregroundStyle(Theme.muted)
                            Text(cells[i].2).font(LVFont.sans(value, .semibold)).foregroundStyle(Theme.ink)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                    }
                    // 칸 안쪽은 조금 좁게 ("구름 조금 20°/12°"가 잘리지 않게)
                    .padding(.horizontal, horizontal - 4)
                    .padding(.vertical, vertical)
                    .frame(maxWidth: .infinity)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// C 피드 머리줄: "😌 편안함 · 🌦️ 16°/10°"
    private var moodWeatherInline: String? {
        let parts = [
            content.mood.map { "\($0.emoji) \(content.moodLabel ?? "")" },
            content.weather.map { "\($0.condition.emoji) \(content.temperature ?? $0.condition.label)" },
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 하루 보기의 오늘의 음악처럼: 가운데 LP 앨범 + 제목 · 가수 (그날의 색 바탕)
    private func songBlock(_ song: Song, side: CGFloat, title: CGFloat, pad: CGFloat, gap: CGFloat) -> some View {
        VStack(spacing: gap) {
            Text("오늘의 음악").font(LVFont.sans(10)).tracking(2).foregroundStyle(Theme.ink2)
            ShareAlbumArt(image: content.artwork, side: side)
            VStack(spacing: 1) {
                Text(song.title).font(LVFont.sans(title, .bold)).foregroundStyle(Theme.ink)
                if let artist = song.artist {
                    Text(artist).font(LVFont.sans(12)).foregroundStyle(Theme.ink2)
                }
            }
            .multilineTextAlignment(.center)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 14)
        .padding(.vertical, pad)
        .background(content.dayColor)
    }
}

/// 앨범 재킷 + 반쯤 빠져나온 LP (하루 보기와 같은 모양). 아트가 없으면 음표 자리 표시
struct ShareAlbumArt: View {
    let image: UIImage?
    let side: CGFloat

    var body: some View {
        ZStack(alignment: .leading) {
            VinylRecord(artworkURL: nil, diameter: side - 6, image: image)
                .offset(x: side * 0.42)
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Theme.card.opacity(0.85))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: side * 0.24, weight: .semibold))
                                .foregroundStyle(Theme.musicFg)
                        )
                }
            }
            .frame(width: side, height: side)
            .clipShape(.rect(cornerRadius: 4))
            .shadow(color: Theme.ink.opacity(0.25), radius: side / 12, x: side / 30, y: side / 15)
        }
        .frame(width: side * 1.42, height: side, alignment: .leading)
        .accessibilityHidden(true)
    }
}

// MARK: - 그리기

enum ShareCardRenderer {
    /// 3배로 그린다: 스토리 1080×1920, 피드 1080×1350
    static func render(_ content: ShareCardContent, options: ShareOptions) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(content: content, options: options))
        renderer.scale = 3
        renderer.proposedSize = ProposedViewSize(options.size.canvas)
        renderer.isOpaque = true
        return renderer.uiImage
    }

        /// 지도 템플릿용: 그날 다닌 곳을 지도 위에 그린다 (좌표 있는 장소가 없으면 nil → 지도 템플릿을 고를 수 없다)
    static func dayMap(for entry: DayEntry) async -> UIImage? {
        await TripCardRenderer.mapImage(stops: RouteStop.stops(for: entry))
    }

    /// 앨범아트를 미리 받는다 (ImageRenderer는 AsyncImage를 기다리지 않는다). 못 받으면 nil → 자리 표시
    nonisolated static func artwork(for url: URL?) async -> UIImage? {
        guard let url, let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return UIImage(data: data)
    }

    #if DEBUG
    /// 시뮬레이터 확인용: -LVShareCard all|story|feed →
    /// /tmp/claude-501/share-out/에 심플 · 지도 PNG를 쓴다
    static func debugExport(entry: DayEntry, artwork: UIImage?, map: UIImage?) {
        guard let arg = UserDefaults.standard.string(forKey: "LVShareCard")?.lowercased() else { return }
        let sizes = ShareSize.allCases.filter { arg == $0.rawValue || ![ShareSize.story.rawValue, ShareSize.feed.rawValue].contains(arg) }
        let dir = URL(fileURLWithPath: "/tmp/claude-501/share-out")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for size in sizes {
            for template in ShareTemplate.allCases where template == .simple || map != nil {
                let options = ShareOptions(template: template, size: size)
                let content = ShareCardContent.make(entry: entry, options: options, artwork: artwork, map: map)
                guard let data = render(content, options: options)?.pngData() else { continue }
                try? data.write(to: dir.appending(path: "card-\(template.rawValue)-\(size.rawValue).png"))
            }
        }
        print("LVShareCard: wrote to \(dir.path)")
    }
    #endif
}
