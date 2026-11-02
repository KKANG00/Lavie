//
//  DaySummaryCard.swift
//  Lavie
//
//  오늘 섹션: 하루 요약 · 기분 · 날씨 · 오늘의 음악을 한 카드로. 하루 보기 상단.
//

import SwiftUI
import TipKit

struct DaySummaryCard: View {
    @Bindable var entry: DayEntry
    /// 넘김용 옆 날 쪽에서는 팁을 띄우지 않는다
    var showsTips = true
    var onPickMood: () -> Void
    var onEditSong: () -> Void
    @State private var weatherLegalURL: URL?
    @AppStorage(DayLayout.moodWeatherKey) private var showsMoodWeather = true
    @AppStorage(DayLayout.songKey) private var showsSong = true
    @AppStorage(DayLayout.specialRowKey) private var showsSpecialRow = true
    @AppStorage(SummaryTone.key) private var summaryTone: SummaryTone = .default
    @State private var showTonePicker = false
    private let toneTip = SummaryToneTip()

    /// 하루 요약 → 기분 · 날씨 → 오늘의 음악을 한 장의 카드로 묶는다 (디자인 "오늘 섹션 A")
    var body: some View {
        VStack(spacing: 0) {
            summary
            if showsSpecialRow, entry.special == nil, entry.specialSuggestion == nil {
                Divider().overlay(Theme.border.opacity(0.6))
                SpecialPromptRow(entry: entry, showsTip: showsTips)
            }
            // 보이고 숨기기는 화면 꾸미기(DayLayoutSheet)에서
            if showsMoodWeather {
                Divider().overlay(Theme.border.opacity(0.6)).padding(.horizontal, 18)
                HStack(spacing: 0) {
                    moodCell
                    Rectangle().fill(Theme.border.opacity(0.6)).frame(width: 1)
                    weatherCell
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if showsSong { songArea }
        }
        .background(Theme.card)
        .clipShape(.rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.border))
        .shadow(color: Theme.ink.opacity(0.06), radius: 9, y: 6)
    }

    // MARK: - 하루 요약

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("하루 요약")
                .font(LVFont.sans(11, .semibold))
                .tracking(1)
                .foregroundStyle(Theme.muted)
            Text(entry.summary ?? "기록을 정리하면 하루가 한 줄로 요약돼요.")
                .font(LVFont.sans(17, .medium))
                .lineSpacing(5)
                .foregroundStyle(entry.summary == nil ? Theme.muted : Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .popoverTip(showsTips && entry.summary != nil ? toneTip : nil, arrowEdge: .top) { action in
                    if action.id == SummaryToneTip.changeActionID {
                        toneTip.invalidate(reason: .actionPerformed)
                        showTonePicker = true
                    }
                }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 16)
        .sheet(isPresented: $showTonePicker) {
            NavigationStack {
                SummaryTonePicker(tone: $summaryTone)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("완료") { showTonePicker = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .task(id: entry.summary != nil) {
            if entry.summary != nil { SummaryToneTip.hasSummary = true }
        }
    }

    // MARK: - 기분

    private var moodCell: some View {
        Button(action: onPickMood) {
            SummaryCell(
                emoji: entry.mood?.emoji ?? "🙂",
                dimmed: entry.mood == nil,
                caption: "기분",
                value: entry.mood.map { $0.source == .user ? "직접 고름" : "추천" } ?? "탭해서 고르기"
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("오늘 기분 \(entry.mood?.emoji ?? "없음"), 바꾸기")
    }

    // MARK: - 날씨

    private var weatherCell: some View {
        Menu {
            ForEach(WeatherCondition.allCases, id: \.self) { condition in
                Button("\(condition.emoji) \(condition.label)") { setWeather(condition) }
            }
            if entry.weather?.source == .api, let url = weatherLegalURL {
                Section("자동 날씨 출처") {
                    Link("\u{F8FF} Weather · 데이터 출처", destination: url)
                }
            }
        } label: {
            SummaryCell(
                emoji: entry.weather?.condition.emoji ?? "🌤️",
                dimmed: entry.weather == nil,
                caption: weatherCaption,
                value: weatherTitle,
                quiet: weatherWaitsForConnection
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("날씨 \(weatherTitle), 바꾸기")
    }

    /// 오프라인이라 아직 못 채운 날씨
    private var weatherWaitsForConnection: Bool {
        entry.weather == nil && WeatherFill.isEnabled && !NetworkMonitor.shared.isOnline
    }

    private var weatherTitle: String {
        guard let weather = entry.weather else { return weatherWaitsForConnection ? "연결되면 채워요" : "탭해서 고르기" }
        var text = weather.condition.label
        if let high = weather.tempHigh, let low = weather.tempLow {
            text += " \(Int(high))°/\(Int(low))°"
        }
        return text
    }

    private var weatherCaption: String {
        guard let weather = entry.weather else { return "날씨" }
        let location = weather.locationName.map { " · \($0)" } ?? ""
        // 자동으로 채운 날씨는 Apple 날씨 표시 (WeatherKit 이용 조건)
        return weather.source == .api ? "\u{F8FF} Weather" + location : "날씨" + location
    }

    private func setWeather(_ condition: WeatherCondition) {
        var weather = entry.weather ?? Weather(condition: condition, source: .user)
        weather.condition = condition
        weather.source = .user
        entry.weather = weather
        entry.touch()
    }

    // MARK: - 오늘의 음악 (그날의 색 바탕)

    private var songArea: some View {
        Button(action: onEditSong) {
            VStack(spacing: 10) {
                Text("오늘의 음악")
                    .font(LVFont.sans(11))
                    .tracking(2)
                    .foregroundStyle(Theme.ink2)
                albumArt
                if let song = entry.song {
                    VStack(spacing: 2) {
                        Text(song.title)
                            .font(LVFont.sans(17, .bold))
                            .foregroundStyle(Theme.ink)
                        if let artist = song.artist {
                            Text(artist)
                                .font(LVFont.sans(13))
                                .foregroundStyle(Theme.ink2)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                } else {
                    Text("오늘 들은 노래를 남겨보세요")
                        .font(LVFont.sans(14))
                        .foregroundStyle(Theme.ink2)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(18)
            .background(DayColor.color(for: entry))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.song.map { "오늘의 음악 \($0.displayText), 바꾸기" } ?? "오늘의 음악 추가")
        .task(id: "\(entry.song?.title ?? "")|\(entry.colorHex ?? "")") { await DayColor.fillIfNeeded(entry) }
        // 다시 연결되면 못 채운 날씨를 다시 채운다
        .task(id: "\(entry.date)|\(NetworkMonitor.shared.isOnline)") {
            await WeatherFill.fillIfNeeded(entry)
            weatherLegalURL = await WeatherFill.legalURL()
        }
    }

    /// LP 판: 앨범 재킷 뒤로 레코드가 반쯤 빠져나온 모습. 레코드 가운데 라벨도 앨범아트
    private var albumArt: some View {
        let side: CGFloat = 120
        return ZStack(alignment: .leading) {
            VinylRecord(artworkURL: entry.song?.artworkURL, diameter: side - 6)
                .offset(x: side * 0.42)
            sleeve(side: side)
        }
        .frame(width: side * 1.42, height: side, alignment: .leading)
        .accessibilityHidden(true)
    }

    private func sleeve(side: CGFloat) -> some View {
        let placeholder = RoundedRectangle(cornerRadius: 4)
            .fill(Theme.card.opacity(0.85))
            .overlay(
                Image(systemName: entry.song == nil ? "plus" : "music.note")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Theme.musicFg)
            )
        return Group {
            if let url = entry.song?.artworkURL {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    placeholder
                }
            } else {
                placeholder
            }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: 4))
        .shadow(color: Theme.ink.opacity(0.25), radius: 10, x: 4, y: 8)
    }
}

/// 검은 LP 판: 홈 결 + 가운데 앨범아트 라벨 + 구멍
struct VinylRecord: View {
    let artworkURL: URL?
    let diameter: CGFloat
    /// 미리 받아 둔 앨범아트 (공유 카드: ImageRenderer는 AsyncImage를 그리지 못한다)
    var image: UIImage?

    var body: some View {
        let label = diameter * 0.36
        ZStack {
            Circle().fill(Color(white: 0.09))
            ForEach(0..<5) { i in
                Circle()
                    .stroke(Color.white.opacity(0.07), lineWidth: 0.6)
                    .padding(diameter * (0.06 + CGFloat(i) * 0.055))
            }
            // 빛 반사
            Circle()
                .fill(AngularGradient(
                    colors: [.clear, .white.opacity(0.12), .clear, .clear, .white.opacity(0.08), .clear],
                    center: .center
                ))
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let artworkURL {
                    AsyncImage(url: artworkURL) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Theme.musicFg.opacity(0.5)
                    }
                } else {
                    Theme.card.opacity(0.7)
                }
            }
            .frame(width: label, height: label)
            .clipShape(.circle)
            Circle()
                .fill(Color(white: 0.09))
                .frame(width: diameter * 0.04, height: diameter * 0.04)
        }
        .frame(width: diameter, height: diameter)
        .shadow(color: Theme.ink.opacity(0.2), radius: 6, y: 4)
    }
}

/// 기분 · 날씨 칸: 이모지 + 작은 설명 + 값
private struct SummaryCell: View {
    let emoji: String
    var dimmed = false
    let caption: String
    let value: String
    /// 값이 아직 없다는 안내 (흐리게)
    var quiet = false

    var body: some View {
        HStack(spacing: 10) {
            Text(emoji)
                .font(.system(size: 26))
                .opacity(dimmed ? 0.35 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(caption)
                    .font(LVFont.sans(11))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Text(value)
                    .font(LVFont.sans(14, quiet ? .medium : .semibold))
                    .foregroundStyle(quiet ? Theme.muted : Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .contentShape(.rect)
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
    @State private var query = ""
    @State private var results: [SongResult] = []
    @State private var isSearching = false
    @State private var searchFailed = false

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("노래 제목이나 가수", text: $query)
                } footer: {
                    Text("오늘 들은 음악을 검색해보세요.")
                }

                if !trimmedQuery.isEmpty {
                    Section {
                        if results.isEmpty {
                            HStack {
                                Text(isSearching ? "찾는 중…" : searchFailed ? "지금은 검색할 수 없어요" : "찾은 노래가 없어요")
                                    .font(LVFont.sans(14))
                                    .foregroundStyle(Theme.muted)
                                Spacer()
                                if isSearching { ProgressView() }
                            }
                        }
                        ForEach(results) { result in
                            Button { pick(result) } label: { SongResultRow(result: result) }
                                .buttonStyle(.plain)
                        }
                    } header: {
                        Text("검색 결과")
                    }

                }

                if entry.song != nil {
                    Section {
                        Button("음악 지우기", role: .destructive) {
                            if entry.colorIsUser != true { entry.colorHex = nil }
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
                        .disabled(trimmedQuery.isEmpty)
                }
            }
            // 입력이 0.3초 멈추면 검색한다. 새로 치면 이전 검색은 취소된다
            .task(id: trimmedQuery) {
                guard !trimmedQuery.isEmpty else { results = []; return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                isSearching = true
                defer { isSearching = false }
                do {
                    let found = try await MusicSearch.search(trimmedQuery)
                    guard !Task.isCancelled else { return }
                    results = found
                    searchFailed = false
                } catch {
                    guard !Task.isCancelled else { return }
                    results = []
                    searchFailed = true
                }
            }
        }
        .onAppear {
            query = entry.song?.title ?? ""
        }
    }

    /// 검색 결과를 고르면 앨범아트 · 듣기 링크까지 함께 저장한다
    private func pick(_ result: SongResult) {
        if entry.colorIsUser != true { entry.colorHex = nil } // 새 앨범아트로 그날의 색을 다시 계산
        entry.song = Song(
            title: result.title,
            artist: result.artist.isEmpty ? nil : result.artist,
            source: .user,
            appleMusicID: result.appleMusicID,
            artworkURL: result.artworkURL,
            trackURL: result.trackURL,
            artworkSearched: true
        )
        entry.touch()
        dismiss()
    }

    /// 목록에서 고르지 않고 저장: 쓴 그대로 제목으로 (가수 없음, 앨범아트는 나중에 찾는다)
    private func save() {
        if entry.colorIsUser != true { entry.colorHex = nil } // 새 노래 앨범아트로 다시 계산
        entry.song = Song(title: trimmedQuery, artist: nil, source: .user)
        entry.touch()
        dismiss()
    }
}

/// 검색 결과 한 줄: 앨범아트 · 제목 · 가수
private struct SongResultRow: View {
    let result: SongResult

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: result.artworkURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Theme.chip
            }
            .frame(width: 44, height: 44)
            .clipShape(.rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title)
                    .font(LVFont.sans(15, .medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(result.artist)
                    .font(LVFont.sans(13))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
