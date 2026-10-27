//
//  TripEditSheet.swift
//  Lavie
//
//  여행 만들기/편집 (디자인 "여행 만들기" A): 이름 + 이모지, 시작 · 끝 칸, 기간 달력(기록 있는 날 점), 삭제.
//  기간이 겹치는 여행은 만들 수 없다.
//

import SwiftData
import SwiftUI

struct TripEditSheet: View {
    let trip: Trip?
    let defaultStart: Date
    /// 여행을 지운 뒤 (상세 화면이 목록으로 돌아가도록)
    var onDelete: (() -> Void)?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var trips: [Trip]
    @Query private var entries: [DayEntry]

    @State private var title = ""
    @State private var emoji = "✈️"
    @State private var startDate = Date.now
    @State private var endDate = Date.now
    /// 달력을 누르면 끝 날짜를 고르는 중인지
    @State private var pickingEnd = false
    @State private var month = Date.now
    @State private var confirmDelete = false

    private let emojis = ["✈️", "🌊", "🏔️", "🗼", "🚄", "🏕️", "🌸", "🍜", "🏝️", "🚗"]

    private var conflict: Trip? {
        trips.first { $0.id != trip?.id && $0.overlaps(start: startDate, end: endDate) }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && conflict == nil && startDate.startOfDay <= endDate.startOfDay
    }

