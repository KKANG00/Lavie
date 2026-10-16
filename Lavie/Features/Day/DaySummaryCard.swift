//
//  DaySummaryCard.swift
//  Lavie
//
//  하루 요약: 기분 · 날씨 · 오늘의 음악. 하루 보기 상단.
//

import SwiftUI

struct DaySummaryCard: View {
    @Bindable var entry: DayEntry
    var onPickMood: () -> Void
    var onEditSong: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                moodTile
                weatherTile
            }
            songRow
        }
    }

    // MARK: - 기분

    private var moodTile: some View {
        Button(action: onPickMood) {
            SummaryTile(
                label: "기분",
                caption: entry.mood.map { $0.source == .user ? "직접 고름" : "AI 추천" } ?? "탭해서 고르기"
            ) {
                Text(entry.mood?.emoji ?? "🙂")
                    .font(.system(size: 30))
                    .opacity(entry.mood == nil ? 0.35 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("오늘 기분 \(entry.mood?.emoji ?? "없음"), 바꾸기")
    }

    // MARK: - 날씨

    private var weatherTile: some View {
        Menu {
            ForEach(WeatherCondition.allCases, id: \.self) { condition in
                Button("\(condition.emoji) \(condition.label)") { setWeather(condition) }
            }
        } label: {
            SummaryTile(label: "날씨", caption: weatherCaption) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(entry.weather?.condition.emoji ?? "🌤️")
                        .font(.system(size: 26))
                        .opacity(entry.weather == nil ? 0.35 : 1)
                    Text(weatherTitle)
                        .font(LVFont.sans(14, .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("날씨 \(weatherTitle), 바꾸기")
    }

    private var weatherTitle: String {
        guard let weather = entry.weather else { return "없음" }
        var text = weather.condition.label
        if let high = weather.tempHigh, let low = weather.tempLow {
            text += " \(Int(high))°/\(Int(low))°"
        }
        return text
    }

    private var weatherCaption: String {
        guard let weather = entry.weather else { return "탭해서 고르기" }
        let location = weather.locationName.map { "\($0) · " } ?? ""
        switch weather.source {
        case .api: return location + "자동"
        case .ai: return location + "말에서 찾음"
        case .user: return location + "직접 고름"
        }
    }

    private func setWeather(_ condition: WeatherCondition) {
        var weather = entry.weather ?? Weather(condition: condition, source: .user)
        weather.condition = condition
        weather.source = .user
        entry.weather = weather
        entry.touch()
    }

    // MARK: - 오늘의 음악

    private var songRow: some View {
        Button(action: onEditSong) {
            HStack(spacing: 12) {
                albumArt
                VStack(alignment: .leading, spacing: 2) {
                    Text("오늘의 음악")
                        .font(LVFont.sans(11))
                        .foregroundStyle(Theme.muted)
                    if let song = entry.song {
                        Text(song.title)
                            .font(LVFont.sans(15, .semibold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        if let artist = song.artist {
                            Text(artist)
                                .font(LVFont.sans(12))
                                .foregroundStyle(Theme.ink2)
                                .lineLimit(1)
                        }
                    } else {
                        Text("오늘 들은 노래를 남겨보세요")
                            .font(LVFont.sans(14))
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer()
                Image(systemName: entry.song == nil ? "plus" : "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            .card(padding: 12)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.song.map { "오늘의 음악 \($0.displayText), 바꾸기" } ?? "오늘의 음악 추가")
        .task(id: entry.song?.title) { await fetchArtworkIfNeeded() }
    }

    private var albumArt: some View {
        let placeholder = Image(systemName: "music.note")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Theme.musicFg)
            .frame(width: 56, height: 56)
            .background(Theme.musicBg, in: .rect(cornerRadius: 10))
        return Group {
            if let url = entry.song?.artworkURL {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    placeholder
                }
                .frame(width: 56, height: 56)
                .clipShape(.rect(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
            } else {
                placeholder
            }
        }
        .accessibilityHidden(true)
    }

    /// 노래가 정해졌는데 앨범아트가 없으면 한 번 찾아 둔다
    private func fetchArtworkIfNeeded() async {
        guard let song = entry.song, song.artworkURL == nil, song.artworkSearched != true else { return }
        let match = try? await MusicArtwork.search(title: song.title, artist: song.artist)
        guard entry.song?.title == song.title else { return }
        entry.song?.artworkURL = match?.artworkURL
        entry.song?.trackURL = match?.trackURL
        entry.song?.artworkSearched = true
    }
}

/// 기분 · 날씨 공통 칸
private struct SummaryTile<Content: View>: View {
    let label: String
    let caption: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(LVFont.sans(11))
                .foregroundStyle(Theme.muted)
            content
                .frame(height: 34)
            Text(caption)
                .font(LVFont.sans(11))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 12)
    }
}

struct MoodPickerSheet: View {
    @Bindable var entry: DayEntry
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("오늘 기분")
                    .font(LVFont.sans(17, .semibold))
                Spacer()
                if entry.mood != nil {
                    Button("지우기") {
                        entry.mood = nil
                        entry.touch()
                        dismiss()
                    }
                    .font(LVFont.sans(13, .semibold))
                    .foregroundStyle(Theme.muted)
                }
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(MoodPalette.emojis, id: \.self) { emoji in
                    let selected = entry.mood?.emoji == emoji
                    Button {
                        entry.setMood(emoji)
                        dismiss()
                    } label: {
                        Text(emoji)
                            .font(.system(size: 30))
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(selected ? Theme.personBg : Theme.chip, in: .rect(cornerRadius: 12))
                            .overlay {
                                if selected {
                                    RoundedRectangle(cornerRadius: 12).stroke(Theme.personFg, lineWidth: 1.5)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("달력에 이 기분이 표시돼요.")
                .font(LVFont.sans(12))
                .foregroundStyle(Theme.muted)
        }
        .padding(20)
    }
}

/// 오늘의 음악 직접 입력. TODO(v1.1): Apple Music 검색 · 최근 재생에서 고르기
struct SongEditSheet: View {
    @Bindable var entry: DayEntry
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var artist = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("노래 제목", text: $title)
                    TextField("가수 (선택)", text: $artist)
                } footer: {
                    Text("말로 기록할 때 노래를 언급하면 자동으로 채워져요.")
                }
                if entry.song != nil {
                    Section {
                        Button("음악 지우기", role: .destructive) {
                            entry.song = nil
                            entry.touch()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("오늘의 음악")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: save)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear {
            title = entry.song?.title ?? ""
            artist = entry.song?.artist ?? ""
        }
    }

    private func save() {
        let cleanArtist = artist.trimmingCharacters(in: .whitespaces)
        entry.song = Song(
            title: title.trimmingCharacters(in: .whitespaces),
            artist: cleanArtist.isEmpty ? nil : cleanArtist,
            source: .user
        )
        entry.touch()
        dismiss()
    }
}
