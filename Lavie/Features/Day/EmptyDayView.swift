//
//  EmptyDayView.swift
//  Lavie
//
//  기록이 없는 날 (디자인 "빈 하루 A"): 안내 카드 + 다섯 칸 질문 + 오늘 일정.
//  그날 찍은 사진이 있으면 그 시간대 칸에 시각 · 장수 · 썸네일을 먼저 보여준다.
//  사진 · 캘린더 권한은 여기서 먼저 묻지 않는다. 캘린더만 허용 버튼을 둔다.
//

import SwiftUI

struct EmptyDayView: View {
    let date: Date
    @AppStorage("showCalendarReminders") private var showCalendarReminders = true
    @State private var calendar = CalendarReminders()
    @State private var photos: [PhotoRef] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            intro
            VStack(spacing: 8) {
                ForEach(Slot.allCases) { slot in
                    slotRow(slot)
                }
            }
            if showCalendarReminders {
                schedule
            }
        }
        .onAppear(perform: reload)
        .onChange(of: date) { reload() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("오늘 하루를 말해 보세요")
                .font(LVFont.sans(19, .bold))
                .foregroundStyle(Theme.ink)
            Text("있었던 일을 편하게 쓰거나 말하면 아래 다섯 칸에 시간대별로 정리돼요. 하루요약도 함께 써 드려요.")
                .font(LVFont.sans(14))
                .foregroundStyle(Theme.ink2)
                .lineSpacing(4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border))
    }

    private func slotRow(_ slot: Slot) -> some View {
        let slotPhotos = photos.filter { Slot.from(minutes: $0.takenAt.minutesOfDay) == slot }
        return HStack(spacing: 12) {
            Text(slot.title)
                .font(LVFont.sans(15, .semibold))
                .foregroundStyle(slot.ink)
                .frame(width: 64, alignment: .leading)
            if let first = slotPhotos.first {
                Text("\(first.takenAt.koString("HH:mm")) · 사진 \(slotPhotos.count)장")
                    .font(LVFont.sans(14))
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    ForEach(slotPhotos.prefix(3), id: \.localIdentifier) { photo in
                        PhotoThumb(photo: photo, size: 30)
                    }
                }
            } else {
                Text(slot.emptyQuestion)
                    .font(LVFont.sans(14))
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(slot.tint, in: .rect(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(slot.ink.opacity(0.33), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var schedule: some View {
        switch calendar.access {
        case .granted where !calendar.reminders.isEmpty:
            VStack(alignment: .leading, spacing: 8) {
                scheduleLabel
                FlowLayout(spacing: 6) {
                    ForEach(calendar.reminders) { reminder in
                        Text(reminder.insertText)
                            .font(LVFont.sans(13))
                            .foregroundStyle(Theme.ink2)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.chip, in: .rect(cornerRadius: 8))
                    }
                }
            }
        case .notDetermined:
            VStack(alignment: .leading, spacing: 8) {
                scheduleLabel
                Button {
                    Task {
                        await calendar.requestAccess()
                        calendar.load(for: date)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                        Text("캘린더 권한이 필요해요")
                        Text("허용하기").fontWeight(.semibold).foregroundStyle(Theme.accent)
                    }
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.ink2)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.chip, in: .rect(cornerRadius: 8))
                }
            }
        case .denied:
            VStack(alignment: .leading, spacing: 8) {
                scheduleLabel
                Text("캘린더 권한이 필요해요. 설정 앱에서 허용할 수 있어요.")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
            }
        default:
            EmptyView()
        }
    }

    private var scheduleLabel: some View {
        Text(date.isToday ? "오늘 일정" : "이날 일정")
            .font(LVFont.sans(13))
            .foregroundStyle(Theme.muted)
    }

    private func reload() {
        photos = PhotoLibrary.access.canRead ? PhotoLibrary.dayPhotos(for: date) : []
        calendar.load(for: date)
    }
}

extension Slot {
    /// 빈 칸에 보여줄 질문
    var emptyQuestion: String {
        switch self {
        case .morning: "몇 시에 일어났어요?"
        case .lunch: "점심은 뭐 먹었어요?"
        case .afternoon: "어디에 있었어요?"
        case .dinner: "누구랑 먹었어요?"
        case .night: "하루를 어떻게 마무리했어요?"
        }
    }
}
