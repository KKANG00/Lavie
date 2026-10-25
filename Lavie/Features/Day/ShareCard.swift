//
//  ShareCard.swift
//  Lavie
//
//  하루 공유 카드: 템플릿 A(카드 그대로) · C(카드 + 다섯 칸 시간대), 스토리 9:16 · 피드 4:5.
//  디자인 시안 ShareSummaryA · ShareSummaryC. ImageRenderer로 그리므로 버튼 · 팁 · AsyncImage 없이 정적으로.
//  쓴 글 원문(entry.inputs)은 넣지 않는다.
//

import SwiftUI
import UIKit

// MARK: - 옵션

enum ShareTemplate: String, CaseIterable, Identifiable {
    case a, c

    var id: String { rawValue }

    var title: String { self == .a ? "카드" : "카드 + 시간대" }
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
    var template: ShareTemplate = .a
    var size: ShareSize = .story
    var background: ShareBackground = .dayColor
    var showsMood = true
    var showsWeather = true
    var showsSong = true
    /// 시간대 (C만)
    var showsSlots = true
    /// 그날 사진 (A: 블록에 붙은 사진 중 앞의 3장)
    var showsPhotos = true
}

// MARK: - 카드에 넣을 값 (옵션을 적용한 결과)

struct ShareCardContent {
    /// C: 시간대마다 그 시간대 사진 (글은 넣지 않는다)
    struct SlotLine: Identifiable {
        let slot: Slot
        let time: String?
        let photos: [UIImage]

        var id: Slot { slot }
    }

    /// 미리 불러 둔 사진과 그 사진이 붙은 시간대
    struct SlotPhoto {
        let slot: Slot
        let image: UIImage
    }

    var date: Date
    var summary: String?
    var mood: DayMood?
    var weather: Weather?
    var song: Song?
    var artwork: UIImage?
    var dayColor: Color
    /// 그날 사진 (A, 최대 3장)
    var photos: [UIImage] = []
    var slots: [SlotLine] = []

