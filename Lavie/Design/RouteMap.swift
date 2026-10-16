//
//  RouteMap.swift
//  Lavie
//
//  장소들을 시간순으로 이은 경로 지도. 하루 보기 · 여행 상세에서 같이 쓴다.
//

import MapKit
import SwiftUI

struct RouteStop: Identifiable {
    let id = UUID()
    let name: String
    let coordinate: CLLocationCoordinate2D
    /// 여행 지도에서 Day 구분용. 하루 지도에서는 0.
    var group: Int = 0
    var color: Color = Theme.accent
}

extension RouteStop {
    /// 좌표가 있는 장소만 경로에 올린다
    static func stops(for places: [Place], group: Int = 0, color: Color = Theme.accent) -> [RouteStop] {
        places.compactMap { place in
            guard let lat = place.latitude, let lon = place.longitude else { return nil }
            return RouteStop(
                name: place.name,
                coordinate: .init(latitude: lat, longitude: lon),
                group: group,
                color: color
            )
        }
    }
}

struct RouteMap: View {
    let stops: [RouteStop]
    var interactive = false
    var showsLabels = true
    /// 이 group(여행 Day)만 진하게 보이고 지도가 그쪽으로 이동한다. nil이면 전체
    var highlightedGroup: Int?
    @State private var position: MapCameraPosition = .automatic

    private var groups: [[RouteStop]] {
        Dictionary(grouping: stops, by: \.group)
            .sorted { $0.key < $1.key }
            .map(\.value)
    }

    var body: some View {
        Map(position: $position, interactionModes: interactive ? .all : []) {
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                if group.count > 1 {
                    MapPolyline(coordinates: group.map(\.coordinate))
                        .stroke(group[0].color.opacity(isDimmed(group[0]) ? 0.25 : 1), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [6, 5]))
                }
            }
            ForEach(Array(stops.enumerated()), id: \.element.id) { index, stop in
                Annotation(showsLabels ? stop.name : "", coordinate: stop.coordinate) {
                    ZStack {
                        Circle().fill(stop.color)
                        Circle().stroke(.white, lineWidth: 2)
                        Text("\(index + 1)")
                            .font(LVFont.mono(9, .medium))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 18, height: 18)
                    .opacity(isDimmed(stop) ? 0.3 : 1)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .onChange(of: highlightedGroup) { _, group in
            let focused = stops.filter { group == nil || $0.group == group }
            withAnimation(.smooth) { position = Self.camera(for: focused) }
        }
    }

    private func isDimmed(_ stop: RouteStop) -> Bool {
        highlightedGroup.map { stop.group != $0 } ?? false
    }

    /// 장소들이 다 들어오게 맞춘 화면 (장소가 하나뿐이어도 너무 확대되지 않게 여백을 둔다)
    private static func camera(for stops: [RouteStop]) -> MapCameraPosition {
        guard !stops.isEmpty else { return .automatic }
        let rect = stops
            .map { MKMapRect(origin: MKMapPoint($0.coordinate), size: MKMapSize(width: 0, height: 0)) }
            .reduce(MKMapRect.null) { $0.union($1) }
        let margin = max(max(rect.width, rect.height) * 0.3, 1_500)
        return .rect(rect.insetBy(dx: -margin, dy: -margin))
    }
}

/// 크게 보기 시트
struct RouteMapSheet: View {
    let title: String
    let stops: [RouteStop]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            RouteMap(stops: stops, interactive: true)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("닫기") { dismiss() }
                    }
                }
        }
    }
}
