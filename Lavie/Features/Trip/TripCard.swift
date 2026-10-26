//
//  TripCard.swift
//  Lavie
//
//  여행 카드 (라비 플러스): 여행 하나를 한 장으로. 디자인 "여행 카드 (라비 플러스) · 시안 3개".
//  A 경로 지도 + 날짜 목록 · B 하루 한 장 띠. 스토리 · 피드 두 크기.
//  하루 카드처럼 늘 밝은 화면으로 그리고, 이미지(지도 · 사진)는 미리 불러 둔다 (ImageRenderer는 기다리지 않는다).
//

import MapKit
import SwiftUI
import UIKit

enum TripCardStyle: String, CaseIterable, Identifiable {
    case a, b
    var id: String { rawValue }

    var title: String {
        switch self {
        case .a: "경로 지도"
        case .b: "하루 한 장"
        }
    }
}

// MARK: - 카드에 넣을 값

struct TripCardContent {
    struct Day: Identifiable {
        let index: Int
        let date: Date
        let color: Color
        /// 하루요약 (없으면 첫 칸)
        let line: String
        let places: [String]
        let mood: String?
        let weather: String?
        var photo: UIImage?
        var id: Int { index }
    }

    var title: String
    var emoji: String
    var rangeText: String
    var durationText: String
    var days: [Day]
    var placeCount: Int
    var foodCount: Int
    var peopleCount: Int
    var photoCount: Int
    /// A: 경로를 그린 지도 이미지 (좌표가 없으면 nil → 날짜 색 띠)
    var maps: [Int: UIImage] = [:]

    /// 한 장에 3일씩
    static let daysPerPage = 3
    var pageCount: Int { max(1, (days.count + Self.daysPerPage - 1) / Self.daysPerPage) }

    func days(onPage page: Int) -> [Day] {
        Array(days.dropFirst(page * Self.daysPerPage).prefix(Self.daysPerPage))
    }

    @MainActor
    static func make(trip: Trip, entries: [DayEntry]) -> TripCardContent {
        let byDate = Dictionary(entries.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        let recorded = trip.days.enumerated().compactMap { index, date -> Day? in
            guard let entry = byDate[date], !entry.blocks.isEmpty else { return nil }
            return Day(
                index: index,
                date: date,
                color: Theme.dayColor(index),
                line: entry.summary ?? entry.orderedBlocks.first?.text ?? "",
                places: Array(entry.places.map(\.name).prefix(3)),
                mood: entry.mood?.emoji,
                weather: entry.weather?.condition.emoji
            )
        }
        var seen = Set<String>()
        let people = entries.flatMap(\.people).filter { seen.insert($0.name).inserted }
        return TripCardContent(
            title: trip.title,
            emoji: trip.displayEmoji,
            rangeText: trip.rangeText,
            durationText: trip.durationText,
            days: recorded,
            placeCount: Set(entries.flatMap(\.places).map(\.name)).count,
            foodCount: entries.flatMap(\.foods).count,
            peopleCount: people.count,
            photoCount: entries.flatMap(\.photos).count
        )
    }
}

// MARK: - 그리기

struct TripCardView: View {
    let content: TripCardContent
    let style: TripCardStyle
    let size: ShareSize
    /// 몇 번째 장 (0부터). 3일씩 나눈다
    var page: Int = 0

    private var pageDays: [TripCardContent.Day] { content.days(onPage: page) }

    private var story: Bool { size == .story }
    private var canvas: CGSize { size.canvas }
    /// 바탕: A 연한 하늘 · B 종이 · C 모래
    private var background: Color {
        switch style {
        case .a: Color(hex: 0xEAF1F8)
        case .b: Color(hex: 0xF4F3EF)
        }
    }

