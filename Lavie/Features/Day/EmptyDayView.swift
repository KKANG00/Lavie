//
//  EmptyDayView.swift
//  Lavie
//
//  기록이 없는 날 (디자인 "빈 하루 D 한 줄 질문"): 가운데 다섯 점 + 질문 하나, 아래엔 그날 사진 · 일정.
//  질문은 DayQuestions에서 날짜로 고른다. 기록이 하나도 없으면(첫 실행) 고정된 환영 질문.
//  사진 · 캘린더 권한은 여기서 먼저 묻지 않는다. 사진은 이미 허용돼 있을 때만, 캘린더만 허용 버튼을 둔다.
//

import SwiftData
import SwiftUI

struct EmptyDayView: View {
    let date: Date
    @Environment(\.modelContext) private var modelContext
    @AppStorage("showCalendarReminders") private var showCalendarReminders = true
    @State private var calendar = CalendarReminders()
    @State private var photos: [PhotoRef] = []
    @State private var isFirstRecord = false
    /// 블록이 있는 날 수 (질문 단계: 적으면 넓은 질문, 쌓이면 하루 전체 · 시간대 질문)
    @State private var recordedDays = 0
    /// 페이지(스크롤 뷰) 높이. 질문을 가운데쯤, 일정을 아래쪽에 두려고 잰다
    @State private var pageHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 28)
            question
            Spacer(minLength: 36)
            VStack(alignment: .leading, spacing: 18) {
                if !photos.isEmpty { photoStrip }
                if showCalendarReminders { schedule }
            }
        }
        // 날짜 머리 · 아래 여백만큼 빼서 한 화면에 맞춘다 (내용이 길면 그냥 스크롤)
        .frame(maxWidth: .infinity, minHeight: max(0, pageHeight - 86), alignment: .topLeading)
        .background {
            Color.clear
                .containerRelativeFrame(.vertical)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
        }
        .onAppear(perform: reload)
        .onChange(of: date) { reload() }
    }

    /// 다섯 점 + 질문 + 한 줄 안내
    private var question: some View {
        let active = DayQuestions.group(for: date)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 5) {
                ForEach(Array(Slot.allCases.enumerated()), id: \.element) { index, slot in
                    Capsule()
                        .fill(isFirstRecord || slot == active ? Theme.dayDots[index] : Theme.line)
                        .frame(width: 18, height: 6)
                }
            }
            .accessibilityHidden(true)
            Text(isFirstRecord ? DayQuestions.welcome(isToday: date.isToday) : DayQuestions.question(for: date, recordedDays: recordedDays))
                .font(LVFont.sans(26, .bold))
                .foregroundStyle(Theme.ink)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(isFirstRecord
                 ? "생각나는 대로 적으면 아침부터 밤까지 다섯 칸에 나눠 정리해 드려요. 말로 해도 돼요."
                 : "한 줄이어도 괜찮아요. 나머지는 생각나는 만큼만.")
                .font(LVFont.sans(15))
                .foregroundStyle(Theme.ink2)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
    }

    /// 그날 찍은 사진 (사진 권한이 이미 있을 때만, 없으면 줄째 숨김)
    private var photoStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(date.isToday ? "오늘" : "이날") 찍은 사진 \(photos.count)장")
                .font(LVFont.sans(13))
                .foregroundStyle(Theme.muted)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(photos, id: \.localIdentifier) { photo in
                        PhotoThumb(photo: photo, size: 56)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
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
        recordedDays = entries.filter { !$0.blocks.isEmpty }.count
        calendar.load(for: date)
    }
}
