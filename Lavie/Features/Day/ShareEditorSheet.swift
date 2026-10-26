//
//  ShareEditorSheet.swift
//  Lavie
//
//  하루 공유하기: 미리보기 + 템플릿 · 크기 · 배경 · 넣을 것 → 공유하기 / 사진첩에 저장.
//  디자인 시안 ShareEditor를 줄인 것. 인스타그램은 공유 시트에서 고른다 (스토리 직접 열기는 Meta 앱 ID가 필요해 빼 둠).
//

import Photos
import SwiftUI

struct ShareEditorSheet: View {
    let entry: DayEntry
    @Environment(\.dismiss) private var dismiss
    @State private var options = ShareOptions()
    @State private var artwork: UIImage?
    @State private var artworkLoaded = false
    /// 그날 경로 지도 (좌표 있는 장소가 있을 때만 → 지도 템플릿)
    @State private var map: UIImage?
    @State private var rendered: UIImage?
    @State private var toast: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    preview
                    if map != nil {
                        section("템플릿") {
                            Picker("템플릿", selection: $options.template) {
                                ForEach(ShareTemplate.allCases) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                    section("크기") {
                        Picker("크기", selection: $options.size) {
                            ForEach(ShareSize.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    section("배경") { backgroundPicker }
                    section("넣을 것", note: "쓴 글 원문은 넣지 않아요") { includeToggles }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) { actions }
            .navigationTitle("하루 카드")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기", systemImage: "xmark") { dismiss() }
                }
                // 아직 다듬는 중인 기능이라 베타로 표시
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Text("하루 카드").font(LVFont.sans(16, .semibold))
                        BetaBadge()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .overlay(alignment: .top) {
                if let toast {
                    Label(toast, systemImage: toast == "사진첩에 저장했어요" ? "checkmark" : "exclamationmark.circle")
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.onInk)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(Theme.ink, in: .capsule)
                        .padding(.top, 4)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .task(id: toast) {
                            try? await Task.sleep(for: .seconds(2.5))
                            withAnimation(.snappy) { self.toast = nil }
                        }
                        .onAppear { AccessibilityNotification.Announcement(toast).post() }
                }
            }
            .animation(.snappy, value: toast)
        }
        // 앨범아트를 먼저 받아 둔다 (그날의 색 · 아트가 아직 없으면 채운 뒤)
        .task {
            await DayColor.fillIfNeeded(entry)
            artwork = await ShareCardRenderer.artwork(for: entry.song?.artworkURL)
            map = await ShareCardRenderer.dayMap(for: entry)
            artworkLoaded = true
            render()
            #if DEBUG
            ShareCardRenderer.debugExport(entry: entry, artwork: artwork, map: map)
            #endif
        }
        .onChange(of: options) { render() }
    }

    private func render() {
        guard artworkLoaded else { return }
        rendered = ShareCardRenderer.render(ShareCardContent.make(entry: entry, options: options, artwork: artwork, map: map), options: options)
    }

    // MARK: - 미리보기

    private var preview: some View {
        VStack(spacing: 8) {
            Group {
                if let rendered {
                    Image(uiImage: rendered)
                        .resizable()
                        .scaledToFit()
                } else {
                    Theme.chip.overlay(ProgressView())
                        .aspectRatio(options.size.canvas, contentMode: .fit)
                }
            }
            .frame(height: options.size == .story ? 400 : 300)
            .clipShape(.rect(cornerRadius: 12))
            .shadow(color: Theme.ink.opacity(0.10), radius: 16, y: 12)
            .accessibilityLabel("카드 미리보기")
            Text(options.size.pixelText)
                .font(LVFont.mono(11))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: options.size)
    }

    // MARK: - 고르기

    private func section<Content: View>(_ title: String, note: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Text(title).font(LVFont.sans(13, .semibold)).foregroundStyle(Theme.ink2)
                if let note {
                    Text("· \(note)").font(LVFont.sans(12)).foregroundStyle(Theme.muted)
                }
            }
            content()
        }
    }

    private var backgroundPicker: some View {
        HStack(spacing: 10) {
            ForEach(ShareBackground.allCases) { background in
                let selected = options.background == background
                Button { options.background = background } label: {
                    Circle()
                        .fill(background.color(day: DayColor.color(for: entry)))
                        .overlay(Circle().stroke(Theme.border))
                        .overlay {
                            if background == .dayColor {
                                Image(systemName: "drop.fill").font(.system(size: 11)).foregroundStyle(Theme.ink2)
                            }
                        }
                        .frame(width: 34, height: 34)
                        // 카드는 늘 밝은 화면으로 그리므로 색 견본도 밝은 화면 색으로
                        .environment(\.colorScheme, .light)
                        .padding(3)
                        .overlay(Circle().stroke(selected ? Theme.ink : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(background.label)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var includeToggles: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], alignment: .leading, spacing: 8) {
            toggleChip("기분", "face.smiling", $options.showsMood)
            toggleChip("날씨", "cloud.sun", $options.showsWeather)
            if options.template == .simple {
                toggleChip("음악", "music.note", $options.showsSong)
            }
        }
    }

    private func toggleChip(_ title: String, _ icon: String, _ isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: isOn.wrappedValue ? "checkmark" : icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title).font(LVFont.sans(13, .medium))
            }
            .foregroundStyle(isOn.wrappedValue ? Theme.onInk : Theme.ink2)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(isOn.wrappedValue ? Theme.ink : Theme.card, in: .capsule)
            .overlay(Capsule().stroke(isOn.wrappedValue ? .clear : Theme.border))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn.wrappedValue ? "넣음" : "뺌")
    }

    // MARK: - 공유 · 저장

    private var actions: some View {
        HStack(spacing: 10) {
            Button(action: save) {
                Label("사진첩에 저장", systemImage: "square.and.arrow.down")
                    .font(LVFont.sans(15, .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Theme.card, in: .capsule)
                    .overlay(Capsule().stroke(Theme.border))
            }
            .buttonStyle(.plain)
            .disabled(rendered == nil || isSaving)

            if let rendered {
                let image = Image(uiImage: rendered)
                ShareLink(item: image, preview: SharePreview(entry.date.koString("M월 d일의 하루"), image: image)) {
                    Label("공유하기", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(PrimaryButtonStyle())
            } else {
                Button {} label: { Label("공유하기", systemImage: "square.and.arrow.up") }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(true)
                    .opacity(0.5)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Theme.background)
    }

    /// 사진 추가 권한만 받는다 (사진첩 읽기와 따로)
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
}

/// 작은 "베타" 표시 (아직 다듬는 중인 기능)
struct BetaBadge: View {
    var body: some View {
        Text("베타")
            .font(LVFont.sans(10, .semibold))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Theme.accent.opacity(0.12), in: .capsule)
    }
}
