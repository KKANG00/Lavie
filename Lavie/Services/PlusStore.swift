//
//  PlusStore.swift
//  Lavie
//
//  라비 플러스 구독 (StoreKit 2). 월 구독 하나: 하루 정리 3번 → 20번.
//  결제 · 갱신 · 해지 · 환불은 Apple이 맡는다. 앱은 지금 구독 중인지만 본다.
//  시뮬레이터 · Xcode 실행은 StoreKit/LaviePlus.storekit(로컬 테스트 결제)로, TestFlight는 Apple 테스트 결제로 동작한다.
//

import Foundation
import StoreKit

@MainActor
@Observable
final class PlusStore {
    static let shared = PlusStore()

    static let productID = "com.kkang.lavie.app.plus.monthly"

    /// 라비 플러스를 앱에 보여 줄지. 사업자 등록 · 유료 앱 계약 전까지 false (코드는 두고 화면만 숨긴다)
    /// 켜면: 설정 › 라비 플러스 · 한도 시트 · "라비 플러스로 지금 정리" · 여행 카드 무료 1회 제한(할 일)
    static var isOffered: Bool {
        #if DEBUG
        // 개발용: -LVPlusOffered YES 로 구독 화면을 켜서 확인
        if UserDefaults.standard.bool(forKey: "LVPlusOffered") { return true }
        #endif
        return false
    }
    /// 마지막으로 확인한 구독 상태 (앱을 켜자마자 쓰려고 남겨 둔다. 실제 판단은 Apple 거래 기록)
    private static let cacheKey = "plusActive"

    private(set) var isPlus: Bool
    private(set) var product: Product?
    private(set) var isPurchasing = false
    @ObservationIgnored private var updates: Task<Void, Never>?

    init() {
        isPlus = UserDefaults.standard.bool(forKey: Self.cacheKey)
        #if DEBUG
        // 시뮬레이터 확인용: -LVPlus YES / NO
        if UserDefaults.standard.object(forKey: "LVPlus") != nil { isPlus = UserDefaults.standard.bool(forKey: "LVPlus") }
        #endif
    }

    /// 앱 시작: 상품 정보 · 구독 상태를 불러오고, 갱신 · 환불 · 다른 기기 구매를 듣는다
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task { await load() }
    }

    func load() async {
        product = try? await Product.products(for: [Self.productID]).first
        await refresh()
    }

    /// 지금 구독 중인지 (해지해도 기간이 남아 있으면 구독 중)
    func refresh() async {
        var active = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil,
               (transaction.expirationDate ?? .distantFuture) > .now {
                active = true
            }
        }
        #if DEBUG
        if UserDefaults.standard.object(forKey: "LVPlus") != nil { active = UserDefaults.standard.bool(forKey: "LVPlus") }
        #endif
        set(active)
    }

    enum PurchaseResult { case purchased, cancelled, pending, failed }

    func purchase() async -> PurchaseResult {
        if product == nil { await load() }
        guard let product else { return .failed }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
                return isPlus ? .purchased : .failed
            case .success(.unverified):
                return .failed
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// 구매 복원: Apple 계정의 구매 내역을 다시 받아 온다
    func restore() async -> Bool {
        try? await AppStore.sync()
        await refresh()
        return isPlus
    }

    private func set(_ active: Bool) {
        isPlus = active
        UserDefaults.standard.set(active, forKey: Self.cacheKey)
    }
}
