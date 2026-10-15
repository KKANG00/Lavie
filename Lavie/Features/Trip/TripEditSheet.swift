//
//  TripEditSheet.swift
//  Lavie
//
//  여행 만들기/편집: 제목 · 이모지 · 기간 · 삭제. 기간이 겹치는 여행은 만들 수 없다.
//

import SwiftData
import SwiftUI

struct TripEditSheet: View {
    let trip: Trip?
    let defaultStart: Date

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var trips: [Trip]

    @State private var title = ""
    @State private var emoji = "✈️"
    @State private var startDate = Date.now
    @State private var endDate = Date.now
    @State private var confirmDelete = false

    private let emojis = ["✈️", "🌊", "🏔️", "🗼", "🚄", "🏕️", "🌸", "🍜", "🏝️", "🚗"]

    private var conflict: Trip? {
        trips.first { $0.id != trip?.id && $0.overlaps(start: startDate, end: endDate) }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && conflict == nil && startDate.startOfDay <= endDate.startOfDay
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("제목") {
                    TextField("예: 부산 2박 3일", text: $title)
                }
                Section("대표 이모지") {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(emojis, id: \.self) { item in
                                Button {
                                    emoji = item
                                } label: {
                                    Text(item)
                                        .font(.system(size: 26))
                                        .frame(width: 46, height: 46)
                                        .background(emoji == item ? Theme.chip : .clear, in: .rect(cornerRadius: 10))
                                        .overlay {
                                            if emoji == item {
                                                RoundedRectangle(cornerRadius: 10).stroke(Theme.ink2, lineWidth: 1.5)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
                Section {
                    DatePicker("시작", selection: $startDate, displayedComponents: .date)
                    DatePicker("끝", selection: $endDate, in: startDate..., displayedComponents: .date)
                } header: {
                    Text("기간")
                } footer: {
                    if let conflict {
                        Text("‘\(conflict.title)’(\(conflict.rangeText))과 기간이 겹쳐요. 하루는 여행 하나에만 속할 수 있어요.")
                            .foregroundStyle(Theme.record)
                    } else {
                        Text(durationText)
                    }
                }
                if trip != nil {
                    Section {
                        Button("여행 삭제", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("여행을 지워도 하루 기록은 남아요.")
                    }
                }
            }
            .navigationTitle(trip == nil ? "여행 만들기" : "여행 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save).disabled(!canSave)
                }
            }
            .confirmationDialog("이 여행을 삭제할까요?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("삭제", role: .destructive) {
                    if let trip { modelContext.delete(trip) }
                    dismiss()
                }
            }
            .onChange(of: startDate) { _, new in
                if endDate < new { endDate = new }
            }
        }
        .onAppear {
            if let trip {
                title = trip.title
                emoji = trip.displayEmoji
                startDate = trip.startDate
                endDate = trip.endDate
            } else {
                startDate = defaultStart.startOfDay
                endDate = defaultStart.startOfDay
            }
        }
    }

    private var durationText: String {
        let days = (Calendar.current.dateComponents([.day], from: startDate.startOfDay, to: endDate.startOfDay).day ?? 0) + 1
        return days == 1 ? "당일치기" : "\(days - 1)박 \(days)일"
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespaces)
        if let trip {
            trip.title = cleanTitle
            trip.emoji = emoji
            trip.startDate = startDate.startOfDay
            trip.endDate = endDate.startOfDay
        } else {
            modelContext.insert(Trip(title: cleanTitle, emoji: emoji, startDate: startDate, endDate: endDate))
        }
        dismiss()
    }
}
