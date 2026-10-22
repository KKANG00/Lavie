//
//  AppLock.swift
//  Lavie
//
//  앱 잠금 (선택): Face ID · Touch ID, 안 되면 기기 암호(.deviceOwnerAuthentication). 앱 PIN은 없다.
//  - 앱이 백그라운드로 가면 바로 잠근다
//  - 잠금을 켰으면 비활성 · 백그라운드에서 내용을 가린다 (앱 전환기 스냅샷)
//  - 가림막은 별도 창이라 시트 · 기록 화면 위에도 덮인다
//

import LocalAuthentication
import SwiftUI
import UIKit

@MainActor
@Observable
final class AppLock {
    static let shared = AppLock()
    static let enabledKey = "appLockEnabled"

    private(set) var isEnabled: Bool
    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    /// 백그라운드에서 돌아왔을 때 한 번만 자동으로 묻는다 (취소하면 버튼으로)
    private var promptOnActive: Bool

    private let cover = CoverWindow()

    init() {
        let enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        isEnabled = enabled
        isLocked = enabled
        promptOnActive = enabled
    }

    /// 잠금 방식 이름. 생체 인증이 없으면 암호
    var methodName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "기기 암호"
        }
    }

    var methodIcon: String {
        switch methodName {
        case "Face ID": "faceid"
        case "Touch ID": "touchid"
        case "Optic ID": "opticid"
        default: "lock"
        }
    }

    /// 잠금을 켜고 끈다. 켤 때는 한 번 인증해 확인한다. 실패하면 꺼 둔 채 이유를 돌려준다
    func setEnabled(_ on: Bool) async -> String? {
        guard on else {
            isEnabled = false
            isLocked = false
            UserDefaults.standard.set(false, forKey: Self.enabledKey)
            return nil
        }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return Self.message(for: error)
        }
        isAuthenticating = true
        defer { isAuthenticating = false }
        do {
            try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "앱 잠금을 켜려면 확인해 주세요")
        } catch {
            return Self.message(for: error as NSError)
        }
        isEnabled = true
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        return nil
    }

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // 기기 암호를 지웠으면 풀 방법이 없다 → 잠금을 끈다
            if (error as? LAError)?.code == .passcodeNotSet {
                _ = await setEnabled(false)
            }
            return
        }
        isAuthenticating = true
        defer { isAuthenticating = false }
        if (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "기록을 보려면 잠금을 풀어 주세요")) == true {
            isLocked = false
            update(for: .active)
        }
    }

    func update(for phase: ScenePhase) {
        guard isEnabled else {
            cover.hide()
            return
        }
        switch phase {
        case .background:
            isLocked = true
            promptOnActive = true
            // 키보드가 가림막 위로 찍히지 않게
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            cover.show(lock: self)
        case .inactive:
            cover.show(lock: self)
        case .active:
            if isLocked {
                cover.show(lock: self)
                if promptOnActive {
                    promptOnActive = false
                    Task { await unlock() }
                }
            } else {
                cover.hide()
            }
        @unknown default:
            break
        }
    }

    private static func message(for error: NSError?) -> String {
        switch (error as? LAError)?.code {
        case .passcodeNotSet: "기기 암호가 설정되어 있지 않아 잠금을 켤 수 없어요. 설정 앱에서 암호를 먼저 만들어 주세요."
        case .biometryNotEnrolled: "Face ID나 Touch ID가 등록되어 있지 않아요. 설정 앱에서 등록해 주세요."
        case .biometryLockout: "인증을 너무 많이 실패했어요. 기기 잠금을 풀었다가 다시 시도해 주세요."
        case .userCancel, .appCancel, .systemCancel, .userFallback: "확인을 마치지 않아 잠금을 켜지 않았어요."
        default: "이 기기에서는 잠금을 켤 수 없어요."
        }
    }
}

/// 잠금 · 가림 화면을 앱 창 위 별도 창에 띄운다
@MainActor
private final class CoverWindow {
    private var window: UIWindow?

    func show(lock: AppLock) {
        if window == nil {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert + 1
            window.overrideUserInterfaceStyle = .light
            window.rootViewController = UIHostingController(rootView: LockCover(lock: lock))
            self.window = window
        }
        window?.isHidden = false
    }

    func hide() {
        window?.isHidden = true
        window = nil
    }
}

/// 잠금 화면. 잠기지 않은 비활성 상태(앱 전환기)에서는 버튼 없이 가리기만 한다
private struct LockCover: View {
    let lock: AppLock

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(Theme.ink2)
            Text("라비")
                .font(LVFont.sans(22, .bold))
                .foregroundStyle(Theme.ink)
            Spacer()
            if lock.isLocked {
                Button {
                    Task { await lock.unlock() }
                } label: {
                    Label("잠금 풀기", systemImage: lock.methodIcon)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(lock.isAuthenticating)
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .accessibilityElement(children: .contain)
    }
}
