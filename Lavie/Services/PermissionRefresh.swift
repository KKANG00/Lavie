//
//  PermissionRefresh.swift
//  Lavie
//
//  사진 · 캘린더 권한이 바뀌면 화면들이 상태를 다시 읽게 한다.
//  하루 넘김은 옆 날짜 쪽을 미리 만들어 두어서, 한 쪽에서 허용해도 다른 쪽은 옛 상태("허용하기")로 남는다.
//  앱 안에서 허용했을 때(permissionsChanged)와 앱으로 돌아왔을 때(설정 앱 · 권한 창 뒤) 다시 읽는다.
//

import SwiftUI
import UIKit

extension Notification.Name {
    /// 앱 안에서 권한을 물은 뒤 (허용 · 거부 모두)
    static let permissionsChanged = Notification.Name("LVPermissionsChanged")
}

extension View {
    /// 권한이 바뀌었을 수 있을 때 다시 읽는다
    func onPermissionsChange(perform action: @escaping () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: .permissionsChanged)) { _ in action() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in action() }
    }
}
