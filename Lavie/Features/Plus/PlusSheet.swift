//
//  PlusSheet.swift
//  Lavie
//
//  라비 플러스 결제 시트 (디자인 "라비 플러스 결제 화면 A"): 비교표 + 가격 버튼 + 갱신 안내 · 구매 복원 · 약관 · 처리방침.
//  하루 무료 정리를 다 썼을 때(기록하기 · 미뤄 둔 글 카드)와 설정에서 연다.
//

import StoreKit
import SwiftUI

struct PlusSheet: View {
    enum Origin {
        /// 무료 정리를 다 쓴 뒤 (닫기 버튼이 "내일 정리할게요")
        case limit
        /// 설정에서
        case settings
    }

    var origin: Origin = .settings
    /// 구독이 시작되면 (기록하기는 바로 정리한다)
    var onSubscribed: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var store = PlusStore.shared
    @State private var message: String?

    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacyURL = URL(string: "https://lavie-privacy.pages.dev")!

    private var priceText: String { store.product.map { "월 \($0.displayPrice)" } ?? "월 2,200원" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("라비 플러스").font(LVFont.sans(22, .bold)).foregroundStyle(Theme.ink)
                    Text("하루 \(OrganizeQuota.plusLimit)번 정리")
                        .font(LVFont.sans(12, .semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Theme.accent.opacity(0.12), in: .capsule)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                Text(origin == .limit
                     ? "오늘 무료 정리 \(OrganizeQuota.freeLimit)번을 다 썼어요. 쓴 글은 저장돼서 내일 정리돼요. 지금 바로 정리하려면 라비 플러스로 넉넉하게."
                     : "생각날 때마다 남기고 바로 정리해요. 더 기록할수록 하루가 풍부해져요.")
                    .font(LVFont.sans(14))
                    .foregroundStyle(Theme.ink2)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)

                comparison

                Button {
                    Task { await subscribe() }
                } label: {
                    HStack(spacing: 8) {
                        if store.isPurchasing { ProgressView().tint(Theme.onInk) }
                        Text("\(priceText)으로 시작하기")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(store.isPurchasing)

                if let message {
                    Text(message)
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.record)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }

                Text("\(priceText) · 매달 자동 갱신 · 언제든 iPhone 설정에서 해지할 수 있어요")
                    .font(LVFont.sans(11))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)

                HStack(spacing: 16) {
                    Button("구매 복원") { Task { await restore() } }
                    Link("이용약관", destination: Self.termsURL)
                    Link("개인정보처리방침", destination: Self.privacyURL)
                }
                .font(LVFont.sans(12))
                .foregroundStyle(Theme.ink2)
                .underline()
                .frame(maxWidth: .infinity)

                Button(origin == .limit ? "내일 정리할게요" : "닫기") { dismiss() }
                    .font(LVFont.sans(14))
                    .foregroundStyle(Theme.ink2)
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.card)
        .presentationDetents([.height(600), .large])
        .presentationDragIndicator(.visible)
        .task { if store.product == nil { await store.load() } }
    }

    private var comparison: some View {
        Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                Color.clear.frame(height: 1)
                header("무료", plus: false)
                header("라비 플러스", plus: true)
            }
            row("하루 정리", free: "\(OrganizeQuota.freeLimit)번", plus: "\(OrganizeQuota.plusLimit)번")
            row("기록 · 모아보기 · 여행", free: "✓", plus: "✓")
            row("하루 카드", free: "✓", plus: "✓")
            row("더 많은 기능 (제공 예정)", free: "–", plus: "✓")
        }
        .font(LVFont.sans(13))
        .background(Theme.card)
        .clipShape(.rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
    }

    private func header(_ title: String, plus: Bool) -> some View {
        Text(title)
            .font(LVFont.sans(12, .bold))
            .foregroundStyle(plus ? Theme.accent : Theme.muted)
            .frame(width: plus ? 96 : 72)
            .padding(.vertical, 9)
            .background(plus ? Theme.accent.opacity(0.08) : .clear)
    }

    private func row(_ title: String, free: String, plus: String) -> some View {
        GridRow {
            Text(title)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(free)
                .foregroundStyle(Theme.ink2)
                .frame(width: 72)
            Text(plus)
                .fontWeight(.bold)
                .foregroundStyle(Theme.accent)
                .frame(width: 96)
                .frame(maxHeight: .infinity)
                .background(Theme.accent.opacity(0.08))
        }
        .overlay(alignment: .top) { Theme.segment.frame(height: 1) }
    }

    private func subscribe() async {
        message = nil
        switch await store.purchase() {
        case .purchased:
            onSubscribed()
            dismiss()
        case .pending:
            message = "결제 승인을 기다리고 있어요. 승인되면 바로 적용돼요."
        case .cancelled:
            break
        case .failed:
            message = "지금은 결제를 진행할 수 없어요. 잠시 뒤 다시 시도해 주세요."
        }
    }

    private func restore() async {
        message = nil
        if await store.restore() {
            onSubscribed()
            dismiss()
        } else {
            message = "복원할 라비 플러스 구독이 없어요."
        }
    }
}
