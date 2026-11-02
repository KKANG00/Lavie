//
//  EmptyDayView.swift
//  Lavie
//
//  기록이 없는 날 (디자인 "빈 하루 H"): 고정 제목 "어떤 하루였어요?" + 그날의 작은 질문, 아래엔 아침~밤 다섯 칸.
//  칸마다 그 시간대에 찍은 사진 · 캘린더 일정을 미리 놓고, 아무것도 없으면 칸 질문을 보여 준다.
//  작은 질문은 DayQuestions에서 날짜로 고른다 (기록이 쌓인 뒤 질문 목록).
//  사진 · 캘린더 권한은 묻지 않은 상태면 아래에 허용 버튼을 둔다 (누를 때만 묻는다).
//

import SwiftData
import SwiftUI

struct EmptyDayView: View {
    let date: Date
    @Environment(\.modelContext) private var modelContext
    @AppStorage("showCalendarReminders") private var showCalendarReminders = true
    @State private var calendar = CalendarReminders()
    @State private var photos: [PhotoRef] = []
    @State private var photoAccess = PhotoLibrary.access
    @State private var isFirstRecord = false

    var body: some View {
        slotsLayout
    }

    // MARK: - 질문 + 다섯 칸

    private var slotsLayout: some View {
        let active = DayQuestions.group(for: date)
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    ForEach(Array(Slot.allCases.enumerated()), id: \.element) { index, slot in
                        Capsule()
                            .fill(isFirstRecord || slot == active ? Theme.dayDots[index] : Theme.line)
                            .frame(width: 18, height: 6)
                    }
                }
                .accessibilityHidden(true)
                Text(DayQuestions.title)
                    .font(LVFont.sans(22, .bold))
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                // 그날의 작은 질문(날마다 바뀜) + 칸을 보라는 안내
                Text(isFirstRecord
                     ? "생각나는 대로 이야기하면, 라비가 아래 칸에 나눠 정리해요."
                     : DayQuestions.question(for: date, recordedDays: DayQuestions.starterUntilDays).replacingOccurrences(of: "\n", with: " ") + "\n아래 칸을 보며 떠올려 보세요.")
                    .font(LVFont.sans(14))
                    .foregroundStyle(Theme.ink2)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)

            VStack(spacing: 7) {
                ForEach(Slot.allCases) { slot in
                    slotRow(slot, isActive: date.isToday && slot == active && !isFirstRecord)
                }
            }

            allDayEvents
            permissionChips
        }
        .padding(.bottom, 24)
        .onAppear(perform: reload)
        .onChange(of: date) { reload() }
        .onPermissionsChange(perform: reload)
    }

    private func slotRow(_ slot: Slot, isActive: Bool) -> some View {
        let slotPhotos = photos.filter { Slot.from(minutes: $0.takenAt.minutesOfDay) == slot }
        let events = calendar.access == .granted && showCalendarReminders
            ? calendar.reminders.filter { $0.start.map { Slot.from(minutes: $0.minutesOfDay) } == slot }
            : []
        return HStack(spacing: 10) {
            Text(slot.title)
                .font(LVFont.sans(14, .semibold))
                .foregroundStyle(slot.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 58, alignment: .leading)
            if events.isEmpty && slotPhotos.isEmpty {
                Text(slot.emptyQuestion)
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(events) { event in
                            Text(event.insertText)
                                .font(LVFont.sans(12))
                                .foregroundStyle(Theme.ink2)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Theme.card, in: .rect(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
                        }
                        ForEach(slotPhotos, id: \.localIdentifier) { photo in
                            PhotoThumb(photo: photo, size: 30)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 46)
        .background(slot.tint, in: .rect(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(isActive ? slot.ink : slot.ink.opacity(0.33), style: StrokeStyle(lineWidth: isActive ? 1.5 : 1, dash: isActive ? [] : [4, 3]))
        )
    }

    /// 시간이 없는 종일 일정은 칸에 못 넣어서 다섯 칸 아래에 칩으로 (기록하기 화면의 일정 칩 모양)
    @ViewBuilder
    private var allDayEvents: some View {
        let events = calendar.access == .granted && showCalendarReminders ? calendar.reminders.filter { $0.start == nil } : []
        if !events.isEmpty {
            HStack(spacing: 8) {
                Text("\(date.isToday ? "오늘" : "이날") 일정")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize()
                // 칸 속 일정 칩과 같은 모양, 한 줄
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(events) { event in
                            Text(event.title)
                                .font(LVFont.sans(12))
                                .foregroundStyle(Theme.ink2)
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Theme.card, in: .rect(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
                                .accessibilityLabel("종일 일정 \(event.title)")
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 묻지 않은 권한만: 허용하면 칸에 그 시간대 사진 · 일정이 놓인다. 거부했으면 설정 앱 안내 한 줄
    @ViewBuilder
    private var permissionChips: some View {
        let askPhotos = photoAccess == .notDetermined
        let askCalendar = showCalendarReminders && calendar.access == .notDetermined
        let deniedPhotos = photoAccess == .denied
        let deniedCalendar = showCalendarReminders && calendar.access == .denied
        if askPhotos || askCalendar || deniedPhotos || deniedCalendar {
            VStack(alignment: .leading, spacing: 8) {
                Text("허용하면 \(date.isToday ? "오늘" : "이날") 사진 · 일정이 칸에 미리 놓여요")
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
                FlowLayout(spacing: 6) {
                    if askPhotos {
                        permissionButton("사진", systemImage: "photo") {
                            photoAccess = await PhotoLibrary.requestAccess()
                            reload()
                        }
                    }
                    if askCalendar {
                        permissionButton("캘린더", systemImage: "calendar") {
                            await calendar.requestAccess()
                            calendar.load(for: date)
                        }
                    }
                }
                if deniedPhotos || deniedCalendar {
                    Text("\([deniedPhotos ? "사진" : nil, deniedCalendar ? "캘린더" : nil].compactMap { $0 }.joined(separator: " · ")) 권한은 설정 앱에서 허용할 수 있어요.")
                        .font(LVFont.sans(12))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func permissionButton(_ title: String, systemImage: String, action: @escaping () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                Text(title)
                Text("허용하기").fontWeight(.semibold).foregroundStyle(Theme.accent)
            }
            .font(LVFont.sans(13))
            .foregroundStyle(Theme.ink2)
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(Theme.chip, in: .rect(cornerRadius: 8))
        }
    }

    private func reload() {
        photoAccess = PhotoLibrary.access
        photos = photoAccess.canRead ? PhotoLibrary.dayPhotos(for: date) : []
        #if DEBUG
        // 시뮬레이터 확인용: -LVFakeDayPhotos N → 사진 권한 없이 자리 표시 사진 N장
        let fake = UserDefaults.standard.integer(forKey: "LVFakeDayPhotos")
        if fake > 0 {
            photos = (0..<fake).map { i in
                PhotoRef(localIdentifier: "sample-fake-\(i)", takenAt: date.addingTimeInterval(Double(9 * 60 + i * 97) * 60))
            }
        }
        #endif
        let entries = (try? modelContext.fetch(FetchDescriptor<DayEntry>())) ?? []
        isFirstRecord = entries.isEmpty
        calendar.load(for: date)
    }
}
