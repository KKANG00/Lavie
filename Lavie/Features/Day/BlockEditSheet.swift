//
//  BlockEditSheet.swift
//  Lavie
//
//  블록 편집: 내용 · 시간대 · 종류 · 장소 · 사람 · 사진 · 삭제
//

import SwiftData
import SwiftUI

struct BlockEditSheet: View {
    let target: BlockEditTarget
    let date: Date

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var entries: [DayEntry]

    @State private var text = ""
    @State private var slot: Slot = .morning
    @State private var kind: BlockKind = .activity
    @State private var foodName = ""
    @State private var placeName = ""
    @State private var people: [String] = []
    @State private var newPerson = ""
    @State private var photos: [PhotoRef] = []
    @State private var confirmDelete = false
    @State private var placeTarget: PlaceConfirmTarget?

    init(target: BlockEditTarget, date: Date) {
        self.target = target
        self.date = date.startOfDay
        let day = date.startOfDay
        _entries = Query(filter: #Predicate<DayEntry> { $0.date == day })
    }

    private var existing: Block? {
        if case .existing(let block) = target { return block }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("내용") {
                    TextField("무엇을 했나요?", text: $text, axis: .vertical)
                        .lineLimit(2...5)
                }

                Section("언제") {
                    Picker("시간대", selection: $slot) {
                        ForEach(Slot.allCases) { Text($0.shortTitle).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("종류") {
                    Picker("종류", selection: $kind) {
                        ForEach(BlockKind.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if kind == .meal {
                        TextField("음식 이름", text: $foodName)
                    }
                }

                Section {
                    TextField("장소 이름", text: $placeName)
                    if let block = existing, let place = block.place, place.name == placeName {
                        Button { placeTarget = PlaceConfirmTarget(blocks: [block]) } label: {
                            if place.needsConfirmation {
                                Label("지도에서 위치 확인이 필요해요", systemImage: "exclamationmark.circle")
                                    .foregroundStyle(Theme.record)
                            } else if place.isOffMap {
                                Label("지도에서 뺀 장소예요", systemImage: "mappin.slash")
                                    .foregroundStyle(Theme.ink2)
                            } else {
                                Label("지도에서 위치 바꾸기", systemImage: "mappin.and.ellipse")
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        .font(LVFont.sans(14))
                    }
                } header: {
                    Text("장소")
                } footer: {
                    Text("이름을 바꾸면 저장할 때 지도에서 위치를 다시 찾아요.")
                }

                Section("함께한 사람") {
                    if !people.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(people, id: \.self) { name in
                                Button {
                                    people.removeAll { $0 == name }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(name)
                                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                                    }
                                    .font(LVFont.sans(13))
                                    .foregroundStyle(Theme.personFg)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Theme.personBg, in: .capsule)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(name) 빼기")
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    HStack {
                        TextField("이름 추가", text: $newPerson)
                            .onSubmit(addPerson)
                        Button("추가", action: addPerson)
                            .disabled(newPerson.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                BlockPhotoPicker(date: date, photos: $photos)

                if existing != nil {
                    Section {
                        Button("블록 삭제", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(existing == nil ? "블록 추가" : "블록 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .sheet(item: $placeTarget) { PlaceConfirmSheet(blocks: $0.blocks) }
            .confirmationDialog("이 블록을 삭제할까요?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("삭제", role: .destructive, action: deleteBlock)
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        switch target {
        case .existing(let block):
            text = block.text
            slot = block.slot
            kind = block.kind
            foodName = block.foodName ?? ""
            placeName = block.place?.name ?? ""
            people = block.people.map(\.name)
            photos = block.photos
        case .new(let newSlot):
            slot = newSlot
            kind = newSlot.defaultKind
        }
    }

    private func addPerson() {
        let name = newPerson.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !people.contains(name) else { return }
        people.append(name)
        newPerson = ""
    }

    private func save() {
        addPerson()
        let block = existing ?? Block(slot: slot, text: "")
        block.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        block.slot = slot
        block.kind = kind
        block.foodName = kind == .meal && !foodName.isEmpty ? foodName : nil
        block.people = people.map(Person.init(name:))
        block.photos = photos
        Task { await PhotoLibrary.fillThumbnails(in: [block]) }
        block.source = .user

        let trimmedPlace = placeName.trimmingCharacters(in: .whitespaces)
        if trimmedPlace.isEmpty {
            block.place = nil
        } else if block.place?.name != trimmedPlace {
            // 이름이 바뀌면 좌표를 다시 찾는다 (저장 뒤 PlaceLocator)
            block.place = Place(name: trimmedPlace, confirmed: false)
        }
        block.needsReview = block.place?.needsConfirmation ?? false

        if existing == nil {
            let entry = entries.first ?? {
                let new = DayEntry(date: date)
                modelContext.insert(new)
                return new
            }()
            block.order = (entry.blocks.map(\.order).max() ?? -1) + 1
            entry.blocks.append(block)
            entry.touch()
        } else {
            block.day?.touch()
        }
        if let day = block.day { PlaceLocator.shared.enqueue([day]) }
        dismiss()
    }

    private func deleteBlock() {
        guard let block = existing else { return }
        let entry = block.day
        entry?.blocks.removeAll { $0.id == block.id }
        modelContext.delete(block)
        entry?.touch()
        dismiss()
    }
}
