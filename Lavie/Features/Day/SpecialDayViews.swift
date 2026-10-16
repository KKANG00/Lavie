//
//  SpecialDayViews.swift
//  Lavie
//
//  특별한 날(별 표시 · AI 제안 배너 · 편집 시트)과 그날의 색 고르기
//

import SwiftUI

/// 하루 보기 날짜 옆: 그날의 색 점 + 별
struct DayHeaderActions: View {
    @Bindable var entry: DayEntry
    var onEditSpecial: () -> Void
    var onEditColor: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onEditColor) {
                Circle()
                    .fill(DayColor.color(for: entry))
                    .overlay(Circle().stroke(Theme.ink.opacity(0.15)))
                    .frame(width: 22, height: 22)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("그날의 색 바꾸기")

            Button(action: onEditSpecial) {
                Image(systemName: entry.isSpecial ? "star.fill" : "star")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(entry.isSpecial ? Theme.record : Theme.muted)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel(entry.isSpecial ? "특별한 날 편집" : "특별한 날로 표시")
        }
    }
}

/// 확정된 특별한 날 배지
struct SpecialBadge: View {
    let special: SpecialDay
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Text(special.kind.emoji)
                Text(special.displayText).font(LVFont.sans(13, .semibold))
            }
            .foregroundStyle(Theme.record)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.record.opacity(0.1), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("특별한 날: \(special.displayText), 편집")
    }
}

/// AI 제안 배너: "특별한 날로 표시할까요?"
struct SpecialSuggestionBanner: View {
    @Bindable var entry: DayEntry
    let suggestion: SpecialDay

    var body: some View {
        HStack(spacing: 10) {
            Text(suggestion.kind.emoji).font(.system(size: 22))
            VStack(alignment: .leading, spacing: 2) {
                Text("특별한 날로 표시할까요?")
                    .font(LVFont.sans(14, .semibold))
                    .foregroundStyle(Theme.ink)
                Text(suggestion.displayText)
                    .font(LVFont.sans(12))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            Button("표시") {
                withAnimation(.snappy) {
                    entry.special = suggestion
                    entry.specialSuggestion = nil
                    entry.touch()
                }
            }
            .font(LVFont.sans(13, .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(Theme.ink, in: .capsule)

            Button {
                withAnimation(.snappy) {
                    entry.specialSuggestion = nil
                    entry.touch()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 32, height: 34)
            }
            .accessibilityLabel("제안 닫기")
        }
        .card(padding: 12)
    }
}

/// 특별한 날 편집: 종류 · 제목 · 해제
struct SpecialDaySheet: View {
    @Bindable var entry: DayEntry
    @Environment(\.dismiss) private var dismiss
    @State private var kind: SpecialKind = .other
    @State private var title = ""

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    var body: some View {
        NavigationStack {
            Form {
                Section("종류") {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(SpecialKind.allCases, id: \.self) { item in
                            Button {
                                kind = item
                            } label: {
                                VStack(spacing: 4) {
                                    Text(item.emoji).font(.system(size: 24))
                                    Text(item.label).font(LVFont.sans(12, .medium))
                                }
                                .foregroundStyle(Theme.ink)
                                .frame(maxWidth: .infinity, minHeight: 64)
                                .background(kind == item ? Theme.record.opacity(0.12) : Theme.chip, in: .rect(cornerRadius: 12))
                                .overlay {
                                    if kind == item {
                                        RoundedRectangle(cornerRadius: 12).stroke(Theme.record, lineWidth: 1.5)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    TextField("예: 데이식스 콘서트", text: $title)
                } header: {
                    Text("제목 (선택)")
                } footer: {
                    Text("모아보기에서 특별한 날만 모아 볼 수 있어요.")
                }
                if entry.isSpecial {
                    Section {
                        Button("특별한 날 해제", role: .destructive) {
                            entry.special = nil
                            entry.touch()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("특별한 날")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        let clean = title.trimmingCharacters(in: .whitespaces)
                        entry.special = SpecialDay(kind: kind, title: clean.isEmpty ? nil : clean)
                        entry.specialSuggestion = nil
                        entry.touch()
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            let current = entry.special ?? entry.specialSuggestion
            kind = current?.kind ?? .other
            title = current?.title ?? ""
        }
    }
}

/// 그날의 색 고르기: 팔레트 + 자동
struct DayColorSheet: View {
    @Bindable var entry: DayEntry
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 6)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("그날의 색").font(LVFont.sans(17, .semibold))
                Spacer()
                if entry.colorIsUser == true {
                    Button("자동으로") {
                        entry.setColor(nil, byUser: false) // 앨범아트에서 다시 계산된다
                        dismiss()
                    }
                    .font(LVFont.sans(13, .semibold))
                    .foregroundStyle(Theme.accent)
                }
            }
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(DayColor.palette, id: \.self) { hex in
                    let selected = DayColor.hex(for: entry) == hex
                    Button {
                        entry.setColor(hex, byUser: true)
                        dismiss()
                    } label: {
                        Circle()
                            .fill(Color(hexString: hex))
                            .overlay(Circle().stroke(selected ? Theme.ink : Theme.border, lineWidth: selected ? 2.5 : 1))
                            .frame(height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("색 \(hex)\(selected ? ", 선택됨" : "")")
                }
            }
            Text(entry.colorIsUser == true
                 ? "직접 고른 색이에요."
                 : "오늘의 음악 앨범아트에서 자동으로 골랐어요. 음악이 없으면 기분에 맞는 색을 써요.")
                .font(LVFont.sans(12))
                .foregroundStyle(Theme.muted)
        }
        .padding(20)
    }
}
