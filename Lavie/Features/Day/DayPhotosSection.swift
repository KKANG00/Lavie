//
//  DayPhotosSection.swift
//  Lavie
//
//  하루 보기 하단 "그날 사진": 그날 찍은 사진 보관함. 붙은 사진은 ✓, 탭하면 블록에 붙인다.
//

import PhotosUI
import SwiftUI

struct DayPhotosSection: View {
    @Bindable var entry: DayEntry
    @State private var access = PhotoLibrary.access
    @State private var photos: [PhotoRef] = []
    @State private var target: PhotoRef?

    private var attachedIDs: Set<String> {
        Set(entry.blocks.flatMap(\.photos).map(\.localIdentifier))
    }

    private var unattached: [PhotoRef] {
        photos.filter { !attachedIDs.contains($0.localIdentifier) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "오늘의 사진", trailing: access.canRead ? "\(photos.count)장" : nil)
            switch access {
            case .notDetermined:
                Button {
                    Task {
                        access = await PhotoLibrary.requestAccess()
                        reload()
                    }
                } label: {
                    Label("오늘의 사진 불러오기", systemImage: "photo.on.rectangle")
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.ink2)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.card, in: .rect(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
                }
            case .denied:
                Text("사진 권한이 꺼져 있어요. 설정 앱에서 허용하면 오늘의 사진을 붙일 수 있어요.")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
            case .granted, .limited:
                if photos.isEmpty {
                    Text(access == .limited ? "허용한 사진 중 이날 찍은 사진이 없어요." : "이날 찍은 사진이 없어요.")
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.muted)
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(photos, id: \.localIdentifier) { photo in
                                let isAttached = attachedIDs.contains(photo.localIdentifier)
                                Button { target = photo } label: {
                                    PhotoThumb(photo: photo, size: 76)
                                        .overlay(alignment: .topTrailing) {
                                            if isAttached {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 18))
                                                    .foregroundStyle(Theme.onInk, Theme.ink)
                                                    .padding(4)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(photo.takenAt.koString("HH시 mm분")) 사진\(isAttached ? ", 블록에 붙음" : ", 블록에 붙이기")")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    if !unattached.isEmpty, !entry.blocks.isEmpty {
                        Button("남은 사진 \(unattached.count)장 자동으로 붙이기") {
                            Task { await autoAttach() }
                        }
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(Theme.accent)
                    }
                    if access == .limited {
                        Text("일부 사진만 허용돼 있어요. 설정 앱에서 바꿀 수 있어요.")
                            .font(LVFont.sans(12))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        }
        .onAppear(perform: reload)
        .onChange(of: entry.date) { reload() }
        .onPermissionsChange(perform: reload)
        .confirmationDialog("어느 블록에 붙일까요?", isPresented: .constant(target != nil), titleVisibility: .visible, presenting: target) { photo in
            ForEach(entry.orderedBlocks.filter { !$0.photos.contains { $0.localIdentifier == photo.localIdentifier } }) { block in
                Button("\(block.slot.shortTitle) · \(block.text)") {
                    Task { await attach(photo, to: block) }
                }
            }
            if let owner = entry.blocks.first(where: { $0.photos.contains { $0.localIdentifier == photo.localIdentifier } }) {
                Button("블록에서 빼기", role: .destructive) {
                    owner.photos.removeAll { $0.localIdentifier == photo.localIdentifier }
                    entry.touch()
                    target = nil
                }
            }
            Button("취소", role: .cancel) { target = nil }
        }
    }

    private func reload() {
        access = PhotoLibrary.access
        photos = PhotoLibrary.dayPhotos(for: entry.date)
    }

    private func attach(_ photo: PhotoRef, to block: Block) async {
        let withThumb = await PhotoLibrary.withThumbnails([photo])
        // 다른 블록에 붙어 있었다면 옮긴다
        for other in entry.blocks { other.photos.removeAll { $0.localIdentifier == photo.localIdentifier } }
        block.photos.append(contentsOf: withThumb)
        entry.touch()
        target = nil
    }

    private func autoAttach() async {
        PhotoMatcher.attach(unattached, to: entry.blocks)
        await PhotoLibrary.fillThumbnails(in: entry.blocks)
        entry.touch()
    }
}

/// 블록 편집에서 사진 고르기: 그날 사진 + 사진첩(다른 날)
struct BlockPhotoPicker: View {
    let date: Date
    @Binding var photos: [PhotoRef]
    @State private var dayPhotos: [PhotoRef] = []
    @State private var access = PhotoLibrary.access
    @State private var pickerItems: [PhotosPickerItem] = []

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        Section {
            if !photos.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(photos, id: \.localIdentifier) { photo in
                            PhotoThumb(photo: photo, size: 72)
                                .overlay(alignment: .topTrailing) {
                                    Button {
                                        photos.removeAll { $0.localIdentifier == photo.localIdentifier }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 20))
                                            .foregroundStyle(Theme.onInk, Theme.ink.opacity(0.8))
                                            .padding(2)
                                    }
                                    .accessibilityLabel("사진 빼기")
                                }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }

            if access.canRead, !dayPhotos.isEmpty {
                Text("오늘의 사진")
                    .font(LVFont.sans(12))
                    .foregroundStyle(Theme.muted)
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(dayPhotos, id: \.localIdentifier) { photo in
                        let selected = photos.contains { $0.localIdentifier == photo.localIdentifier }
                        Button {
                            if selected {
                                photos.removeAll { $0.localIdentifier == photo.localIdentifier }
                            } else {
                                photos.append(photo)
                            }
                        } label: {
                            PhotoThumb(photo: photo, size: 72)
                                .opacity(selected ? 0.5 : 1)
                                .overlay {
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 22))
                                            .foregroundStyle(Theme.onInk, Theme.ink)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if access == .notDetermined {
                Button("오늘의 사진 불러오기") {
                    Task {
                        access = await PhotoLibrary.requestAccess()
                        dayPhotos = PhotoLibrary.dayPhotos(for: date)
                    }
                }
            }

            PhotosPicker(selection: $pickerItems, matching: .images, photoLibrary: .shared()) {
                Label("사진첩에서 추가", systemImage: "photo.badge.plus")
            }
        } header: {
            Text("사진")
        } footer: {
            Text("원본은 복사하지 않고 사진첩의 사진을 연결해요.")
        }
        .onAppear { dayPhotos = PhotoLibrary.dayPhotos(for: date) }
        .onPermissionsChange {
            access = PhotoLibrary.access
            dayPhotos = PhotoLibrary.dayPhotos(for: date)
        }
        .onChange(of: pickerItems) { _, items in
            let ids = items.compactMap(\.itemIdentifier)
            let picked = PhotoLibrary.photoRefs(for: ids)
                .filter { new in !photos.contains { $0.localIdentifier == new.localIdentifier } }
            photos.append(contentsOf: picked)
            pickerItems = []
        }
    }
}
