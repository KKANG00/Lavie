//
//  SettingsScreen.swift
//  Lavie
//
//  하루 정리 동의 · 하루요약 말투 · 매일 기록 알림 · 앱 잠금 · 권한 상태 · 날씨 자동 채우기 · iCloud 동기화 · 모든 기록 지우기 · 처리방침 · 의견 보내기 · 개발용
//

import AVFoundation
import CoreLocation
import Photos
import StoreKit
import SwiftData
import SwiftUI
import UserNotifications

struct SettingsScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    #if DEBUG
    /// 개발용: 정리를 보내지 않고 이 원인으로 실패시킨다 (OrganizeFailure.forcedError)
    @AppStorage("LVForceFailure") private var forceFailure = ""
    @AppStorage("LVMockParser") private var mockParser = false
    /// 개발용: 하루 정리 횟수 상한을 적용하지 않는다 (OrganizeQuota)
    @AppStorage("LVQuotaOff") private var quotaOff = false
    #endif
    @Environment(\.openURL) private var openURL
    @AppStorage("weatherAutoFill") private var weatherAutoFill = true
    @AppStorage("showCalendarReminders") private var showCalendarReminders = true
    @AppStorage(CalendarStyle.tripBandKey) private var tripBandHex = CalendarStyle.defaultTripBand
    @AppStorage(CalendarStyle.todayBorderKey) private var todayBorderHex = CalendarStyle.defaultTodayBorder
    @State private var weatherLegalURL: URL?
    @State private var confirmReset = false
    @AppStorage(OrganizeConsent.key) private var consent: OrganizeConsent = .notAsked
    @AppStorage(SummaryTone.key) private var summaryTone: SummaryTone = .default
    @State private var lock = AppLock.shared
    @State private var lockOn = AppLock.shared.isEnabled
    @State private var lockError: String?
    @AppStorage(CloudSync.settingKey) private var iCloudOn = true
    @AppStorage(DailyReminder.enabledKey) private var reminderOn = false
    @AppStorage(DailyReminder.minutesKey) private var reminderMinutes = DailyReminder.defaultMinutes
    @State private var reminderDenied = false
    /// 권한 줄을 다시 그리게 한다 (설정 앱에서 바꾸고 돌아왔을 때)
    @State private var permissionTick = 0
    @State private var plus = PlusStore.shared
    @State private var showPlus = false
    @State private var showManage = false
    /// 베타 기간용: 버전을 10번 누르면 오늘 정리 횟수를 0으로
    @State private var versionTaps = 0
    @State private var quotaResetDone = false
    /// 버전을 길게 누르면 마지막 정리 실패 원인이 보인다 (TestFlight 기기 확인용)
    @State private var showLastFailure = false
    @State private var probeResult: String?
    @State private var probing = false
    private var sync: CloudSync { .shared }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("하루 정리", isOn: Binding(get: { consent == .accepted }, set: setOrganize))
                } footer: {
                    Text("켜면 정리할 때만 글을 Anthropic의 Claude로 보내요. 학습에 쓰이지 않아요.")
                }

                Section {
                    NavigationLink {
                        SummaryTonePicker(tone: $summaryTone)
                    } label: {
                        LabeledContent("하루요약 말투", value: summaryTone.name)
                    }
                } footer: {
                    Text("다음 정리부터 이 말투로 요약해요. 이미 있는 요약은 그대로예요.")
                }

                if PlusStore.isOffered {
                Section {
                    if plus.isPlus {
                        LabeledContent("라비 플러스", value: "이용 중")
                        Button("구독 관리") { showManage = true }
                    } else {
                        Button {
                            showPlus = true
                        } label: {
                            LabeledContent("라비 플러스", value: "하루 \(OrganizeQuota.plusLimit)번 정리")
                        }
                        .tint(Theme.ink)
                    }
                } footer: {
                    Text("무료는 하루 \(OrganizeQuota.freeLimit)번 정리할 수 있어요.")
                }
                }

                Section {
                    Toggle("매일 기록 알림", isOn: Binding(get: { reminderOn }, set: setReminder))
                    if reminderOn {
                        DatePicker("알림 시각", selection: reminderTime, displayedComponents: .hourAndMinute)
                    }
                } footer: {
                    Text(reminderDenied
                         ? "알림이 꺼져 있어요. 설정 앱 › 알림 › 라비에서 허용해 주세요."
                         : "정한 시각에 \"오늘 하루, 남겨 볼까요?\"를 알려 줘요. 그날 이미 기록했으면 울리지 않아요.")
                }

                Section {
                    Toggle("\(lock.methodName)로 잠그기", isOn: Binding(get: { lockOn }, set: setLock))
                } footer: {
                    Text("앱을 떠나면 바로 잠기고, 앱 전환 화면에서도 내용을 가려요. \(lock.methodName == "기기 암호" ? "" : "\(lock.methodName)가 안 되면 ")기기 암호로 열 수 있어요.")
                }

                Section {
                    PermissionRow(title: "마이크", icon: "mic", status: microphoneStatus)
                    PermissionRow(title: "사진", icon: "photo.on.rectangle", status: photoStatus)
                    PermissionRow(title: "위치", icon: "location", status: locationStatus)
                    PermissionRow(title: "캘린더", icon: "calendar", status: calendarStatus)
                    Button("설정 앱에서 바꾸기") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } header: {
                    Text("권한")
                        .id(permissionTick)
                } footer: {
                    Text("모두 선택이에요. 허용하지 않아도 글로 기록하고 정리할 수 있어요. 사진 원본은 밖으로 보내지 않고, 촬영 시각 · 대략적인 위치만 정리에 써요.")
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

                Section {
                    Toggle("iCloud 동기화", isOn: $iCloudOn)
                    Text(sync.statusText)
                        .font(.footnote)
                        .foregroundStyle(Theme.ink2)
                    #if DEBUG
                    Button("데이터 내보내기 (이후)") {}.disabled(true)
                    #endif
                    Button("모든 기록 지우기", role: .destructive) { confirmReset = true }
                } header: {
                    Text("데이터")
                } footer: {
                    Text("켜면 기록과 여행이 내 iCloud에 저장돼서, 앱을 지우거나 폰을 바꿔도 같은 Apple 계정이면 다시 보여요. 바꾼 설정은 앱을 다시 열면 적용돼요.")
                }

                #if DEBUG
                Section("개발용") {
                    Picker("정리 실패 흉내", selection: $forceFailure) {
                        Text("끔").tag("")
                        Text("우리 쪽 문제").tag("ourSide")
                        Text("입력 문제").tag("badInput")
                        Text("연결 끊김").tag("offline")
                        Text("상한 도달").tag("capped")
                    }
                    Button("예시 여행 넣기 (여행 카드 확인용)") {
                        SampleData.seedSampleTrip(into: modelContext)
                    }
                    Button("여행 후보 데이터 넣기 (여행으로 안 묶은 강릉 3일)") {
                        SampleData.seedSampleTrip(into: modelContext, asCandidate: true)
                        UserDefaults.standard.removeObject(forKey: TripCandidates.dismissedKey)
                    }
                    Button("예시 미국 여행 넣기 (6박 7일 · 사진 포함)") {
                        SampleData.seedSampleUSTrip(into: modelContext)
                    }
                    Toggle("정리 상한 끄기", isOn: $quotaOff)
                    LabeledContent("오늘 정리 횟수", value: "\(OrganizeQuota.shared.usedToday) / \(OrganizeQuota.shared.dailyLimit)")
                    Button("오늘 정리 횟수 초기화") { OrganizeQuota.shared.resetToday() }
                    Toggle("가짜 정리 결과 (API 안 씀)", isOn: $mockParser)
                    // iCloud와 동기화 중이면 샘플이 진짜 기록과 섞여 올라가니 막는다
                    Button("샘플 데이터 다시 넣기") {
                        SampleData.deleteAll(in: modelContext)
                        SampleData.seed(into: modelContext)
                    }
                    .disabled(sync.isActive)
                    if sync.isActive {
                        Text("iCloud 동기화 중에는 샘플을 넣을 수 없어요.")
                            .font(.footnote)
                            .foregroundStyle(Theme.record)
                    }
                }
                #endif

                Section {
                    Link(destination: URL(string: "https://lavie-privacy.pages.dev")!) {
                        Label("개인정보처리방침", systemImage: "hand.raised")
                    }
                    if let feedbackURL {
                        Link(destination: feedbackURL) {
                            Label("의견 보내기", systemImage: "envelope")
                        }
                    }
                    LabeledContent("버전", value: quotaResetDone ? "오늘 정리 횟수 초기화됨" : Self.versionText)
                        .contentShape(.rect)
                        .onTapGesture(perform: tapVersion)
                        .onLongPressGesture { showLastFailure.toggle() }
                        .accessibilityIdentifier("settings.version")
                        .sensoryFeedback(.success, trigger: quotaResetDone) { _, done in done }
                    if showLastFailure {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("마지막 정리 실패")
                            Text(OrganizeLog.lastFailure ?? "없음")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("인증 응답 기록")
                            Text(AttestTrace.entries.isEmpty ? "없음" : AttestTrace.entries.joined(separator: "\n"))
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        Button(probing ? "점검 중…" : "기기 인증 점검") {
                            probing = true
                            Task {
                                probeResult = await AttestProbe.run()
                                probing = false
                            }
                        }
                        .disabled(probing)
                        if let probeResult {
                            Text(probeResult)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                } footer: {
                    Text("의견은 \(Self.feedbackEmail)로 메일이 가요. 쓴 기록은 같이 보내지 않아요.")
                }
            }
            .task { weatherLegalURL = await WeatherFill.legalURL() }
            .task { await sync.refreshAccount() }
            .onPermissionsChange {
                permissionTick += 1
                // 알림을 설정 앱에서 허용하고 돌아왔으면 안내를 거둔다
                if reminderDenied {
                    Task {
                        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                        if status == .authorized { reminderDenied = false }
                    }
                }
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
            .sheet(isPresented: $showPlus) { PlusSheet(origin: .settings) }
            .manageSubscriptionsSheet(isPresented: $showManage)
            .alert("잠금을 켜지 못했어요", isPresented: .constant(lockError != nil), presenting: lockError) { _ in
                Button("확인") { lockError = nil }
            } message: { Text($0) }
            .alert("모든 기록을 지울까요?", isPresented: $confirmReset) {
                Button("취소", role: .cancel) {}
                Button("모두 지우기", role: .destructive) { RecordWipe.deleteAll(in: modelContext) }
            } message: {
                Text(sync.isActive
                     ? "하루 기록과 여행이 모두 지워지고 되돌릴 수 없어요. 같은 Apple 계정의 다른 기기와 iCloud에서도 지워져요."
                     : "하루 기록과 여행이 모두 지워지고 되돌릴 수 없어요.")
            }
        }
    }

    /// 켜도 쌓아 둔 글은 바로 정리하지 않는다. 다음 기록부터 정리하고, 지난 글은 하루 화면의 "이 글 정리하기"로
    private func setOrganize(_ on: Bool) {
        consent = on ? .accepted : .declined
        UserDefaults.standard.set(true, forKey: OrganizeConsent.promptAnsweredKey)
    }

    private var reminderTime: Binding<Date> {
        Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(reminderMinutes * 60)) },
            set: { date in
                reminderMinutes = date.minutesOfDay
                Task { await DailyReminder.reschedule(in: modelContext) }
            }
        )
    }

    private func setReminder(_ on: Bool) {
        Task {
            if on {
                let granted = await DailyReminder.enable(in: modelContext)
                reminderOn = granted
                reminderDenied = !granted
            } else {
                await DailyReminder.disable()
                reminderOn = false
                reminderDenied = false
            }
        }
    }

    static let feedbackEmail = "wldn7238@gmail.com"

    private func tapVersion() {
        versionTaps += 1
        guard versionTaps >= 10 else { return }
        versionTaps = 0
        OrganizeQuota.shared.resetToday()
        quotaResetDone = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            quotaResetDone = false
        }
    }

    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "-"
        let build = info?["CFBundleVersion"] as? String ?? "-"
        return "\(version) (\(build))"
    }

    /// 메일 앱으로 의견 보내기: 제목 · 앱 버전 · iOS 버전만 미리 채운다
    private var feedbackURL: URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = Self.feedbackEmail
        parts.queryItems = [
            URLQueryItem(name: "subject", value: "[라비] 의견"),
            URLQueryItem(name: "body", value: "\n\n\n---\n라비 \(Self.versionText) · iOS \(UIDevice.current.systemVersion)"),
        ]
        return parts.url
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

/// 하루요약 말투 고르기: 이름 아래 예문을 보여줘서 고르기 전에 차이를 본다 (설정 · 하루요약 팁)
struct SummaryTonePicker: View {
    @Binding var tone: SummaryTone

    var body: some View {
        Form {
            Section {
                ForEach(SummaryTone.allCases) { option in
                    Button {
                        tone = option
                    } label: {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(option.name)
                                    .foregroundStyle(Theme.ink)
                                Text(option.example)
                                    .font(.footnote)
                                    .foregroundStyle(Theme.ink2)
                            }
                            Spacer()
                            if option == tone {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.tint)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option == tone ? .isSelected : [])
                }
            } footer: {
                Text("다음 정리부터 적용돼요. 하루요약 한 문장에만 쓰이고, 시간대별 기록 내용은 그대로예요.")
            }
        }
        .navigationTitle("하루요약 말투")
        .navigationBarTitleDisplayMode(.inline)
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
