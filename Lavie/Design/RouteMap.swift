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
    /// false면 지도 검색 후보일 뿐 → 흐린 점선 핀 + "?"
    var confirmed = true
    /// 핀을 누르면 확인 시트를 열 블록
    var block: Block?
}

extension RouteStop {
    /// 좌표가 있는 장소만 경로에 올린다 (지도에서 뺀 장소는 좌표가 없다)
    static func stops(for places: [Place], group: Int = 0, color: Color = Theme.accent) -> [RouteStop] {
        places.compactMap { place in
            guard let lat = place.latitude, let lon = place.longitude, !place.isOffMap else { return nil }
            return RouteStop(
                name: place.name,
                coordinate: .init(latitude: lat, longitude: lon),
                group: group,
                color: color,
                confirmed: place.confirmed
            )
        }
    }

    /// 하루의 장소를 시간순으로 (같은 장소가 연달아 나오면 하나로). 핀에서 블록을 찾아갈 수 있다
    static func stops(for entry: DayEntry, group: Int = 0, color: Color = Theme.accent) -> [RouteStop] {
        var result: [RouteStop] = []
        var lastName: String?
        for block in entry.orderedBlocks {
            guard let place = block.place, place.name != lastName else { continue }
            lastName = place.name
            guard var stop = stops(for: [place], group: group, color: color).first else { continue }
            stop.block = block
            result.append(stop)
        }
        return result
    }
}

struct RouteMap: View {
    let stops: [RouteStop]
    var interactive = false
    var showsLabels = true
    /// 이 group(여행 Day)만 진하게 보이고 지도가 그쪽으로 이동한다. nil이면 전체
    var highlightedGroup: Int?
    /// 핀을 누르면 (interactive일 때만)
    var onSelect: ((RouteStop) -> Void)?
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
                    if let onSelect, interactive, stop.block != nil {
                        Button { onSelect(stop) } label: { pin(stop, index: index) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(stop.confirmed ? stop.name : "\(stop.name), 위치 확인 필요")
                    } else {
                        pin(stop, index: index)
                    }
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .onChange(of: highlightedGroup) { _, group in
            let focused = stops.filter { group == nil || $0.group == group }
            withAnimation(.smooth) { position = Self.camera(for: focused) }
        }
    }

    /// 확인된 장소는 꽉 찬 원, 후보뿐인 장소는 흐린 점선 원 + "?"
    private func pin(_ stop: RouteStop, index: Int) -> some View {
        let size: CGFloat = interactive ? 24 : 18
        return ZStack {
            if stop.confirmed {
                Circle().fill(stop.color)
                Circle().stroke(.white, lineWidth: 2)
            } else {
                Circle().fill(.white.opacity(0.9))
                Circle().stroke(stop.color, style: StrokeStyle(lineWidth: 1.5, dash: [2.5, 2]))
            }
            Text("\(index + 1)")
                .font(LVFont.mono(interactive ? 11 : 9, .medium))
                .foregroundStyle(stop.confirmed ? .white : stop.color)
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            if !stop.confirmed {
                Text("?")
                    .font(.system(size: interactive ? 10 : 8, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: interactive ? 14 : 11, height: interactive ? 14 : 11)
                    .background(Theme.record, in: .circle)
                    .offset(x: interactive ? 6 : 5, y: interactive ? -6 : -5)
            }
        }
        .opacity(isDimmed(stop) ? 0.3 : (stop.confirmed ? 1 : 0.85))
        .frame(minWidth: interactive ? 44 : nil, minHeight: interactive ? 44 : nil)
        .contentShape(.rect)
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

/// 크게 보기 시트. 핀을 누르면 장소 확인 시트
struct RouteMapSheet: View {
    let title: String
    let stops: [RouteStop]
    @Environment(\.dismiss) private var dismiss
    @State private var confirmTarget: PlaceConfirmTarget?

    var body: some View {
        NavigationStack {
            RouteMap(stops: stops, interactive: true, onSelect: { stop in
                if let block = stop.block { confirmTarget = PlaceConfirmTarget(blocks: [block]) }
            })
                .ignoresSafeArea(edges: .bottom)
                .sheet(item: $confirmTarget) { PlaceConfirmSheet(blocks: $0.blocks) }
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
