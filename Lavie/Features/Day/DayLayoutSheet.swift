//
//  DayLayoutSheet.swift
//  Lavie
//
//  하루 화면 꾸미기: 섹션 보이기 · 숨기기. 모든 날에 똑같이 적용된다(AppStorage).
//  하루요약과 시간대 블록은 늘 보인다.
//

import SwiftUI

enum DayLayout {
    static let moodWeatherKey = "dayShowsMoodWeather"
    static let songKey = "dayShowsSong"
    static let specialRowKey = "dayShowsSpecialRow"
    static let photosKey = "dayShowsPhotos"
}

struct DayLayoutSheet: View {
    @AppStorage(DayLayout.moodWeatherKey) private var showsMoodWeather = true
    @AppStorage(DayLayout.songKey) private var showsSong = true
    @AppStorage(DayLayout.specialRowKey) private var showsSpecialRow = true
    @AppStorage(DayLayout.photosKey) private var showsPhotos = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("기분 · 날씨", isOn: $showsMoodWeather)
                    Toggle("오늘의 음악", isOn: $showsSong)
                    Toggle("특별한 날이었나요?", isOn: $showsSpecialRow)
                    Toggle("오늘의 사진", isOn: $showsPhotos)
                } footer: {
                    Text("모든 날에 똑같이 적용돼요. 숨겨도 기록은 그대로 남아 있어요.")
                }
            }
            .navigationTitle("화면 꾸미기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
        }
    }
}
