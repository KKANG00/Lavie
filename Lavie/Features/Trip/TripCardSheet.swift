//
//  TripCardSheet.swift
//  Lavie
//
//  여행 카드 만들기 (라비 플러스): 모양 A · B · C, 크기 스토리 · 피드, 사진첩에 저장 · 공유.
//  지도 · 사진을 먼저 불러온 뒤 그린다.
//

import Photos
import SwiftUI

struct TripCardSheet: View {
    let trip: Trip
    let entries: [DayEntry]
    let stops: [RouteStop]

    @Environment(\.dismiss) private var dismiss
    @State private var style: TripCardStyle = .a
    @State private var size: ShareSize = .story
    @State private var content: TripCardContent?
    @State private var rendered: UIImage?
    @State private var toast: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    preview
                    section("모양") {
                        HStack(spacing: 8) {
                            ForEach(TripCardStyle.allCases) { option in
                                Button { style = option } label: {
                                    Text("\(option.rawValue.uppercased()) · \(option.title)")
                                        .font(LVFont.sans(13, style == option ? .semibold : .regular))
                                        .foregroundStyle(style == option ? Theme.onInk : Theme.ink2)
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                        .background(style == option ? Theme.ink : Theme.card, in: .capsule)
                                        .overlay(Capsule().stroke(style == option ? .clear : Theme.border))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(style == option ? .isSelected : [])
                            }
                        }
                    }
                    section("크기") {
                        Picker("크기", selection: $size) {
                            ForEach(ShareSize.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) { actions }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Text("여행 카드").font(LVFont.sans(16, .semibold))
                        PlusBadge()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast)
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.onInk)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(Theme.ink, in: .capsule)
                        .padding(.top, 4)
                        .task(id: toast) {
                            try? await Task.sleep(for: .seconds(2.5))
                            self.toast = nil
                        }
                }
            }
        }
        .task {
            var made = TripCardContent.make(trip: trip, entries: entries)
            await TripCardRenderer.loadMap(into: &made, stops: stops)
            await TripCardRenderer.loadPhotos(into: &made, entries: entries)
            content = made
            render()
            #if DEBUG
            debugExport(made)
            #endif
        }
        .onChange(of: style) { render() }
        .onChange(of: size) { render() }
    }

    private func render() {
        guard let content else { return }
        rendered = TripCardRenderer.render(content, style: style, size: size)
    }

    private var preview: some View {
        Group {
            if let rendered {
                Image(uiImage: rendered).resizable().scaledToFit()
            } else {
                Theme.chip.overlay(ProgressView()).aspectRatio(size.canvas, contentMode: .fit)
            }
        }
        .frame(height: size == .story ? 400 : 300)
        .clipShape(.rect(cornerRadius: 14))
        .shadow(color: Theme.ink.opacity(0.10), radius: 12, y: 6)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("여행 카드 미리보기")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(LVFont.sans(15, .semibold)).foregroundStyle(Theme.ink)
            content()
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button { save() } label: {
                Label("사진첩에 저장", systemImage: "square.and.arrow.down")
                    .font(LVFont.sans(15, .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Theme.card, in: .capsule)
                    .overlay(Capsule().stroke(Theme.border))
            }
            .disabled(rendered == nil || isSaving)
            if let rendered {
                ShareLink(item: Image(uiImage: rendered), preview: SharePreview(trip.title, image: Image(uiImage: rendered))) {
                    Label("공유하기", systemImage: "square.and.arrow.up")
                        .font(LVFont.sans(15, .semibold))
                        .foregroundStyle(Theme.onInk)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Theme.ink, in: .capsule)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Theme.background)
    }

    private func save() {
        guard let rendered else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                toast = "설정에서 사진 추가를 허용해 주세요"
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.creationRequestForAsset(from: rendered)
                }
                toast = "사진첩에 저장했어요"
            } catch {
                toast = "사진첩에 저장하지 못했어요"
            }
        }
    }

    #if DEBUG
    /// 시뮬레이터 확인용: -LVTripCard YES → /tmp/claude-501/trip-card/에 A · B · C × 스토리 · 피드 PNG
    private func debugExport(_ content: TripCardContent) {
        guard UserDefaults.standard.bool(forKey: "LVTripCard") else { return }
        let dir = URL(fileURLWithPath: "/tmp/claude-501/trip-card")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for style in TripCardStyle.allCases {
            for size in ShareSize.allCases {
                guard let data = TripCardRenderer.render(content, style: style, size: size)?.pngData() else { continue }
                try? data.write(to: dir.appending(path: "\(style.rawValue)-\(size.rawValue).png"))
            }
        }
    }
    #endif
}

/// 작은 "라비 플러스" 표시
struct PlusBadge: View {
    var body: some View {
        Text("라비 플러스")
            .font(LVFont.sans(10, .semibold))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Theme.accent.opacity(0.12), in: .capsule)
    }
}
