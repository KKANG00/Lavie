//
//  OnboardingFlow.swift
//  Lavie
//
//  첫 실행 온보딩 (디자인 C2): 1 환영 → 2 정리 미리보기 + 동의 → 3 iCloud · 알림 · 잠금 · 권한 → 하루 탭(기록하기 안내).
//  동의는 진짜 선택이다: "정리 없이 쓰기"를 골라도 앱을 그대로 쓸 수 있다(App Review 5.1.2(i)).
//  권한은 여기서 묻지 않는다. 쓸 때 묻는다.
//

import SwiftUI

struct OnboardingFlow: View {
    var onFinish: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(OrganizeConsent.key) private var consent: OrganizeConsent = .notAsked
    @State private var step = Self.startStep
    @State private var showDetail = false

    /// 개발용: -LVOnboardingStep 1 이면 정리 미리보기부터 (스크린샷 · 데모 확인용)
    private static var startStep: Int {
        #if DEBUG
        UserDefaults.standard.integer(forKey: "LVOnboardingStep")
        #else
        0
        #endif
    }

    var body: some View {
        ZStack {
            switch step {
            case 0: welcome.transition(.pageForward)
            case 1: preview.transition(.pageForward)
            default: LockStep(onFinish: onFinish).transition(.pageForward)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .sheet(isPresented: $showDetail) { ConsentDetailSheet() }
    }

    private func next() {
        withAnimation(.snappy(duration: 0.35)) { step += 1 }
    }

    // MARK: 1 환영

    private var welcome: some View {
        VStack(spacing: 0) {
            VStack(spacing: 18) {
                DayRouteArt()
                    .frame(width: 300, height: 220)
                HStack(spacing: 10) {
                    ForEach(Slot.allCases) { slot in
                        Text(slot.title)
                            .font(LVFont.sans(12, .semibold))
                            .foregroundStyle(slot.ink)
                    }
                }
                .accessibilityHidden(true)
                VStack(spacing: 10) {
                    Text("생각나는 대로 쓰기만 하면\n하루가 정리돼요")
                        .font(LVFont.sans(26, .bold))
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(3)
                        .accessibilityAddTraits(.isHeader)
                    // "밤까지," 뒤에서 줄을 바꾸고 둘째 줄은 한 줄 안에 (좁으면 글자를 조금 줄인다)
                    VStack(spacing: 4) {
                        Text("아침부터 밤까지,")
                        Text("다닌 곳 · 먹은 것 · 만난 사람이 한 장에 모여요.")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .font(LVFont.sans(15))
                    .foregroundStyle(Theme.ink2)
                    .accessibilityElement(children: .combine)
                }
                .multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    Image(systemName: "iphone")
                        .font(.system(size: 14))
                    Text("계정 없이, 기록은 내 iPhone에 저장돼요")
                        .font(LVFont.sans(13))
                }
                .foregroundStyle(Theme.ink2)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .frame(maxHeight: .infinity)

            VStack(spacing: 6) {
                PageDots(current: 0)
                Color.clear.frame(height: 10)
                Button("시작하기", action: next)
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 12)
        }
    }

    // MARK: 2 정리 미리보기 + 동의

    private var preview: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("정리하면 이렇게 돼요")
                        .font(LVFont.sans(22, .bold))
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    OrganizeDemoCard(isPlaying: step == 1 && scenePhase == .active)
                    disclosureCard
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
            }
            .scrollBounceBehavior(.basedOnSize)

            VStack(spacing: 4) {
                PageDots(current: 1)
                    .padding(.bottom, 8)
                Button("동의하고 정리하기") {
                    consent = .accepted
                    next()
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("정리 없이 쓰기") {
                    consent = .declined
                    next()
                }
                .font(LVFont.sans(15, .semibold))
                .foregroundStyle(Theme.ink2)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
        }
    }

    private var disclosureCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            disclosureRow("보내는 것", OrganizeDisclosure.sent)
            disclosureRow("받는 곳", OrganizeDisclosure.receiver)
            disclosureRow("보내지 않는 것", OrganizeDisclosure.notSent)
            HStack(spacing: 4) {
                Text("동의하지 않아도 글은 그대로 저장돼요.")
                    .foregroundStyle(Theme.muted)
                Button("자세히") { showDetail = true }
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.accent)
            }
            .font(LVFont.sans(12))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))
    }

    private func disclosureRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(LVFont.sans(12.5))
                .foregroundStyle(Theme.muted)
                .frame(width: 84, alignment: .leading)
            Text(value)
                .font(LVFont.sans(13))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .lineSpacing(3)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 3 iCloud · 알림 · 잠금 · 권한

private struct LockStep: View {
    var onFinish: () -> Void