    var body: some View {
        Group {
            switch style {
            case .a: styleA
            case .b: styleB
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, story ? 60 : 22)
        .padding(.bottom, story ? 70 : 34)
        .frame(width: canvas.width, height: canvas.height, alignment: .top)
        .background(background)
        .overlay(alignment: .bottomTrailing) {
            LavieWatermark(height: 14)
                .padding(.trailing, 22)
                .padding(.bottom, story ? 20 : 14)
        }
        .environment(\.colorScheme, .light)
    }

    // MARK: 공통 머리

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(content.emoji).font(.system(size: story ? 26 : 22))
                Text(content.title)
                    .font(LVFont.sans(story ? 24 : 20, .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            HStack {
                Text("\(content.rangeText) · \(content.durationText)")
                Spacer(minLength: 8)
                if content.pageCount > 1 {
                    Text("\(page + 1) / \(content.pageCount)")
                }
            }
            .font(LVFont.mono(story ? 12 : 11))
            .foregroundStyle(Theme.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dayTag(_ day: TripCardContent.Day) -> some View {
        Text("DAY \(day.index + 1)")
            .font(LVFont.mono(10, .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(day.color, in: .rect(cornerRadius: 5))
    }

    /// 칸 폭에 맞춰 늘어나는 정사각 사진 (피드 B)
    private func flexiblePhoto(_ image: UIImage?, color: Color) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    color.opacity(0.18).overlay {
                        Image(systemName: "photo").font(.system(size: 22)).foregroundStyle(color.opacity(0.6))
                    }
                }
            }
            .clipShape(.rect(cornerRadius: 10))
    }

    private func photoTile(_ image: UIImage?, color: Color, side: CGFloat) -> some View {
        Group {
            if let image {
                Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }
            } else {
                color.opacity(0.18).overlay {
                    Image(systemName: "photo").font(.system(size: side * 0.28)).foregroundStyle(color.opacity(0.6))
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: 10))
    }

    // MARK: A · 경로 지도 + 날짜 목록

    private var styleA: some View {
        VStack(alignment: .leading, spacing: story ? 16 : 10) {
            titleBlock
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if let map = content.maps[page] {
                        Color.clear.overlay { Image(uiImage: map).resizable().scaledToFill() }
                    } else {
                        LinearGradient(colors: pageDays.map(\.color).map { $0.opacity(0.25) } + [Color.white],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                // 날이 많으면 지도를 줄여 목록 자리를 낸다
                .frame(height: story ? 210 : 150)
                .clipped()
                VStack(alignment: .leading, spacing: story ? 10 : 6) {
                    ForEach(pageDays) { day in
                        HStack(alignment: .top, spacing: 8) {
                            dayTag(day)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(day.line)
                                    .font(LVFont.sans(story ? 13 : 12, .medium))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.85)
                                    .fixedSize(horizontal: false, vertical: true)
                                if story, !day.places.isEmpty {
                                    Text(day.places.joined(separator: " · "))
                                        .font(LVFont.sans(11))
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                            if let mood = day.mood { Text(mood).font(.system(size: story ? 18 : 15)) }
                        }
                    }
                }
                .padding(14)
            }
            .background(Color.white, in: .rect(cornerRadius: 20))
            .clipShape(.rect(cornerRadius: 20))
            .shadow(color: Theme.ink.opacity(0.08), radius: 12, y: 8)
        }
    }

    // MARK: B · 하루 한 장 띠

    private var styleB: some View {
        VStack(alignment: .leading, spacing: story ? 14 : 10) {
            titleBlock
            if story {
                VStack(spacing: 10) {
                    ForEach(pageDays) { day in
                        HStack(spacing: 12) {
                            photoTile(day.photo, color: day.color, side: 84)
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    dayTag(day)
                                    Text(day.date.koString("M.d E")).font(LVFont.mono(10)).foregroundStyle(Theme.muted)
                                }
                                Text(day.line)
                                    .font(LVFont.sans(13, .medium))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.85)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 4) {
                                    if let mood = day.mood { Text(mood) }
                                    if let weather = day.weather { Text(weather) }
                                }
                                .font(.system(size: 14))
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(Color.white, in: .rect(cornerRadius: 16))
                        .overlay(alignment: .leading) {
                            day.color.frame(width: 4).clipShape(.rect(cornerRadius: 2)).padding(.vertical, 14)
                        }
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(pageDays) { day in
                        VStack(alignment: .leading, spacing: 6) {
                            flexiblePhoto(day.photo, color: day.color)
                            dayTag(day)
                            Text(day.line)
                                .font(LVFont.sans(11, .medium))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(3)
                            if let mood = day.mood { Text(mood).font(.system(size: 14)) }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .background(Color.white, in: .rect(cornerRadius: 14))
                    }
                }
            }
        }
    }
}

// MARK: - 이미지 만들기

enum TripCardRenderer {
    @MainActor
    static func render(_ content: TripCardContent, style: TripCardStyle, size: ShareSize, page: Int = 0) -> UIImage? {
        let renderer = ImageRenderer(content: TripCardView(content: content, style: style, size: size, page: page))
        renderer.scale = 3
        renderer.proposedSize = ProposedViewSize(size.canvas)
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// 날마다 첫 사진 (사진첩 → 없으면 저장된 썸네일)
    @MainActor
    static func loadPhotos(into content: inout TripCardContent, entries: [DayEntry]) async {
        let byDate = Dictionary(entries.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        // 사진 권한이 없으면 묻지 않고 저장된 썸네일만 쓴다
        let canRead = PhotoLibrary.access.canRead
        for i in content.days.indices {
            guard let entry = byDate[content.days[i].date] else { continue }
            for photo in entry.photos.sorted(by: { $0.takenAt < $1.takenAt }) {
                var image = canRead && !photo.localIdentifier.hasPrefix("sample-")
                    ? await PhotoLibrary.image(for: photo.localIdentifier, side: 300, exact: true) : nil
                if image == nil, let data = photo.thumbnail { image = UIImage(data: data) }
                if let image { content.days[i].photo = image; break }
            }
        }
    }

    /// 장마다 그 장의 날만 지도로 (A)
    @MainActor
    static func loadMaps(into content: inout TripCardContent, stops: [RouteStop]) async {
        for page in 0..<content.pageCount {
            let indices = Set(content.days(onPage: page).map(\.index))
            if let image = await mapImage(stops: stops.filter { indices.contains($0.group) }) {
                content.maps[page] = image
            }
        }
    }

    /// 경로를 지도 사진 위에 번호 핀 · 점선으로 그린다
    @MainActor
    static func mapImage(stops: [RouteStop]) async -> UIImage? {
        guard !stops.isEmpty else { return nil }
        let coords = stops.map(\.coordinate)
        let lats = coords.map(\.latitude), lons = coords.map(\.longitude)
        let center = CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2, longitude: (lons.min()! + lons.max()!) / 2)
        let span = MKCoordinateSpan(latitudeDelta: max(0.02, (lats.max()! - lats.min()!) * 1.6),
                                    longitudeDelta: max(0.02, (lons.max()! - lons.min()!) * 1.6))
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: center, span: span)
        options.size = CGSize(width: 320, height: 230)
        options.scale = 3
        options.traitCollection = UITraitCollection(userInterfaceStyle: .light)
        options.pointOfInterestFilter = .excludingAll
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let image = UIGraphicsImageRenderer(size: options.size).image { context in
            snapshot.image.draw(at: .zero)
            let cg = context.cgContext
            let points = coords.map { snapshot.point(for: $0) }
            cg.setLineWidth(2.5)
            cg.setLineDash(phase: 0, lengths: [5, 4])
            cg.setStrokeColor(UIColor(hex: 0x1F1F1D).withAlphaComponent(0.55).cgColor)
            if let first = points.first {
                cg.move(to: first)
                points.dropFirst().forEach { cg.addLine(to: $0) }
                cg.strokePath()
            }
            cg.setLineDash(phase: 0, lengths: [])
            for (i, point) in points.enumerated() {
                let rect = CGRect(x: point.x - 9, y: point.y - 9, width: 18, height: 18)
                UIColor(stops[i].color).setFill()
                cg.fillEllipse(in: rect)
                UIColor.white.setStroke()
                cg.setLineWidth(2)
                cg.strokeEllipse(in: rect)
                let label = "\(i + 1)" as NSString
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10, weight: .bold), .foregroundColor: UIColor.white]
                let size = label.size(withAttributes: attrs)
                label.draw(at: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2), withAttributes: attrs)
            }
        }
        return image
    }
}
