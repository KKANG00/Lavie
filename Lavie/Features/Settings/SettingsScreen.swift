//
//  SettingsScreen.swift
//  Lavie
//
//  하루 정리 동의 · 앱 잠금 · 권한 상태 · 날씨 자동 채우기 · 데이터 · 개발용
//

import AVFoundation
import CoreLocation
import Photos
import Speech
import SwiftData
import SwiftUI

struct SettingsScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    #if DEBUG
    /// 개발용: 정리를 보내지 않고 이 원인으로 실패시킨다 (OrganizeFailure.forcedError)
    @AppStorage("LVForceFailure") private var forceFailure = ""
    @AppStorage("LVMockParser") private var mockParser = false
    #endif
    @Environment(\.openURL) private var openURL
    @AppStorage("weatherAutoFill") private var weatherAutoFill = true
    @AppStorage("showCalendarReminders") private var showCalendarReminders = true
    @AppStorage(CalendarStyle.tripBandKey) private var tripBandHex = CalendarStyle.defaultTripBand
    @AppStorage(CalendarStyle.todayBorderKey) private var todayBorderHex = CalendarStyle.defaultTodayBorder
    @State private var weatherLegalURL: URL?
    @State private var confirmReset = false
    @AppStorage(OrganizeConsent.key) private var consent: OrganizeConsent = .notAsked
    @State private var lock = AppLock.shared
    @State private var lockOn = AppLock.shared.isEnabled
    @State private var lockError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("하루 정리", isOn: Binding(get: { consent == .accepted }, set: setOrganize))
                } footer: {
                    Text("켜면 기록할 때 " + OrganizeDisclosure.sentence + " 끄면 아무것도 보내지 않고 글을 그대로 저장해요.")
                }

                Section {
                    Toggle("\(lock.methodName)로 잠그기", isOn: Binding(get: { lockOn }, set: setLock))
                } footer: {
                    Text("앱을 떠나면 바로 잠기고, 앱 전환 화면에서도 내용을 가려요. \(lock.methodName == "기기 암호" ? "" : "\(lock.methodName)가 안 되면 ")기기 암호로 열 수 있어요.")
                }

                Section {
                    PermissionRow(title: "마이크", icon: "mic", status: microphoneStatus)
                    PermissionRow(title: "음성 인식", icon: "waveform", status: speechStatus)
                    PermissionRow(title: "사진", icon: "photo.on.rectangle", status: photoStatus)
                    PermissionRow(title: "위치 (선택)", icon: "location", status: locationStatus)
                    PermissionRow(title: "캘린더 (선택)", icon: "calendar", status: calendarStatus)
                    Button("설정 앱에서 바꾸기") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } header: {
                    Text("권한")
                } footer: {
                    Text("사진 원본은 밖으로 보내지 않아요. 촬영 시각 · 대략적인 위치만 정리에 써요.")
                }

                Section {
                    Toggle("기록할 때 캘린더 일정 보여주기", isOn: $showCalendarReminders)
                } footer: {
                    Text("그날 일정을 떠올리기용으로 보여줘요. 탭한 일정만 기록에 들어가요.")
                }

                Section {
                    Toggle("날씨 자동 채우기", isOn: $weatherAutoFill)
                    if let weatherLegalURL {
                        Link("\u{F8FF} Weather 데이터 출처", destination: weatherLegalURL)
                    }
                } footer: {
                    Text("말 속에 날씨 언급이 없으면 그날 장소 · 사진 위치(없으면 현재 위치)로 날씨를 찾아 채워요.")
                }

                Section("모아보기 달력") {
                    CalendarColorPicker(title: "여행 띠", hex: $tripBandHex)
                    CalendarColorPicker(title: "오늘 테두리", hex: $todayBorderHex)
                }

                Section("데이터") {
                    LabeledContent("저장 위치", value: "이 기기")
                    #if DEBUG
                    Button("데이터 내보내기 (이후)") {}.disabled(true)
                    #endif
                }

                #if DEBUG
                Section("개발용") {
                    Picker("정리 실패 흉내", selection: $forceFailure) {
                        Text("끔").tag("")
                        Text("오래 걸림").tag("slow")
                        Text("결과가 비거나 덜 옴").tag("incomplete")
                        Text("잠시 쓸 수 없음").tag("unavailable")
                        Text("앱 확인 문제").tag("verification")
                        Text("원인 모름").tag("generic")
                        Text("연결 끊김").tag("offline")
                    }
                    Toggle("가짜 정리 결과 (API 안 씀)", isOn: $mockParser)
                    Button("샘플 데이터 다시 넣기") {
                        SampleData.deleteAll(in: modelContext)
                        SampleData.seed(into: modelContext)
                    }
                    Button("모든 데이터 지우기", role: .destructive) { confirmReset = true }
                }
                #endif

                Section {
                    LabeledContent("버전", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
                }
            }
            .task { weatherLegalURL = await WeatherFill.legalURL() }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
            .alert("잠금을 켜지 못했어요", isPresented: .constant(lockError != nil), presenting: lockError) { _ in
                Button("확인") { lockError = nil }
            } message: { Text($0) }
            .confirmationDialog("하루 기록과 여행을 모두 지울까요?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("모두 지우기", role: .destructive) { SampleData.deleteAll(in: modelContext) }
            }
        }
    }

    /// 켜면 정리하지 않고 쌓아 둔 글을 바로 정리한다
    private func setOrganize(_ on: Bool) {
        consent = on ? .accepted : .declined
        UserDefaults.standard.set(true, forKey: OrganizeConsent.promptAnsweredKey)
        if on { DayOrganizer.shared.organizePending(in: modelContext) }
    }

    private func setLock(_ on: Bool) {
        lockOn = on
        Task {
            if let message = await lock.setEnabled(on) {
                lockOn = false
                lockError = message
            } else {
                lockOn = lock.isEnabled
            }
        }
    }

    private var microphoneStatus: PermissionStatus {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        default: .notDetermined
        }
    }

    private var speechStatus: PermissionStatus {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: .granted
        case .denied, .restricted: .denied
        default: .notDetermined
        }
    }

    private var photoStatus: PermissionStatus {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized: .granted
        case .limited: .limited
        case .denied, .restricted: .denied
        default: .notDetermined
        }
    }

    private var calendarStatus: PermissionStatus {
        switch CalendarReminders.currentAccess() {
        case .granted: .granted
        case .denied: .denied
        case .notDetermined: .notDetermined
        }
    }

    private var locationStatus: PermissionStatus {
        switch CLLocationManager().authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: .granted
        case .denied, .restricted: .denied
        default: .notDetermined
        }
    }
}

