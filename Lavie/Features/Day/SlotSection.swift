//
//  SlotSection.swift
//  Lavie
//
//  시간대 섹션(파스텔 바탕) + 흰 블록 카드
//

import SwiftUI
import TipKit

struct SlotSection: View {
    let slot: Slot
    let blocks: [Block]
    let isCollapsed: Bool
    var onToggle: () -> Void
    var onEdit: (Block) -> Void
    var onAdd: () -> Void
    var onMove: (Block, Slot) -> Void
    var onDelete: (Block) -> Void
    /// 장소 확인 팁을 붙일 블록 (보고 있는 날의 첫 "?" 장소)
    var placeTipBlockID: UUID?
    /// 장소 칩을 누르면 여는 확인 시트
    @State private var placeTarget: PlaceConfirmTarget?

    var body: some View {
        if blocks.isEmpty {
            emptyRow
        } else {
            VStack(alignment: .leading, spacing: 8) {
                header
                if !isCollapsed {
                    ForEach(blocks) { block in
                        // 카드 안의 장소 칩이 따로 눌리도록 버튼 대신 탭 제스처
                        BlockCard(block: block, showsPlaceTip: block.id == placeTipBlockID, onPlaceTap: { placeTarget = PlaceConfirmTarget(blocks: [$0]) })
                            .onTapGesture { onEdit(block) }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { onEdit(block) }
                            .contextMenu { contextMenu(for: block) }
                    }
                    Button(action: onAdd) {
                        Label(slot.addLabel, systemImage: "plus")
                            .font(LVFont.sans(13, .semibold))
                            .foregroundStyle(slot.ink)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(slot.ink.opacity(0.3), style: .init(lineWidth: 1, dash: [4, 3]))
                            )
                    }
                }
            }
            .padding(12)
            .background(slot.tint, in: .rect(cornerRadius: 18))
            .sheet(item: $placeTarget) { PlaceConfirmSheet(blocks: $0.blocks) }
        }
    }

    private var header: some View {
        Button(action: onToggle) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                    .foregroundStyle(Theme.ink2)
                Text(slot.title)
                    .font(LVFont.sans(16, .semibold))
                    .foregroundStyle(slot.ink)
                if isCollapsed {
                    Text("\(blocks.count)")
                        .font(LVFont.mono(11, .medium))
                        .foregroundStyle(slot.ink)
                }
                Spacer()
                if let range = timeRange {
                    Text(range)
                        .font(LVFont.mono(12))
                        .foregroundStyle(Theme.ink2)
                }
            }
            .padding(.horizontal, 4)
            .frame(minHeight: 32)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(slot.title), 블록 \(blocks.count)개, \(isCollapsed ? "펼치기" : "접기")")
    }

    /// 빈 시간대는 한 줄로 접어 둔다
    private var emptyRow: some View {
        Button(action: onAdd) {
            HStack {
                Circle().fill(slot.ink.opacity(0.5)).frame(width: 6, height: 6)
                Text(slot.title).font(LVFont.sans(14)).foregroundStyle(slot.ink.opacity(0.8))
                Spacer()
                Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(slot.ink.opacity(0.7))
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(slot.tint.opacity(0.6), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(slot.title) 비어 있음, \(slot.addLabel)")
    }

    private var timeRange: String? {
        let times = blocks.compactMap(\.approxMinutes).sorted()
        guard let first = times.first, let last = times.last else { return nil }
        return first == last ? Block.format(minutes: first) : "\(Block.format(minutes: first)) – \(Block.format(minutes: last))"
    }

    @ViewBuilder
    private func contextMenu(for block: Block) -> some View {
        Button("편집", systemImage: "pencil") { onEdit(block) }
        Menu("다른 시간대로 옮기기", systemImage: "arrow.up.arrow.down") {
            ForEach(Slot.allCases.filter { $0 != slot }) { target in
                Button(target.title) { onMove(block, target) }
            }
        }
        Button("삭제", systemImage: "trash", role: .destructive) { onDelete(block) }
    }
}

struct BlockCard: View {
    let block: Block
    var showsPlaceTip = false
    /// 장소 칩을 누르면 (없으면 칩은 그냥 표시)
    var onPlaceTap: ((Block) -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(block.text)
                        .font(LVFont.sans(15, .medium))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    if let time = block.timeText {
                        Text(time).font(LVFont.mono(11)).foregroundStyle(Theme.muted)
                    }
                }
                chips
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: 12))
        .contentShape(.rect)
    }

    @ViewBuilder
    private var leading: some View {
        if !block.photos.isEmpty {
            HStack(spacing: -24) {
                ForEach(block.photos.prefix(2), id: \.localIdentifier) { photo in
                    PhotoThumb(photo: photo, size: 64, tint: block.slot.tint)
                }
            }
        } else if block.kind == .meal {
            // 식사 블록에 사진이 없으면 음식 아이콘
            Text(FoodEmoji.guess(block.foodName ?? block.text))
                .font(.system(size: 28))
                .frame(width: 52, height: 52)
                .background(block.slot.tint, in: .rect(cornerRadius: 10))
        }
    }

    @ViewBuilder
    private var chips: some View {
        let hasChips = block.place != nil || !block.people.isEmpty
        if hasChips {
            FlowLayout(spacing: 6) {
                if let place = block.place {
                    let chip = EntityChip(kind: .place, text: place.name, needsReview: place.needsConfirmation, icon: place.isOffMap ? "mappin.slash" : nil)
                    if let onPlaceTap {
                        Button {
                            PlaceConfirmTip().invalidate(reason: .actionPerformed)
                            onPlaceTap(block)
                        } label: { chip }
                            .buttonStyle(.plain)
                            .popoverTip(showsPlaceTip ? PlaceConfirmTip() : nil, arrowEdge: .top)
                            .accessibilityLabel(place.needsConfirmation ? "\(place.name), 위치 확인 필요" : "\(place.name), 위치 보기")
                    } else {
                        chip
                    }
                }
                ForEach(block.people, id: \.self) { person in
                    EntityChip(kind: .person, text: person.name)
                }
            }
        }
    }
}

enum FoodEmoji {
    private static let table: [(String, String)] = [
        ("커피", "☕️"), ("라떼", "☕️"), ("플랫화이트", "☕️"), ("맥주", "🍺"), ("노가리", "🍺"),
        ("국밥", "🍲"), ("찌개", "🍲"), ("탕", "🍲"), ("파스타", "🍝"), ("면", "🍜"), ("라멘", "🍜"),
        ("회", "🍣"), ("초밥", "🍣"), ("치킨", "🍗"), ("피자", "🍕"), ("버거", "🍔"),
        ("떡볶이", "🌶️"), ("빵", "🥐"), ("케이크", "🍰"), ("고기", "🥩"), ("제육", "🍖"), ("샐러드", "🥗"),
    ]

    static func guess(_ text: String) -> String {
        table.first { text.contains($0.0) }?.1 ?? "🍽️"
    }
}

/// 칩을 줄바꿈하며 쌓는 레이아웃
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let isFirst = rows[rows.count - 1].indices.isEmpty
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += isFirst ? size.width : size.width + spacing
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}
