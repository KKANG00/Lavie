//
//  TripCard.swift
//  Lavie
//
//  여행 카드 (라비 플러스): 여행 하나를 한 장으로. 디자인 "여행 카드 (라비 플러스) · 시안 3개".
//  A 경로 지도 + 날짜 목록 · B 하루 한 장 띠 · C 탑승권(숫자와 기분). 스토리 · 피드 두 크기.
//  하루 카드처럼 늘 밝은 화면으로 그리고, 이미지(지도 · 사진)는 미리 불러 둔다 (ImageRenderer는 기다리지 않는다).
//

import MapKit
import SwiftUI
import UIKit

enum TripCardStyle: String, CaseIterable, Identifiable {
    case a, b, c
    var id: String { rawValue }

    var title: String {
        switch self {
        case .a: "경로 지도"
        case .b: "하루 한 장"
        case .c: "탑승권"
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
    var map: UIImage?
    /// C: 사진 줄 (최대 3장)
    var photos: [UIImage] = []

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

    private var story: Bool { size == .story }
    private var canvas: CGSize { size.canvas }
    /// 바탕: A 연한 하늘 · B 종이 · C 모래
    private var background: Color {
        switch style {
        case .a: Color(hex: 0xEAF1F8)
        case .b: Color(hex: 0xF4F3EF)
        case .c: Color(hex: 0xF3EDE3)
        }
    }

    var body: some View {
        Group {
            switch style {
            case .a: styleA
            case .b: styleB
            case .c: styleC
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
            Text("\(content.rangeText) · \(content.durationText)")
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
                    if let map = content.map {
                        Color.clear.overlay { Image(uiImage: map).resizable().scaledToFill() }
                    } else {
                        LinearGradient(colors: content.days.map(\.color).map { $0.opacity(0.25) } + [Color.white],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                .frame(height: story ? 230 : 150)
                .clipped()
                VStack(alignment: .leading, spacing: story ? 10 : 6) {
                    ForEach(content.days.prefix(story ? 5 : 3)) { day in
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
                    ForEach(content.days.prefix(4)) { day in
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
                    ForEach(content.days.prefix(3)) { day in
                        VStack(alignment: .leading, spacing: 6) {
                            photoTile(day.photo, color: day.color, side: 98)
                            dayTag(day)
                            Text(day.line)
                                .font(LVFont.sans(11, .medium))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(3)
                                .minimumScaleFactor(0.85)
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

    // MARK: C · 탑승권

    private var styleC: some View {
        VStack(spacing: 0) {
            HStack {
                Text("LAVIE TRIP PASS").font(LVFont.mono(11, .medium)).tracking(2)
                Spacer()
                Text(content.durationText).font(LVFont.sans(11, .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: 36)
            .background(Theme.ink)

            VStack(alignment: .leading, spacing: story ? 14 : 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("FROM").font(LVFont.mono(9)).foregroundStyle(Theme.muted)
                        Text("HOME").font(LVFont.mono(story ? 22 : 18, .medium)).foregroundStyle(Theme.ink)
                    }
                    Spacer()
                    Text("→").font(.system(size: story ? 22 : 18)).foregroundStyle(Theme.muted)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("TO").font(LVFont.mono(9)).foregroundStyle(Theme.muted)
                        Text("\(content.emoji) \(content.title)")
                            .font(LVFont.sans(story ? 18 : 15, .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
                Text(content.rangeText).font(LVFont.mono(11)).foregroundStyle(Theme.ink2)

                HStack(spacing: 6) {
                    stat("\(content.placeCount)", "장소", Theme.placeBg, Theme.placeFg)
                    stat("\(content.foodCount)", "음식", Theme.foodBg, Theme.foodFg)
                    stat("\(content.peopleCount)", "사람", Theme.personBg, Theme.personFg)
                    stat("\(content.photoCount)", "사진", Theme.chip, Theme.ink2)
                }

                // 절취선
                Line()
                    .stroke(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .frame(height: 1)
                    .padding(.vertical, 2)

                HStack(spacing: 0) {
                    ForEach(content.days.prefix(5)) { day in
                        VStack(spacing: 3) {
                            Text(day.mood ?? "·").font(.system(size: story ? 24 : 20))
                            Text("DAY \(day.index + 1)").font(LVFont.mono(9, .medium)).foregroundStyle(day.color)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                if !content.photos.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(content.photos.indices, id: \.self) { i in
                            Color.clear
                                .frame(height: story ? 92 : 58)
                                .overlay { Image(uiImage: content.photos[i]).resizable().scaledToFill() }
                                .clipShape(.rect(cornerRadius: 10))
                        }
                    }
                }
            }
            .padding(16)
            .background(Color.white)
        }
        .clipShape(.rect(cornerRadius: 18))
        .shadow(color: Theme.ink.opacity(0.10), radius: 14, y: 8)
        // 탑승권은 스토리 가운데에
        .frame(maxHeight: story ? .infinity : nil, alignment: .center)
    }

    private func stat(_ value: String, _ label: String, _ bg: Color, _ fg: Color) -> some View {
        VStack(spacing: 1) {
            Text(value).font(LVFont.sans(story ? 18 : 15, .bold))
            Text(label).font(LVFont.sans(10))
        }
        .foregroundStyle(fg)
        .frame(maxWidth: .infinity)
        .padding(.vertical, story ? 8 : 5)
        .background(bg, in: .rect(cornerRadius: 10))
    }
}

private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
    }
}

// MARK: - 이미지 만들기

enum TripCardRenderer {
    @MainActor
    static func render(_ content: TripCardContent, style: TripCardStyle, size: ShareSize) -> UIImage? {
        let renderer = ImageRenderer(content: TripCardView(content: content, style: style, size: size))
        renderer.scale = 3
        renderer.proposedSize = ProposedViewSize(size.canvas)
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// 날마다 첫 사진 (사진첩 → 없으면 저장된 썸네일)
    @MainActor
    static func loadPhotos(into content: inout TripCardContent, entries: [DayEntry]) async {
        let byDate = Dictionary(entries.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        var all: [UIImage] = []
        // 사진 권한이 없으면 묻지 않고 저장된 썸네일만 쓴다
        let canRead = PhotoLibrary.access.canRead
        for i in content.days.indices {
            guard let entry = byDate[content.days[i].date] else { continue }
            for photo in entry.photos.sorted(by: { $0.takenAt < $1.takenAt }) {
                var image = canRead ? await PhotoLibrary.image(for: photo.localIdentifier, side: 300, exact: true) : nil
                if image == nil, let data = photo.thumbnail { image = UIImage(data: data) }
                if let image {
                    if content.days[i].photo == nil { content.days[i].photo = image }
                    if all.count < 3 { all.append(image) }
                }
                if content.days[i].photo != nil && all.count >= 3 { break }
            }
        }
        content.photos = all
    }

    /// A의 지도: 여행 경로를 지도 사진 위에 번호 핀 · 점선으로 그린다
    @MainActor
    static func loadMap(into content: inout TripCardContent, stops: [RouteStop]) async {
        guard !stops.isEmpty else { return }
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
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return }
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
        content.map = image
    }
}
