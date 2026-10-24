//
//  PlaceConfirmSheet.swift
//  Lavie
//
//  "이 장소가 맞나요?": 지도 후보 중에서 고르거나, 다른 이름으로 찾거나, 지도에서 뺀다.
//  후보 순서: ① 블록에 연결된 사진 위치 ② 지도 검색 결과(업종 · 주소) ③ 그날 찍은 다른 사진 위치(따로 안내)
//  장소 칩 · 지도 핀을 누르면 하나, "확인 안 된 장소 N곳"을 누르면 하나씩 차례로 연다.
//  고른 위치는 그날 같은 이름 장소에도 같이 적용된다.
//

import MapKit
import SwiftUI

/// 시트에 넘길 블록 묶음 (하나 또는 여러 개)
struct PlaceConfirmTarget: Identifiable {
    let id = UUID()
    let blocks: [Block]
}

struct PlaceConfirmSheet: View {
    let blocks: [Block]
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        NavigationStack {
            Group {
                if blocks.indices.contains(index) {
                    PlaceConfirmPage(block: blocks[index], isBatch: blocks.count > 1, onDone: next)
                        .id(index)
                }
            }
            .background(Theme.background)
            .navigationTitle(blocks.count > 1 ? "확인 안 된 장소 \(index + 1)/\(blocks.count)" : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
                if blocks.count > 1, index < blocks.count - 1 {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("건너뛰기", action: next)
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func next() {
        if index < blocks.count - 1 {
            withAnimation(.snappy) { index += 1 }
        } else {
            dismiss()
        }
    }
}

/// 고를 수 있는 위치 하나 (지금 위치 · 사진 찍은 곳 · 검색 후보)
private struct PlaceOption: Identifiable {
    let id: String
    let title: String
    let address: String?
    let point: GeoPoint
    let mapItemId: String?
    var badge: String?
    var fromPhotos = false
    /// 업종 (검색 결과)
    var category: String?
}

private struct PlaceConfirmPage: View {
    let block: Block
    let isBatch: Bool
    let onDone: () -> Void

    private enum Phase { case loading, loaded, offline, failed }

    @State private var results: [PlaceCandidate] = []
    @State private var bias: GeoPoint?
    @State private var phase: Phase = .loading
    @State private var query = ""
    @State private var searchedName: String?
    @State private var camera: MapCameraPosition = .automatic
    /// 사진 위치 → 주소 (역지오코딩 결과)
    @State private var photoAddresses: [String: String] = [:]
    /// 그날 찍은, 이 블록에 안 붙은 사진들 위치
    @State private var otherPhotoOptions: [PlaceOption] = []

    private var place: Place? { block.place }
    private var linkedPhotoPoint: GeoPoint? { PlaceGeo.photoPoint(block.photos, nearMinutes: block.approxMinutes) }

    /// ① 연결된 사진 위치 → ② 검색 결과 (같은 곳은 하나만). 지금 저장된 위치는 겹치는 후보에 표시하고, 안 겹치면 끝에 둔다
    private var mainOptions: [PlaceOption] {
        var list: [PlaceOption] = []
        if let photo = linkedPhotoPoint {
            list.append(PlaceOption(id: "photo", title: "사진 찍은 곳", address: photoAddresses["photo"], point: photo, mapItemId: nil, badge: "연결된 사진", fromPhotos: true))
        }
        for result in results.prefix(4) where !list.contains(where: { $0.point.distance(to: result.point) < 30 || ($0.mapItemId != nil && $0.mapItemId == result.mapItemId) }) {
            list.append(PlaceOption(id: result.id, title: result.name, address: result.address, point: result.point, mapItemId: result.mapItemId, category: result.category))
        }
        if let place, let point = place.point {
            if let index = list.firstIndex(where: { $0.point.distance(to: point) < 30 }) {
                list[index].badge = "지금 위치"
            } else {
                list.append(PlaceOption(id: "current", title: place.name, address: place.address, point: point, mapItemId: place.mapItemId, badge: "지금 위치", fromPhotos: place.fromPhotos == true))
            }
        }
        return list
    }

    /// 지도 핀 번호용: 위 목록 다음에 그날 다른 사진 위치
    private var options: [PlaceOption] { mainOptions + otherPhotoOptions }

    /// 거리 기준: 연결된 사진이 있으면 그 위치, 없으면 그날 다른 장소
    private var distanceBase: GeoPoint? { linkedPhotoPoint ?? bias }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                miniMap
                optionList
                searchField
                removeButton
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .task {
            await loadPhotoLocations()
            await search(nil)
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("이 장소가 맞나요?")
                .font(LVFont.sans(22, .bold))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 6) {
                EntityChip(kind: .place, text: place?.name ?? "")
                Text(block.text)
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            if place?.isOffMap == true {
                Text("지금은 지도에서 뺀 장소예요. 위치를 고르면 다시 지도에 보여요.")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var miniMap: some View {
        Map(position: $camera, interactionModes: []) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                Annotation("", coordinate: option.point.coordinate) {
                    NumberPin(number: index + 1, isFirst: index == 0)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .frame(height: 190)
        .overlay {
            if options.isEmpty {
                ZStack {
                    Theme.chip
                    Image(systemName: "map")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .clipShape(.rect(cornerRadius: Theme.radius))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.border))
        .accessibilityHidden(true)
        .onChange(of: options.map(\.id), initial: true) { fitCamera() }
    }

    @ViewBuilder
    private var optionList: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !mainOptions.isEmpty {
                SectionHeader(
                    title: "맞는 곳을 고르세요",
                    trailing: linkedPhotoPoint != nil ? "거리: 연결된 사진 기준" : (bias == nil ? nil : "거리: 그날 다른 곳 기준")
                )
            }
            ForEach(Array(mainOptions.enumerated()), id: \.element.id) { index, option in
                optionButton(option, number: index + 1)
            }
            switch phase {
            case .loading:
                HStack(spacing: 8) {
                    ProgressView()
                    Text("지도에서 찾고 있어요").font(LVFont.sans(13)).foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            case .offline:
                note("인터넷에 연결되면 지도에서 찾아볼 수 있어요.")
            case .failed:
                note("지도 검색이 잠시 안 돼요. 조금 뒤에 다시 열어 주세요.")
            case .loaded:
                if results.isEmpty {
                    note("‘\(searchedName ?? place?.name ?? "")’을(를) 지도에서 찾지 못했어요. 다른 이름으로 찾아보세요.")
                }
            }
            if !otherPhotoOptions.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    SectionHeader(title: "다른 사진에서 찾은 위치")
                    Text("이날 찍은 다른 사진들의 위치예요. 여기서 찍었다면 골라 주세요.")
                        .font(LVFont.sans(12))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.top, 8)
                ForEach(Array(otherPhotoOptions.enumerated()), id: \.element.id) { index, option in
                    optionButton(option, number: mainOptions.count + index + 1)
                }
            }
        }
    }

    private func optionButton(_ option: PlaceOption, number: Int) -> some View {
        Button { choose(option) } label: {
            OptionRow(number: number, option: option, distance: distanceBase.map { PlaceGeo.distanceText(option.point.distance(to: $0)) })
        }
        .buttonStyle(.plain)
    }

    private var searchField: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "다른 이름으로 찾기")
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                TextField("예: 가게 이름, 동네 이름", text: $query)
                    .submitLabel(.search)
                    .onSubmit { Task { await search(query) } }
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button("찾기") { Task { await search(query) } }
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .font(LVFont.sans(15))
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Theme.card, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
        }
    }

    private var removeButton: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: removeFromMap) {
                Label("지도에서 빼기", systemImage: "mappin.slash")
                    .font(LVFont.sans(15, .semibold))
                    .foregroundStyle(Theme.record)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.card, in: .rect(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
            }
            .buttonStyle(.plain)
            Text("기록에는 장소 이름이 그대로 남고, 지도에만 표시하지 않아요.")
                .font(LVFont.sans(12))
                .foregroundStyle(Theme.muted)
        }
        .padding(.top, 4)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(LVFont.sans(13))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.chip, in: .rect(cornerRadius: 12))
    }

    // MARK: - Actions

    /// 연결된 사진 주소 · 그날 다른 사진 위치(최대 4곳)와 주소를 채운다
    private func loadPhotoLocations() async {
        if let photo = linkedPhotoPoint, photoAddresses["photo"] == nil {
            photoAddresses["photo"] = await PlaceAddress.address(for: photo)
        }
        guard let day = block.day else { return }
        let linkedIDs = Set(block.photos.map(\.localIdentifier))
        let others = PhotoLibrary.dayPhotos(for: day.date).filter { !linkedIDs.contains($0.localIdentifier) }
        var list: [PlaceOption] = []
        for cluster in PlaceAddress.clusters(others) {
            if let linked = linkedPhotoPoint, cluster.point.distance(to: linked) < 150 { continue }
            let time = cluster.first.koString("HH:mm") + (cluster.count > 1 && cluster.last > cluster.first ? "–" + cluster.last.koString("HH:mm") : "")
            list.append(PlaceOption(
                id: "other-\(list.count)",
                title: "\(time) 사진 \(cluster.count)장",
                address: await PlaceAddress.address(for: cluster.point),
                point: cluster.point, mapItemId: nil, badge: nil, fromPhotos: true
            ))
            if list.count == 4 { break }
        }
        otherPhotoOptions = list
    }

    private func search(_ text: String?) async {
        let typed = text?.trimmingCharacters(in: .whitespaces)
        if let typed, typed.isEmpty { return }
        searchedName = typed
        // 처음 열 때는 연결된 사진의 동네 이름을 붙여 찾는다 ("카페" → "성수동 카페")
        var name = typed
        if typed == nil, let place, let address = photoAddresses["photo"] {
            name = PlaceAddress.query(place.name, near: PlaceAddress.neighborhood(in: address))
        }
        bias = block.day.flatMap { PlaceLocator.bias(for: block, in: $0) }
        guard NetworkMonitor.shared.isOnline else {
            phase = .offline
            return
        }
        phase = .loading
        do {
            let found = try await PlaceLocator.shared.candidates(for: block, query: name)
            results = found.candidates
            bias = found.bias
            phase = .loaded
        } catch {
            results = []
            phase = NetworkMonitor.shared.isOnline ? .failed : .offline
        }
    }

    private func choose(_ option: PlaceOption) {
        guard var place = block.place else { return }
        place.confirm(latitude: option.point.latitude, longitude: option.point.longitude, mapItemId: option.mapItemId, address: option.address, fromPhotos: option.fromPhotos)
        block.setPlace(place, sameNameToo: true)
        onDone()
    }

    private func removeFromMap() {
        guard var place = block.place else { return }
        place.removeFromMap()
        block.setPlace(place, sameNameToo: true)
        onDone()
    }

    /// 후보가 다 들어오게 (하나면 너무 확대되지 않게)
    private func fitCamera() {
        let points = options.map(\.point)
        guard !points.isEmpty else { return }
        let rect = points
            .map { MKMapRect(origin: MKMapPoint($0.coordinate), size: MKMapSize(width: 0, height: 0)) }
            .reduce(MKMapRect.null) { $0.union($1) }
        let margin = max(max(rect.width, rect.height) * 0.35, 800)
        withAnimation(.smooth) { camera = .rect(rect.insetBy(dx: -margin, dy: -margin)) }
    }
}

