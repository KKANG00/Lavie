//
//  SpecialDayViews.swift
//  Lavie
//
//  특별한 날: 이모지 배지 · AI 제안 카드 · 요약 카드 속 이모지 줄 · 편집 시트, 그리고 그날의 색 고르기
//

import SwiftUI

/// 하루 보기 날짜 옆: 그날의 색 점
struct DayHeaderActions: View {
    @Bindable var entry: DayEntry
    var onEditColor: () -> Void

    var body: some View {
        Button(action: onEditColor) {
            Circle()
                .fill(DayColor.color(for: entry))
                .overlay(Circle().stroke(Theme.ink.opacity(0.15)))
                .frame(width: 22, height: 22)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("그날의 색 바꾸기")
    }
}

/// 특별한 날 표시: 흰 동그라미 안의 종류 이모지 (달력 칸 · 목록 · 지도 핀 모서리에 얹는다)
struct SpecialEmojiMark: View {
    let kind: SpecialKind
    var size: CGFloat = 20

    var body: some View {
        Text(kind.emoji)
            .font(.system(size: size * 0.55))
            .frame(width: size, height: size)
            .background(Theme.card, in: .circle)
            .shadow(color: Theme.ink.opacity(0.25), radius: 1.5, y: 1)
            .accessibilityHidden(true)
    }
}

/// 확정된 특별한 날 배지 ("🎤 데이식스 콘서트"). 탭하면 편집 시트
struct SpecialBadge: View {
    let special: SpecialDay
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            SpecialBadgeLabel(special: special)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("특별한 날: \(special.displayText), 편집")
    }
}

private struct SpecialBadgeLabel: View {
    let special: SpecialDay

    var body: some View {
        HStack(spacing: 6) {
            Text(special.kind.emoji)
            Text(special.title ?? special.kind.label).font(LVFont.sans(13, .semibold))
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .background(Theme.card, in: .capsule)
        .overlay(Capsule().stroke(Theme.border))
        .shadow(color: Theme.ink.opacity(0.12), radius: 1.5, y: 1)
    }
}

/// AI 제안 카드: "공연이었나요?" + 표시 · 다른 종류 · 닫기. 표시하면 배지로 접힌다
struct SpecialSuggestionBanner: View {
    @Bindable var entry: DayEntry
    let suggestion: SpecialDay
    var onOtherKind: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(suggestion.kind.emoji)
                    .font(.system(size: 24))
                    .frame(width: 44, height: 44)
                    .background(Theme.chip, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(suggestion.kind.question)
                        .font(LVFont.sans(15, .semibold))
                        .foregroundStyle(Theme.ink)
                    if let title = suggestion.title {
                        Text(title)
                            .font(LVFont.sans(13))
                            .foregroundStyle(Theme.ink2)
                            .lineLimit(1)
                    }
                }
            }
            HStack(spacing: 8) {
                Button {
                    withAnimation(.snappy) {
                        entry.special = suggestion
                        entry.specialSuggestion = nil
                        entry.touch()
                    }
                } label: {
                    Text("특별한 날로 표시")
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.ink, in: .rect(cornerRadius: 12))
                }
                Button(action: onOtherKind) {
                    Text("다른 종류")
                        .font(LVFont.sans(14))
                        .foregroundStyle(Theme.ink2)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Theme.chip, in: .rect(cornerRadius: 12))
                }
                Button {
                    withAnimation(.snappy) {
                        entry.specialSuggestion = nil
                        entry.touch()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("아니요, 닫기")
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(Theme.card, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.border))
        .shadow(color: Theme.ink.opacity(0.06), radius: 9, y: 6)
    }
}

/// 하루 요약 카드 아래 작은 줄: "특별한 날이었나요?" → 누르면 종류 이모지 줄이 펼쳐지고, 고르면 바로 표시
struct SpecialPromptRow: View {
    @Bindable var entry: DayEntry
    @State private var expanded = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { expanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Text(SpecialKind.allCases.filter { $0 != .other }.map(\.emoji).joined())
                        .font(.system(size: 14))
                        .tracking(2)
                        .opacity(0.55)
                        .accessibilityHidden(true)
                    Text("특별한 날이었나요?")
                        .font(LVFont.sans(13))
                        .foregroundStyle(Theme.ink2)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .padding(.horizontal, 18)
                .frame(minHeight: 48)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if expanded {
                HStack(spacing: 4) {
                    ForEach(SpecialKind.allCases, id: \.self) { kind in
                        Button {
                            withAnimation(.snappy) {
                                entry.special = SpecialDay(kind: kind, title: nil)
                                entry.specialSuggestion = nil
                                entry.touch()
                            }
                        } label: {
                            VStack(spacing: 2) {
                                Text(kind.emoji).font(.system(size: 24))
                                Text(kind.shortLabel)
                                    .font(LVFont.sans(10, .medium))
                                    .foregroundStyle(Theme.ink2)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(kind.label)로 표시")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

/// 특별한 날 편집 시트: 큰 종류 칸(저장한 종류에 체크) · 제목 · 해제
struct SpecialDaySheet: View {
    @Bindable var entry: DayEntry
    @Environment(\.dismiss) private var dismiss
    @State private var kind: SpecialKind
    @State private var title: String

    init(entry: DayEntry) {
        self.entry = entry
        // onAppear에서 채우면 첫 화면이 기본값(기타)으로 그려질 수 있어 init에서 바로 채운다
        let current = entry.special ?? entry.specialSuggestion
        _kind = State(initialValue: current?.kind ?? .other)
        _title = State(initialValue: current?.title ?? "")
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    private var draft: SpecialDay {
        let clean = title.trimmingCharacters(in: .whitespaces)
        return SpecialDay(kind: kind, title: clean.isEmpty ? nil : clean)
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button("취소") { dismiss() }
                    .font(LVFont.sans(15))
                    .foregroundStyle(Theme.ink2)
                Spacer()
                Text("특별한 날").font(LVFont.sans(17, .semibold))
                Spacer()
                Button("저장", action: save)
                    .font(LVFont.sans(15, .semibold))
                    .foregroundStyle(Theme.ink)
            }
            .frame(minHeight: 44)

            ScrollView {
                VStack(spacing: 16) {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(SpecialKind.allCases, id: \.self) { item in
                            kindTile(item)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("제목 (선택)")
                            .font(LVFont.sans(12, .semibold))
                            .foregroundStyle(Theme.ink2)
                        TextField("예: 데이식스 콘서트", text: $title)
                            .font(LVFont.sans(15))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(Theme.chip, in: .rect(cornerRadius: 12))
                    }

                    if entry.isSpecial {
                        Button("특별한 날 해제", role: .destructive) {
                            entry.special = nil
                            entry.touch()
                            dismiss()
                        }
                        .font(LVFont.sans(14))
                        .frame(minHeight: 44)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }

    private func kindTile(_ item: SpecialKind) -> some View {
        let selected = kind == item
        return Button {
            kind = item
        } label: {
            VStack(spacing: 4) {
                Text(item.emoji).font(.system(size: 30))
                Text(item.label).font(LVFont.sans(13, .medium))
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 84)
            .background(selected ? Theme.card : Theme.chip, in: .rect(cornerRadius: 16))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.ink, lineWidth: 2)
                }
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 18, height: 18)
                        .background(Theme.ink, in: .circle)
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func save() {
        entry.special = draft
        entry.specialSuggestion = nil
        entry.touch()
        dismiss()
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