    static func make(entry: DayEntry, options: ShareOptions, artwork: UIImage?, photos: [SlotPhoto] = []) -> ShareCardContent {
        var content = ShareCardContent(
            date: entry.date,
            summary: entry.summary,
            mood: options.showsMood ? entry.mood : nil,
            weather: options.showsWeather ? entry.weather : nil,
            song: options.showsSong ? entry.song : nil,
            artwork: options.showsSong ? artwork : nil,
            dayColor: DayColor.color(for: entry)
        )
        if options.template == .a, options.showsPhotos {
            content.photos = Array(photos.prefix(ShareCardRenderer.maxPhotos).map(\.image))
        }
        if options.template == .c, options.showsSlots {
            content.slots = Slot.allCases.map { slot in
                SlotLine(
                    slot: slot,
                    time: entry.blocks(in: slot).first?.timeText,
                    photos: Array(photos.filter { $0.slot == slot }.prefix(ShareCardRenderer.maxPhotosPerSlot).map(\.image))
                )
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
            case .a: fitted(top: story ? 66 : 22) { templateA(density: $0) }
            case .c: fitted(top: story ? 62 : 20) { templateC(density: $0) }
            }
        }
        .padding(.horizontal, options.template == .c && !story ? 18 : 20)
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

    // MARK: A · 카드 그대로 들어 올리기

    /// density 0: 시안 그대로, 1: 조금 작게, 2: 촘촘하게 (음악을 가로로)
    private func templateA(density: Int) -> some View {
        let compact = density == 2
        return VStack(spacing: story ? 16 : 12) {
            if story {
                VStack(alignment: .leading, spacing: 3) {
                    Text(content.date.koString("yyyy · MM · dd"))
                        .font(LVFont.mono(12)).tracking(1).foregroundStyle(Theme.ink2)
                    Text(content.date.koString("M월 d일 EEEE"))
                        .font(LVFont.sans(25, .bold)).tracking(-0.5).foregroundStyle(Theme.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            } else {
                dateRow(size: 19)
            }
            card(radius: story ? 22 : 20, shadow: Color(hex: 0x6E3A26).opacity(0.16)) {
                summaryBlock(pad: story ? 18 : 16, top: story ? 18 : 14, bottom: story ? 16 : 12,
                             label: story ? 11 : 10, text: story ? 16 : 14, lines: story ? 5 : (compact ? 3 : 4))
                moodWeatherRow(vertical: story ? 13 : 10, horizontal: story ? 18 : 16,
                               emoji: story ? 26 : 22, caption: story ? 11 : 10, value: story ? 14 : 13)
                if let song = content.song {
                    if story, !compact {
                        songVertical(song, side: density == 0 ? 120 : 96, padding: density == 0 ? 18 : 14)
                    } else {
                        songRow(song, side: compact && !story ? 56 : 72, title: 16, padV: 14, padH: story ? 18 : 16)
                    }
                }
            }
            if !content.photos.isEmpty {
                // 자리가 모자라면 사진은 작게라도 남기고 음악 · 요약을 먼저 줄인다
                photoRow(height: story ? [116, 96, 80][density] : [78, 64, 54][density])
            }
        }
    }

    // MARK: C · 카드 + 다섯 칸 시간대

    private func templateC(density: Int) -> some View {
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
                        songRow(song, side: compact ? 48 : 60, title: 15, padV: compact ? 10 : 12, padH: 18)
                    } else {
                        songRow(song, side: compact ? 40 : 46, title: 14, padV: compact ? 8 : 10, padH: 16, compact: true)
                    }
                }
            }
            if !content.slots.isEmpty {
                if story { timeline(rowHeight: [52, 42, 34][density]) } else { slotGrid(height: compact ? 78 : 92) }
            }
        }
    }

    /// 스토리: 시각 · 점 · 시간대 · 그 시간대 사진 (사진이 없으면 —)
    private func timeline(rowHeight: CGFloat) -> some View {
        VStack(spacing: 6) {
            ForEach(content.slots) { line in
                HStack(spacing: 0) {
                    Text(line.time ?? "")
                        .font(LVFont.mono(11)).foregroundStyle(Theme.ink2)
                        .frame(width: 44, alignment: .leading)
                    Circle()
                        .fill(line.slot.ink)
                        .frame(width: 12, height: 12)
                        .overlay(Circle().stroke(background, lineWidth: 2))
                    Text(line.slot.title)
                        .font(LVFont.sans(12, .bold)).foregroundStyle(line.slot.ink)
                        .padding(.leading, 10)
                        .frame(width: 66, alignment: .leading)
                    if line.photos.isEmpty {
                        Text("—").font(LVFont.sans(13)).foregroundStyle(Theme.muted)
                    } else {
                        HStack(spacing: 5) {
                            ForEach(line.photos.indices, id: \.self) { i in
                                Image(uiImage: line.photos[i])
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: rowHeight, height: rowHeight)
                                    .clipShape(.rect(cornerRadius: 8))
                                    .padding(2)
                                    .background(Theme.card, in: .rect(cornerRadius: 10))
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: rowHeight + 4)
            }
        }
        .background(alignment: .topLeading) {
            Rectangle()
                .fill(Theme.border)
                .frame(width: 2)
                .padding(.vertical, (rowHeight + 4) / 2)
                .offset(x: 49)
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    /// 피드: 다섯 칸, 칸마다 그 시간대 첫 사진
    private func slotGrid(height: CGFloat) -> some View {
        HStack(spacing: 4) {
            ForEach(content.slots) { line in
                VStack(alignment: .leading, spacing: 4) {
                    Text(line.slot.shortTitle)
                        .font(LVFont.sans(11, .bold)).foregroundStyle(line.slot.ink)
                    if let photo = line.photos.first {
                        // 칸 너비를 사진이 밀어내지 않게: 빈 틀 위에 채운다
                        Color.clear
                            .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                            .clipShape(.rect(cornerRadius: 7))
                    } else {
                        Text("—")
                            .font(LVFont.sans(11)).foregroundStyle(Theme.muted)
                        Spacer(minLength: 0)
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: height)
                .background(line.slot.tint, in: .rect(cornerRadius: 10))
            }
        }
    }

    // MARK: 부품

    /// 그날 사진 한 줄: 흰 테두리 사진을 나란히 (1~3장)
    private func photoRow(height: CGFloat) -> some View {
        HStack(spacing: 8) {
            ForEach(content.photos.indices, id: \.self) { i in
                Color.clear
                    .frame(height: height)
                    .overlay { Image(uiImage: content.photos[i]).resizable().scaledToFill() }
                    .clipShape(.rect(cornerRadius: 10))
                    .padding(3)
                    .background(Theme.card, in: .rect(cornerRadius: 13))
                    .shadow(color: Theme.ink.opacity(0.10), radius: 6, y: 4)
            }
        }
        .padding(.horizontal, 2)
    }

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

    /// A 스토리: 가운데 정렬, 큰 LP
    private func songVertical(_ song: Song, side: CGFloat, padding: CGFloat) -> some View {
        VStack(spacing: 10) {
            Text("오늘의 음악")
                .font(LVFont.sans(11)).tracking(2).foregroundStyle(Theme.ink2)
            ShareAlbumArt(image: content.artwork, side: side)
            VStack(spacing: 2) {
                Text(song.title).font(LVFont.sans(17, .bold)).foregroundStyle(Theme.ink)
                if let artist = song.artist {
                    Text(artist).font(LVFont.sans(13)).foregroundStyle(Theme.ink2)
                }
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(padding)
        .background(content.dayColor)
    }

    /// 가로: 앨범 + 제목
    private func songRow(_ song: Song, side: CGFloat, title: CGFloat, padV: CGFloat, padH: CGFloat, compact: Bool = false) -> some View {
        HStack(spacing: compact ? 12 : 14) {
            ShareAlbumArt(image: content.artwork, side: side)
            VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                if !compact {
                    Text("오늘의 음악").font(LVFont.sans(10)).tracking(2).foregroundStyle(Theme.ink2)
                }
                Text(song.title).font(LVFont.sans(title, .bold)).foregroundStyle(Theme.ink)
                let artist = compact ? [song.artist, "오늘의 음악"].compactMap { $0 }.joined(separator: " · ") : song.artist
                if let artist {
                    Text(artist).font(LVFont.sans(compact ? 11 : 12)).foregroundStyle(Theme.ink2)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, padH)
        .padding(.vertical, padV)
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

    static let maxPhotos = 3
    static let maxPhotosPerSlot = 3

    /// 그날 사진을 미리 불러 둔다 (블록에 붙은 사진, 시간대별 시간순 최대 3장씩). 사진첩에 없으면 저장된 썸네일로
    static func dayPhotos(for entry: DayEntry) async -> [ShareCardContent.SlotPhoto] {
        var result: [ShareCardContent.SlotPhoto] = []
        for slot in Slot.allCases {
            let refs = entry.blocks(in: slot).flatMap(\.photos).sorted { $0.takenAt < $1.takenAt }
            var count = 0
            for photo in refs where count < maxPhotosPerSlot {
                if let image = await PhotoLibrary.image(for: photo.localIdentifier, side: 360) {
                    result.append(.init(slot: slot, image: image)); count += 1
                } else if let data = photo.thumbnail, let image = UIImage(data: data) {
                    result.append(.init(slot: slot, image: image)); count += 1
                }
            }
        }
        #if DEBUG
        // 시뮬레이터 확인용: 사진이 없으면 -LVFakeDayPhotos N장만큼 단색 자리 표시 (아침부터 한 장씩)
        let fake = UserDefaults.standard.integer(forKey: "LVFakeDayPhotos")
        if result.isEmpty, fake > 0 {
            let colors: [UIColor] = [UIColor(Theme.placeBg), UIColor(Theme.foodBg), UIColor(Theme.personBg), UIColor(Theme.musicBg)]
            result = (0..<fake).map { i in
                let image = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { context in
                    colors[i % colors.count].setFill()
                    context.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
                }
                return .init(slot: Slot.allCases[i % Slot.allCases.count], image: image)
            }
        }
        #endif
        return result
    }

    /// 앨범아트를 미리 받는다 (ImageRenderer는 AsyncImage를 기다리지 않는다). 못 받으면 nil → 자리 표시
    nonisolated static func artwork(for url: URL?) async -> UIImage? {
        guard let url, let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return UIImage(data: data)
    }

    #if DEBUG
    /// 시뮬레이터 확인용: -LVShareCard A|C|all (+ -LVShareSize story|feed) →
    /// /tmp/claude-501/share-out/에 기본 · 음악 빼기 PNG를 쓴다
    static func debugExport(entry: DayEntry, artwork: UIImage?, photos: [ShareCardContent.SlotPhoto]) {
        guard let arg = UserDefaults.standard.string(forKey: "LVShareCard")?.lowercased() else { return }
        let templates = ShareTemplate.allCases.filter { arg == "all" || arg == $0.rawValue }
        let sizeArg = UserDefaults.standard.string(forKey: "LVShareSize")
        let sizes = ShareSize.allCases.filter { sizeArg == nil || sizeArg == $0.rawValue }
        let dir = URL(fileURLWithPath: "/tmp/claude-501/share-out")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for template in templates {
            for size in sizes {
                let base = ShareOptions(template: template, size: size)
                var noSong = base
                noSong.showsSong = false
                for (suffix, options) in [("", base), ("-nosong", noSong)] {
                    let content = ShareCardContent.make(entry: entry, options: options, artwork: artwork, photos: photos)
                    guard let data = render(content, options: options)?.pngData() else { continue }
                    try? data.write(to: dir.appending(path: "\(template.rawValue.uppercased())-\(size.rawValue)\(suffix).png"))
                }
            }
        }
        print("LVShareCard: wrote to \(dir.path)")
    }
    #endif
}