    private var recordedDays: Set<Date> {
        Set(entries.filter { !$0.isDeleted && !$0.isEmpty }.map { $0.date.startOfDay })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("이름").font(LVFont.sans(13, .semibold)).foregroundStyle(Theme.muted)
                    nameField.padding(.top, -6)
                    HStack(spacing: 8) {
                        dateCard("시작", startDate, active: !pickingEnd) { pickingEnd = false; month = startDate }
                        dateCard("끝", endDate, active: pickingEnd) { pickingEnd = true; month = endDate }
                    }
                    TripRangeCalendar(month: $month, start: startDate, end: endDate, recorded: recordedDays, pick: pick)
                    footer
                    if trip != nil {
                        VStack(alignment: .leading, spacing: 6) {
                            Button("여행 삭제", role: .destructive) { confirmDelete = true }
                                .font(LVFont.sans(15, .semibold))
                            Text("여행을 지워도 하루 기록은 남아요.")
                                .font(LVFont.sans(12))
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(.top, 12)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .background(Theme.background)
            .navigationTitle(trip == nil ? "새 여행" : "여행 편집")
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
                    onDelete?()
                    dismiss()
                }
            }
        }
        .onAppear {
            if let trip {
                title = trip.title
                emoji = trip.displayEmoji
                startDate = trip.startDate.startOfDay
                endDate = trip.endDate.startOfDay
            } else {
                startDate = defaultStart.startOfDay
                endDate = defaultStart.startOfDay
            }
            month = startDate
        }
    }

    private var nameField: some View {
        HStack(spacing: 4) {
            Menu {
                ForEach(emojis, id: \.self) { item in
                    Button(item) { emoji = item }
                }
            } label: {
                Text(emoji).font(.system(size: 22))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("이모지 고르기")
            TextField("예: 부산 2박 3일", text: $title)
                .font(LVFont.sans(17))
                .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 52)
        .background(Theme.card, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
    }

    private func dateCard(_ label: String, _ date: Date, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(LVFont.sans(12, .semibold)).foregroundStyle(Theme.muted)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(date.koString("M.d")).font(LVFont.mono(17, .medium)).foregroundStyle(Theme.ink)
                    Text(date.koString("E")).font(LVFont.sans(14)).foregroundStyle(Theme.ink2)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(active ? Theme.accent : Theme.border, lineWidth: active ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) \(date.koString("M월 d일 E요일"))")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var footer: some View {
        Group {
            if let conflict {
                Text("‘\(conflict.title)’(\(conflict.rangeText))과 기간이 겹쳐요. 하루는 여행 하나에만 속할 수 있어요.")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.record)
            } else {
                HStack {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.line).frame(width: 5, height: 5)
                        Text("기록이 있는 날")
                    }
                    .foregroundStyle(Theme.muted)
                    Spacer()
                    Text("\(durationText) · 기록 \(recordedCount)/\(dayCount)일")
                        .font(LVFont.sans(13, .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .font(LVFont.sans(13))
            }
        }
    }

    private var dayCount: Int {
        (Calendar.current.dateComponents([.day], from: startDate.startOfDay, to: endDate.startOfDay).day ?? 0) + 1
    }

    private var recordedCount: Int {
        let recorded = recordedDays
        return (0..<max(dayCount, 0)).filter { offset in
            Calendar.current.date(byAdding: .day, value: offset, to: startDate.startOfDay).map { recorded.contains($0) } ?? false
        }.count
    }

    private var durationText: String {
        dayCount == 1 ? "당일치기" : "\(dayCount - 1)박 \(dayCount)일"
    }

    /// 시작을 고르면 끝으로 넘어가고, 끝을 시작보다 앞으로 누르면 시작이 바뀐다
    private func pick(_ day: Date) {
        if pickingEnd {
            if day < startDate {
                startDate = day
            } else {
                endDate = day
                pickingEnd = false
            }
        } else {
            startDate = day
            if endDate < day { endDate = day }
            pickingEnd = true
        }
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

/// 한 달 달력: 고른 기간 띠, 기록 있는 날 점, 오늘 테두리. 아직 오지 않은 날은 고를 수 없다.
private struct TripRangeCalendar: View {
    @Binding var month: Date
    let start: Date
    let end: Date
    let recorded: Set<Date>
    var pick: (Date) -> Void

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        return calendar
    }

    private var firstOfMonth: Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: month)) ?? month.startOfDay
    }

    private var isCurrentMonth: Bool {
        calendar.isDate(firstOfMonth, equalTo: .now, toGranularity: .month)
    }

    /// 앞 빈칸은 nil
    private var cells: [Date?] {
        let first = firstOfMonth
        let blanks = calendar.component(.weekday, from: first) - 1
        let count = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        return Array(repeating: nil, count: blanks) + (0..<count).map { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(firstOfMonth.koString("yyyy년 M월")).font(LVFont.sans(15, .semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
                    .accessibilityLabel("이전 달")
                Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
                    .disabled(isCurrentMonth)
                    .accessibilityLabel("다음 달")
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)

            let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) { weekday in
                    Text(weekday).font(LVFont.sans(12)).foregroundStyle(Theme.muted).frame(height: 24)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day { dayCell(day) } else { Color.clear.frame(height: 44) }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(Theme.card, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
    }

    private func dayCell(_ day: Date) -> some View {
        let lo = start.startOfDay, hi = end.startOfDay
        let inRange = day >= lo && day <= hi
        let isEdge = day == lo || day == hi
        let isToday = calendar.isDateInToday(day)
        let future = day > Date.now.startOfDay
        let number = calendar.component(.day, from: day)
        return Button { pick(day) } label: {
            ZStack {
                if inRange && lo != hi {
                    UnevenRoundedRectangle(topLeadingRadius: day == lo ? 22 : 0, bottomLeadingRadius: day == lo ? 22 : 0,
                                           bottomTrailingRadius: day == hi ? 22 : 0, topTrailingRadius: day == hi ? 22 : 0)
                        .fill(Theme.accent.opacity(0.14))
                }
                if isEdge {
                    Circle().fill(Theme.accent).frame(width: 38, height: 38)
                } else if isToday {
                    Circle().stroke(Theme.ink, lineWidth: 1.5).frame(width: 36, height: 36)
                }
                Text("\(number)")
                    .font(LVFont.sans(15, isEdge || isToday ? .semibold : .regular))
                    .foregroundStyle(isEdge ? .white : future ? Theme.line : Theme.ink)
                if !isEdge && recorded.contains(day) {
                    Circle().fill(Theme.line).frame(width: 4, height: 4).offset(y: 13)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(day.koString("M월 d일 E요일") + (recorded.contains(day) ? ", 기록 있음" : ""))
        .accessibilityAddTraits(isEdge ? .isSelected : [])
    }

    private func shift(_ months: Int) {
        if let next = calendar.date(byAdding: .month, value: months, to: firstOfMonth) { month = next }
    }
}
