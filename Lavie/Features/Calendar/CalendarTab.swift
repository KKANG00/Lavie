//
//  CalendarTab.swift
//  Lavie
//
//  월간 달력: 날짜별 대표 기분 + 여행 기간 띠. 탭하면 그날 하루 보기로.
//

import SwiftData
import SwiftUI

struct CalendarTab: View {
    @Environment(AppRouter.self) private var router
    @Query private var entries: [DayEntry]
    @Query(sort: \Trip.startDate) private var trips: [Trip]
    @State private var month = Date.now.startOfMonth

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    private var entriesByDate: [Date: DayEntry] {
        Dictionary(entries.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private var monthTrips: [Trip] {
        let end = month.adding(months: 1).adding(days: -1)
        return trips.filter { $0.overlaps(start: month, end: end) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    monthHeader
                    grid
                    if !monthTrips.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "이번 달 여행")
                            ForEach(monthTrips) { trip in
                                NavigationLink(value: trip) { TripRow(trip: trip) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationDestination(for: Trip.self) { TripDetailScreen(trip: $0) }
            .simultaneousGesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    guard abs(value.translation.width) > 80,
                          abs(value.translation.width) > abs(value.translation.height) * 2 else { return }
                    shiftMonth(value.translation.width < 0 ? 1 : -1)
                }
            )
        }
    }

    private var monthHeader: some View {
        HStack {
            Text(month.koString("yyyy년 M월"))
                .font(LVFont.sans(22, .bold))
            Spacer()
            if !Calendar.current.isDate(month, equalTo: .now, toGranularity: .month) {
                Button("오늘") { withAnimation(.snappy) { month = Date.now.startOfMonth } }
                    .font(LVFont.sans(13, .semibold))
                    .foregroundStyle(Theme.ink2)
            }
            Button("이전 달", systemImage: "chevron.left") { shiftMonth(-1) }
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
            Button("다음 달", systemImage: "chevron.right") { shiftMonth(1) }
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
        }
        .foregroundStyle(Theme.ink)
    }

    private var grid: some View {
        VStack(spacing: 6) {
            LazyVGrid(columns: columns) {
                ForEach(Array(["일", "월", "화", "수", "목", "금", "토"].enumerated()), id: \.offset) { index, name in
                    Text(name)
                        .font(LVFont.sans(12))
                        .foregroundStyle(index == 0 ? Theme.record : Theme.muted)
                }
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(month.calendarGridDays.enumerated()), id: \.offset) { _, day in
                    if let day {
                        Button {
                            router.show(date: day)
                        } label: {
                            CalendarDayCell(
                                date: day,
                                mood: entriesByDate[day]?.mood?.emoji,
                                hasEntry: !(entriesByDate[day]?.blocks.isEmpty ?? true),
                                trip: trips.first { $0.contains(day) }
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: 64)
                    }
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(Theme.card, in: .rect(cornerRadius: Theme.radius))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.border))
    }

    private func shiftMonth(_ offset: Int) {
        withAnimation(.snappy) { month = month.adding(months: offset) }
    }
}

private struct CalendarDayCell: View {
    let date: Date
    let mood: String?
    let hasEntry: Bool
    let trip: Trip?

    var body: some View {
        VStack(spacing: 2) {
            Text(date.koString("d"))
                .font(LVFont.mono(12, date.isToday ? .medium : .regular))
                .foregroundStyle(date.isToday ? .white : Theme.ink2)
                .frame(width: 22, height: 22)
                .background(date.isToday ? Theme.ink : .clear, in: .circle)
            Text(mood ?? (hasEntry ? "•" : " "))
                .font(.system(size: mood == nil ? 12 : 20))
                .foregroundStyle(Theme.muted)
                .frame(height: 24)
            tripBand
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// 여행 기간을 칸 사이로 이어지는 띠로 그린다
    @ViewBuilder
    private var tripBand: some View {
        if let trip {
            let isStart = Calendar.current.isDate(date, inSameDayAs: trip.startDate)
            let isEnd = Calendar.current.isDate(date, inSameDayAs: trip.endDate)
            let weekday = Calendar.current.component(.weekday, from: date)
            UnevenRoundedRectangle(
                topLeadingRadius: isStart || weekday == 1 ? 3 : 0,
                bottomLeadingRadius: isStart || weekday == 1 ? 3 : 0,
                bottomTrailingRadius: isEnd || weekday == 7 ? 3 : 0,
                topTrailingRadius: isEnd || weekday == 7 ? 3 : 0
            )
            .fill(Theme.tripColor(trip))
            .frame(height: 5)
            .padding(.leading, isStart ? 6 : 0)
            .padding(.trailing, isEnd ? 6 : 0)
        } else {
            Color.clear.frame(height: 5)
        }
    }

    private var accessibilityText: String {
        var parts = [date.koString("M월 d일 EEEE")]
        if let mood { parts.append("기분 \(mood)") } else if !hasEntry { parts.append("기록 없음") }
        if let trip { parts.append("\(trip.title) 여행") }
        return parts.joined(separator: ", ")
    }
}

extension Date {
    var startOfMonth: Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: self))!
    }

    func adding(months: Int) -> Date {
        Calendar.current.date(byAdding: .month, value: months, to: self)!
    }

    /// 일요일 시작 7열 그리드. 앞쪽 빈칸은 nil.
    var calendarGridDays: [Date?] {
        let calendar = Calendar.current
        let first = startOfMonth
        let leading = calendar.component(.weekday, from: first) - 1
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        return Array(repeating: nil, count: leading) + (0..<count).map { first.adding(days: $0) }
    }
}

#Preview {
    CalendarTab()
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}
