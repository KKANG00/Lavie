//
//  TripsTab.swift
//  Lavie
//
//  여행 목록: 연도별 타임라인. 세로선 위에 여행을 놓고, 카드마다 날마다 그날의 색 칸을 붙인다
//

import SwiftData
import SwiftUI

struct TripsTab: View {
    @Query(sort: \Trip.startDate, order: .reverse) private var trips: [Trip]
    @Query private var entries: [DayEntry]
    /// "아니에요"로 넘기면 다시 계산하도록
    @State private var dismissTick = 0
    @State private var showNewTrip = false
    @State private var path: [Trip] = []

    /// 아직 여행에 안 묶인 여행 같은 날 (가장 최근 구간)
    private var candidate: TripCandidate? {
        _ = dismissTick
        return TripCandidates.find(entries: entries, trips: trips).first
    }

    /// 연도별 (최근 연도 먼저, 연도 안에서는 늦게 시작한 여행 먼저)
    private var byYear: [(year: Int, trips: [Trip])] {
        let groups = Dictionary(grouping: trips) { Calendar.current.component(.year, from: $0.startDate) }
        return groups.keys.sorted(by: >).map { ($0, groups[$0]!) }
    }

    /// "여행 7번 · 다녀온 날 23일" (예정 여행은 세지 않는다)
    private var statsText: String {
        let done = trips.filter { $0.phase() != .upcoming }
        return "여행 \(done.count)번 · 다녀온 날 \(done.reduce(0) { $0 + $1.dayCount })일"
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if trips.isEmpty {
                        // 여행 같은 날이 있으면 자동 제안(C), 없으면 그림 + 한 줄(A)
                        if let candidate {
                            TripSuggestionCard(candidate: candidate) {
                                TripCandidates.dismiss(candidate)
                                dismissTick += 1
                            }
                            Button("직접 여행 만들기") { showNewTrip = true }
                                .buttonStyle(PrimaryButtonStyle())
                        } else {
                            TripsEmptyIntro { showNewTrip = true }
                        }
                    }
                    if !trips.isEmpty {
                        Text(statsText)
                            .font(LVFont.sans(13))
                            .foregroundStyle(Theme.muted)
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(byYear, id: \.year) { group in
                                VStack(alignment: .leading, spacing: 14) {
                                    HStack(spacing: 12) {
                                        Circle()
                                            .fill(Theme.ink)
                                            .frame(width: 10, height: 10)
                                            .padding(4)
                                            .background(Theme.background, in: .circle)
                                            .frame(width: TimelineRail.width)
                                        Text(String(group.year))
                                            .font(LVFont.mono(20, .medium))
                                            .foregroundStyle(Theme.ink)
                                    }
                                    ForEach(group.trips) { trip in
                                        NavigationLink(value: trip) { TripCard(trip: trip) }
                                            .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .background(alignment: .leading) {
                            Theme.border
                                .frame(width: 2)
                                .padding(.leading, TimelineRail.width / 2 - 1)
                                .padding(.top, 12)
                        }
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("여행")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("여행 만들기", systemImage: "plus") { showNewTrip = true }
                }
            }
            .navigationDestination(for: Trip.self) { TripDetailScreen(trip: $0) }
            .sheet(isPresented: $showNewTrip) {
                // 여행 같은 날이 있으면 기록된 날에서 고르기(B), 없으면 직접 입력(A)
                TripCreateSheet(candidate: candidate)
            }
        }
        #if DEBUG
        .onAppear {
            // 시뮬레이터 확인용: -LVNewTrip YES → 여행 만들기 시트
            if UserDefaults.standard.bool(forKey: "LVNewTrip") { showNewTrip = true }
            // 시뮬레이터 확인용: -LVOpenTrip YES → 지난 여행 상세
            if UserDefaults.standard.bool(forKey: "LVOpenTrip"), path.isEmpty,
               let trip = trips.first(where: { $0.phase() == .past && (UserDefaults.standard.string(forKey: "LVOpenTripTitle").map($0.title.contains) ?? true) }) {
                path = [trip]
            }
        }
        #endif
    }
}

private enum TimelineRail {
    /// 왼쪽 세로선 칸 너비
    static let width: CGFloat = 32
}

/// 타임라인 여행 카드: 왼쪽 점 + 제목 · 기간 · 날마다 그날의 색 칸. 예정 여행은 빈 점 · 점선 카드 · D-day
struct TripCard: View {
    let trip: Trip
    @Query private var entries: [DayEntry]

    init(trip: Trip) {
        self.trip = trip
        let start = trip.startDate, end = trip.endDate
        _entries = Query(filter: #Predicate<DayEntry> { $0.date >= start && $0.date <= end })
    }

    private var isUpcoming: Bool { trip.phase() == .upcoming }

    private var entriesByDate: [Date: DayEntry] {
        Dictionary(entries.filter { !$0.blocks.isEmpty }.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if isUpcoming {
                    Circle()
                        .strokeBorder(Theme.tripColor(trip), lineWidth: 2)
                        .background(Theme.background, in: .circle)
                } else {
                    Circle().fill(Theme.tripColor(trip))
                }
            }
            .frame(width: 12, height: 12)
            .frame(width: TimelineRail.width)
            .padding(.top, 16)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(trip.displayEmoji).font(.system(size: 20))
                    Text(trip.title)
                        .font(LVFont.sans(16, .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let tag {
                        Text(tag)
                            .font(LVFont.mono(13, .medium))
                            .foregroundStyle(Theme.tripColor(trip))
                    }
                }
                Text("\(trip.rangeText) · \(trip.durationText)")
                    .font(LVFont.mono(12))
                    .foregroundStyle(Theme.muted)
                dayStrip
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isUpcoming ? Theme.muted.opacity(0.5) : Theme.border,
                                  style: StrokeStyle(lineWidth: 1, dash: isUpcoming ? [4, 3] : []))
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// 날마다 한 칸: 기록한 날은 그날의 색, 아닌 날은 점선 빈칸
    private var dayStrip: some View {
        let byDate = entriesByDate
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 22, maximum: 22), spacing: 3)], alignment: .leading, spacing: 3) {
            ForEach(trip.days, id: \.self) { day in
                if let entry = byDate[day] {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(DayColor.color(for: entry))
                        .frame(width: 22, height: 22)
                } else {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Theme.muted.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                        .frame(width: 22, height: 22)
                }
            }
        }
        .accessibilityLabel("기록 \(byDate.count)/\(trip.dayCount)일")
    }

    /// 예정: D-day, 진행 중: "여행 중"
    private var tag: String? {
        switch trip.phase() {
        case .upcoming:
            let days = Calendar.current.dateComponents([.day], from: Date.now.startOfDay, to: trip.startDate).day ?? 0
            return "D-\(days)"
        case .ongoing: return "여행 중"
        case .past: return nil
        }
    }
}

/// 달력 등에서 쓰는 한 줄짜리 여행 행
struct TripRow: View {
    let trip: Trip

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(Theme.tripColor(trip)).frame(width: 8, height: 8)
            Text("\(trip.displayEmoji) \(trip.title)")
                .font(LVFont.sans(15, .medium))
                .foregroundStyle(Theme.ink)
            Spacer()
            Text(trip.rangeText)
                .font(LVFont.mono(12))
                .foregroundStyle(Theme.muted)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .card(padding: 14)
    }
}

#Preview {
    TripsTab()
        .environment(AppRouter())
        .modelContainer(SampleData.previewContainer)
}