private struct NumberPin: View {
    let number: Int
    let isFirst: Bool

    var body: some View {
        Text("\(number)")
            .font(LVFont.mono(11, .medium))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(isFirst ? Theme.accent : Theme.ink2, in: .circle)
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
    }
}

private struct OptionRow: View {
    let number: Int
    let option: PlaceOption
    let distance: String?

    var body: some View {
        HStack(spacing: 12) {
            NumberPin(number: number, isFirst: number == 1)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(option.title)
                        .font(LVFont.sans(15, .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if let badge = option.badge {
                        TagLabel(text: badge, background: Theme.placeBg, foreground: Theme.placeFg)
                    }
                }
                if let category = option.category, !category.isEmpty {
                    // "카페,디저트>카페" → "카페 · 디저트 › 카페"
                    Text(category.replacingOccurrences(of: ",", with: " · ").replacingOccurrences(of: ">", with: " › "))
                        .font(LVFont.sans(12, .medium))
                        .foregroundStyle(Theme.placeFg)
                        .lineLimit(1)
                }
                if let address = option.address, !address.isEmpty {
                    Text(address)
                        .font(LVFont.sans(12))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            if let distance {
                Text(distance)
                    .font(LVFont.mono(12))
                    .foregroundStyle(Theme.ink2)
            }
            Image(systemName: "checkmark.circle")
                .font(.system(size: 18))
                .foregroundStyle(Theme.accent)
        }
        .padding(12)
        .frame(minHeight: 56)
        .background(Theme.card, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("이 위치로 정하기")
    }
}

/// "확인 안 된 장소 N곳 · 확인하기" → 하나씩 차례로 확인. 지도 카드 아래에 붙인다
struct UnconfirmedPlacesButton: View {
    let blocks: [Block]
    @State private var target: PlaceConfirmTarget?

    var body: some View {
        if !blocks.isEmpty {
            Button { target = PlaceConfirmTarget(blocks: blocks) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 14, weight: .semibold))
                    Text("확인 안 된 장소 \(blocks.count)곳")
                        .font(LVFont.sans(13, .semibold))
                    Spacer(minLength: 4)
                    Text("확인하기")
                        .font(LVFont.sans(13, .semibold))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Theme.record)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .background(Theme.record.opacity(0.08), in: .rect(cornerRadius: 10))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sheet(item: $target) { PlaceConfirmSheet(blocks: $0.blocks) }
        }
    }
}