enum PermissionStatus {
    case granted, limited, denied, notDetermined

    var label: String {
        switch self {
        case .granted: "허용됨"
        case .limited: "일부 허용"
        case .denied: "거부됨"
        case .notDetermined: "아직 묻지 않음"
        }
    }

    var color: Color {
        switch self {
        case .granted: Color(hex: 0x2E7D4F)
        case .limited: Color(hex: 0x7A5600)
        case .denied: Theme.record
        case .notDetermined: Theme.muted
        }
    }
}

private struct PermissionRow: View {
    let title: String
    let icon: String
    let status: PermissionStatus

    var body: some View {
        LabeledContent {
            Text(status.label).foregroundStyle(status.color)
        } label: {
            Label(title, systemImage: icon)
        }
    }
}

/// 달력 색 고르기: 정해 둔 색 중 하나
private struct CalendarColorPicker: View {
    let title: String
    @Binding var hex: Int

    var body: some View {
        Picker(selection: $hex) {
            ForEach(CalendarStyle.choices, id: \.hex) { choice in
                Label {
                    Text(choice.name)
                } icon: {
                    Image(systemName: "circle.fill")
                        .foregroundStyle(CalendarStyle.color(choice.hex))
                }
                .tag(choice.hex)
            }
        } label: {
            HStack {
                Text(title)
                Spacer()
                Circle()
                    .fill(CalendarStyle.color(hex))
                    .frame(width: 14, height: 14)
            }
        }
        .pickerStyle(.navigationLink)
    }
}
