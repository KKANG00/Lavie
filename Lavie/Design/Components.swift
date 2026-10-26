//
//  Components.swift
//  Lavie
//

import SwiftUI

/// 흰 카드 (테두리 1pt)
struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: Theme.radius))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.border))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardBackground(padding: padding))
    }
}

/// 작은 회색 모노 라벨. 예: "AI 한 줄 요약"
struct TagLabel: View {
    let text: String
    var background = Theme.chip
    var foreground = Theme.ink2

    var body: some View {
        Text(text)
            .font(LVFont.sans(11, .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(background, in: .rect(cornerRadius: 5))
    }
}

/// 장소 · 사람 · 음식 칩
struct EntityChip: View {
    enum Kind {
        case place, person, food, plain

        var icon: String? {
            switch self {
            case .place: "mappin.and.ellipse"
            case .person: "person"
            case .food: "fork.knife"
            case .plain: nil
            }
        }
    }

    let kind: Kind
    let text: String
    var needsReview = false
    /// 아이콘 바꾸기 (지도에서 뺀 장소: mappin.slash)
    var icon: String?

    var body: some View {
        HStack(spacing: 4) {
            if let icon = icon ?? kind.icon {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            }
            Text(text)
            if needsReview {
                Text("확인 필요")
                    .font(LVFont.sans(10, .semibold))
                    .foregroundStyle(Theme.record)
            }
        }
        .font(LVFont.sans(12))
        .foregroundStyle(Theme.ink2)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.chip, in: .rect(cornerRadius: 7))
        .overlay {
            if needsReview {
                RoundedRectangle(cornerRadius: 7).stroke(Theme.record.opacity(0.5), style: .init(lineWidth: 1, dash: [3, 2]))
            }
        }
    }
}

/// "장소 4" 같은 개체 개수 칩
struct CountChip: View {
    let text: String
    let background: Color
    let foreground: Color

    var body: some View {
        Text(text)
            .font(LVFont.sans(13))
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(background, in: .rect(cornerRadius: 8))
    }
}

/// 사진 썸네일: 사진첩 이미지 → 저장된 작은 썸네일 → 자리 표시 순서
struct PhotoThumb: View {
    let photo: PhotoRef
    var size: CGFloat = 76
    var tint: Color = Theme.chip
    @State private var image: UIImage?

    var body: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(tint)
            .overlay {
                if let image = image ?? photo.thumbnail.flatMap(UIImage.init(data:)) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: "camera")
                            .font(.system(size: size * 0.26, weight: .light))
                        Text(photo.takenAt.koString("HH:mm"))
                            .font(LVFont.mono(10))
                    }
                    .foregroundStyle(Theme.ink2.opacity(0.7))
                }
            }
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
            .task(id: photo.localIdentifier) {
                guard !photo.localIdentifier.hasPrefix("sample-") else { return }
                image = await PhotoLibrary.image(for: photo.localIdentifier, side: size)
            }
            .accessibilityLabel("\(photo.takenAt.koString("HH시 mm분")) 사진")
    }
}

/// 둥근 검정 큰 버튼. 예: "하루 정리하기"
struct PrimaryButtonStyle: ButtonStyle {
    var background = Theme.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LVFont.sans(16, .semibold))
            .foregroundStyle(Theme.onInk)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(background.opacity(configuration.isPressed ? 0.8 : 1), in: .capsule)
    }
}

/// 섹션 제목 + 오른쪽 보조 텍스트
struct SectionHeader: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack {
            Text(title).font(LVFont.sans(13)).foregroundStyle(Theme.muted)
            Spacer()
            if let trailing {
                Text(trailing).font(LVFont.mono(12)).foregroundStyle(Theme.muted)
            }
        }
    }
}

/// 비어 있는 상태 안내
struct EmptyStateCard: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.muted)
            Text(title).font(LVFont.sans(17, .semibold)).foregroundStyle(Theme.ink)
            Text(message)
                .font(LVFont.sans(14))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .card()
    }
}
