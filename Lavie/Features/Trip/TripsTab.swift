//
//  TripsTab.swift
//  Lavie
//
//  여행 목록: 진행 중 · 예정 · 지난 여행
//

import SwiftData
import SwiftUI

struct TripsTab: View {
    @Query(sort: \Trip.startDate, order: .reverse) private var trips: [Trip]
    @State private var showNewTrip = false
    @State private var path: [Trip] = []

    private var grouped: [(Trip.Phase, [Trip])] {
        let groups = Dictionary(grouping: trips) { $0.phase() }
        return groups.keys.sorted().map { phase in
            // 예정은 가까운 순, 나머지는 최근 순
            let list = groups[phase]!
            return (phase, phase == .upcoming ? list.sorted { $0.startDate < $1.startDate } : list)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if trips.isEmpty {
                        EmptyStateCard(
                            icon: "suitcase",
                            title: "아직 여행이 없어요",
                            message: "여행을 만들면 그 기간의 하루들이\n한곳에 모여요."
                        )
                        Button("여행 만들기") { showNewTrip = true }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                    ForEach(grouped, id: \.0) { phase, list in
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: phase.title)
                            ForEach(list) { trip in
                                NavigationLink(value: trip) { TripCard(trip: trip) }
                                    .buttonStyle(.plain)
                            }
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
                TripEditSheet(trip: nil, defaultStart: .now)
            }
        }
        #if DEBUG
        .onAppear {
            // 시뮬레이터 확인용: -LVOpenTrip YES → 지난 여행 상세
            if UserDefaults.standard.bool(forKey: "LVOpenTrip"), path.isEmpty,
               let trip = trips.first(where: { $0.phase() == .past }) {
                path = [trip]
            }
        }
        #endif
    }
}

/// 여행 목록 카드: 대표 사진 · 제목 · 기간 · 기록한 날 수
struct TripCard: View {
    let trip: Trip
    @Query private var entries: [DayEntry]

    init(trip: Trip) {
        self.trip = trip
        let start = trip.startDate, end = trip.endDate
        _entries = Query(filter: #Predicate<DayEntry> { $0.date >= start && $0.date <= end })
    }

    private var recordedDays: Int { entries.filter { !$0.blocks.isEmpty }.count }
    private var coverPhoto: PhotoRef? { entries.sorted { $0.date < $1.date }.lazy.flatMap(\.photos).first }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Theme.tripColor(trip).opacity(0.12))
                if let coverPhoto {
                    PhotoThumb(photo: coverPhoto, size: 72, tint: Theme.tripColor(trip).opacity(0.12))
                } else {
                    Text(trip.displayEmoji).font(.system(size: 32))
                }
            }
            .frame(width: 72, height: 72)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if coverPhoto != nil { Text(trip.displayEmoji) }
                    Text(trip.title)
                        .font(LVFont.sans(17, .semibold))
                        .foregroundStyle(Theme.ink)
                }
                HStack(spacing: 4) {
                    Text(trip.rangeText).font(LVFont.mono(12))
                    Text("· \(trip.durationText)").font(LVFont.sans(12))
                }
                .foregroundStyle(Theme.muted)
                if trip.phase() != .upcoming {
                    Text("기록 \(recordedDays)/\(trip.dayCount)일")
                        .font(LVFont.sans(12, .medium))
                        .foregroundStyle(Theme.tripColor(trip))
                } else {
                    Text(dDayText)
                        .font(LVFont.sans(12, .medium))
                        .foregroundStyle(Theme.tripColor(trip))
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .card(padding: 12)
        .overlay(alignment: .leading) {
            Capsule().fill(Theme.tripColor(trip)).frame(width: 4, height: 32).offset(x: -2)
        }
    }

    private var dDayText: String {
        let days = Calendar.current.dateComponents([.day], from: Date.now.startOfDay, to: trip.startDate).day ?? 0
        return "D-\(days)"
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