    /// iCloud에 백업 (기본 켬). 마칠 때 CloudSync가 이 값으로 저장소를 연다
    @AppStorage(CloudSync.settingKey) private var iCloudOn = true
    /// 매일 기록 알림 (기본 켬). 시작하기를 누를 때 권한을 묻고, 거부하면 꺼진 채로 둔다
    @State private var reminderOn = true
    @State private var isFinishing = false
    @State private var lock = AppLock.shared
    @State private var lockOn = AppLock.shared.isEnabled
    @State private var lockError: String?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("거의 다 됐어요")
                            .font(LVFont.sans(26, .bold))
                            .foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(iCloudOn ? "계정 없이, 기록은 이 iPhone과 내 iCloud에 저장돼요." : "계정 없이, 기록은 이 iPhone에만 저장돼요.")
                            .font(LVFont.sans(15))
                            .foregroundStyle(Theme.ink2)
                    }
                    VStack(spacing: 10) {
                        iCloudCard
                        reminderCard
                        lockCard
                    }
                    permissions
                }
                .padding(.horizontal, 24)
                .padding(.top, 34)
            }
            .scrollBounceBehavior(.basedOnSize)

            VStack(spacing: 6) {
                PageDots(current: 2)
                Color.clear.frame(height: 10)
                Button("시작하기", action: finish)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(isFinishing)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 12)
        }
        .alert("잠금을 켜지 못했어요", isPresented: .constant(lockError != nil), presenting: lockError) { _ in
            Button("확인") { lockError = nil }
        } message: { Text($0) }
    }

    private var iCloudCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "icloud")
                .font(.system(size: 20))
                .foregroundStyle(Theme.ink2)
                .frame(width: 22)
            Toggle(isOn: $iCloudOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("iCloud에 백업")
                        .font(LVFont.sans(15, .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("앱을 지우거나 폰을 바꿔도 기록이 남아요")
                        .font(LVFont.sans(12))
                        .foregroundStyle(Theme.muted)
                }
            }
            .tint(Theme.ink)
        }
        .padding(14)
        .background(Theme.card, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))
    }

    private var reminderCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell")
                .font(.system(size: 20))
                .foregroundStyle(Theme.ink2)
                .frame(width: 22)
            Toggle(isOn: $reminderOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("매일 밤 9시에 알림")
                        .font(LVFont.sans(15, .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("그날 기록했으면 울리지 않아요. 시각은 설정에서 바꿔요")
                        .font(LVFont.sans(12))
                        .foregroundStyle(Theme.muted)
                }
            }
            .tint(Theme.ink)
        }
        .padding(14)
        .background(Theme.card, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))
    }

    /// 알림을 켜 뒀으면 여기서 권한을 묻고(바로 위 카드가 이유를 설명한다) 마친다
    private func finish() {
        guard reminderOn else {
            UserDefaults.standard.set(false, forKey: DailyReminder.enabledKey)
            onFinish()
            return
        }
        isFinishing = true
        Task {
            _ = await DailyReminder.requestPermission()
            isFinishing = false
            onFinish()
        }
    }

    private var lockCard: some View {
        HStack(spacing: 12) {
            Image(systemName: lock.methodIcon)
                .font(.system(size: 20))
                .foregroundStyle(Theme.ink2)
                .frame(width: 22)
            Toggle(isOn: Binding(get: { lockOn }, set: setLock)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(lock.methodName)로 잠그기")
                        .font(LVFont.sans(15, .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("설정에서도 바꿀 수 있어요")
                        .font(LVFont.sans(12))
                        .foregroundStyle(Theme.muted)
                }
            }
            .tint(Theme.ink)
        }
        .padding(14)
        .background(Theme.card, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))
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

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("권한은 쓸 때 물어볼게요")
                .font(LVFont.sans(13))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 4)
            permissionRow("mic", "마이크 · 음성 인식", "말하기를 처음 쓸 때")
            permissionRow("photo", "사진", "오늘의 사진 볼 때")
            permissionRow("location", "위치", "날씨 채울 때")
            permissionRow("calendar", "캘린더", "일정 허용을 누를 때")
        }
    }

    private func permissionRow(_ icon: String, _ title: String, _ when: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(Theme.ink2)
                .frame(width: 20)
            Text(title)
                .font(LVFont.sans(14))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            Text(when)
                .font(LVFont.sans(12))
                .foregroundStyle(Theme.muted)
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 부품

/// 쪽 표시: 지금 쪽은 길게
private struct PageDots: View {
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(i == current ? Theme.ink : Theme.line)
                    .frame(width: i == current ? 18 : 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(current + 1) / 3")
    }
}

/// "자세히": 정리할 때 무엇을 어디로 보내는지
private struct ConsentDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    paragraph("하루 정리하기를 누르면 그날 쓴 글을 Anthropic의 Claude로 보내 아침부터 밤까지 다섯 칸으로 나누고 하루요약을 받아 와요.")
                    paragraph("함께 보내는 것: 그날 찍은 사진의 촬영 시각과 대략적인 위치(소수 둘째 자리), 이미 정리된 칸의 한 줄 내용. 사진 원본과 녹음은 보내지 않아요.")
                    paragraph("말하기는 기기 안에서 글자로 받아쓰고, 녹음 파일은 저장하지 않아요.")
                    paragraph("동의하지 않으면 아무것도 보내지 않아요. 쓴 글은 그대로 저장되고, 나중에 설정 › 하루 정리에서 켤 수 있어요.")
                }
                .padding(24)
            }
            .background(Theme.background)
            .navigationTitle("하루 정리")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(LVFont.sans(15))
            .foregroundStyle(Theme.ink)
            .lineSpacing(6)
    }
}

private extension AnyTransition {
    static var pageForward: AnyTransition {
        .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity))
    }
}

#Preview {
    OnboardingFlow(onFinish: {})
}
