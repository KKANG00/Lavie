//
//  PlusStoreTests.swift
//  LavieTests
//
//  라비 플러스: 로컬 테스트 결제(StoreKit/LaviePlus.storekit)로 상품을 불러오고 구독하면 구독 중이 된다
//

import Foundation
import StoreKit
import StoreKitTest
import Testing
@testable import Lavie

@MainActor
@Suite(.serialized)
struct PlusStoreTests {
    private func session() throws -> SKTestSession {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("StoreKit/LaviePlus.storekit")
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        return session
    }

    @Test func productLoadsAndPurchaseActivatesPlus() async throws {
        let session = try session()
        let store = PlusStore()
        await store.load()
        let product = try #require(store.product)
        #expect(product.id == PlusStore.productID)
        #expect(product.type == .autoRenewable)
        #expect(!store.isPlus)

        try await session.buyProduct(identifier: PlusStore.productID)
        await store.refresh()
        #expect(store.isPlus)

        // 환불 · 만료되면 다시 무료
        session.clearTransactions()
        await store.refresh()
        #expect(!store.isPlus)
    }
}
