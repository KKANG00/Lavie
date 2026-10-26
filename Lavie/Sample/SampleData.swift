//
//  SampleData.swift
//  Lavie
//
//  화면 작업 · 프리뷰 · 데모용 샘플. 디자인 시안의 하루 + 지난 부산 여행 + 예정 도쿄 여행.
//

import Foundation
import SwiftData
import UIKit

enum SampleData {
    static let demoTranscript = "오늘 늦잠 자고 아홉 시 넘어서 일어났어. 동네 한 바퀴 걷다가 성수 카페에서 플랫화이트 마셨고, 점심은 회사 앞 기사식당에서 제육볶음. 오후엔 회의만 세 개라 좀 지쳤는데, 저녁에 민지랑 준호 만나서 을지로에서 노가리에 맥주 마셨어. 집 와서 영화 한 편 보고 잠. 오늘 출근길엔 아이유 밤편지만 계속 들었어."

    static let demoEntities: [TranscriptEntity] = [
        .init(text: "성수 카페", kind: .place),
        .init(text: "회사 앞 기사식당", kind: .place),
        .init(text: "을지로", kind: .place),
        .init(text: "집", kind: .place),
        .init(text: "플랫화이트", kind: .food),
        .init(text: "제육볶음", kind: .food),
        .init(text: "노가리에 맥주", kind: .food),
        .init(text: "민지", kind: .person),
        .init(text: "준호", kind: .person),
        .init(text: "밤편지", kind: .music),
    ]

    static let home = Place(name: "집", latitude: 37.5446, longitude: 127.0592)
    static let cafe = Place(name: "성수 카페", latitude: 37.5427, longitude: 127.0560)
    static let lunch = Place(name: "회사 앞 기사식당", latitude: 37.5608, longitude: 127.0386)
    static let office = Place(name: "회사", latitude: 37.5615, longitude: 127.0370)
    static let euljiro = Place(name: "을지로 노가리 골목", latitude: 37.5661, longitude: 126.9917)

    static let knownPlaces = [home, cafe, lunch, office, euljiro]

    nonisolated static var demoPatch: DayPatch {
        DayPatch(
            summary: "늦잠 자고 성수에서 느긋한 아침. 회의로 지친 오후를 지나, 저녁엔 민지·준호와 을지로에서 노가리에 맥주.",
            changes: [
                BlockChange(action: .add, slot: .morning, time: "09:10", kind: .activity, text: "늦잠 자고 동네 한 바퀴 산책", place: "집"),
                BlockChange(action: .add, slot: .morning, time: "10:40", kind: .activity, text: "성수 카페에서 플랫화이트", food: "플랫화이트", place: "성수 카페"),
                BlockChange(action: .add, slot: .lunch, time: "12:20", kind: .meal, text: "제육볶음 정식", food: "제육볶음", place: "회사 앞 기사식당", people: ["팀 동료"]),
                BlockChange(action: .add, slot: .afternoon, time: "13:30", kind: .activity, text: "회의 3개 연달아, 기획서 마무리", place: "회사"),
                BlockChange(action: .add, slot: .dinner, time: "19:20", kind: .meal, text: "노가리 + 생맥주", food: "노가리", place: "을지로 노가리 골목", people: ["민지", "준호"]),
                BlockChange(action: .add, slot: .night, time: "22:00", kind: .activity, text: "집에서 영화 한 편 보고 잠", place: "집"),
            ],
            mood: "🥰",
            songTitle: "밤편지",
            songArtist: "아이유"
        )
    }

    /// 개발용: 아무 날짜에나 시안의 하루를 넣는다. 그날 기록이 있으면 지우고 넣는다
    static func fillTestDay(_ date: Date, in context: ModelContext) {
        let date = date.startOfDay
        let day = DayEntry.findOrCreate(date, in: context)
        day.wipe(in: context)
        day.inputs = [RawInput(createdAt: .now, kind: .text, text: demoTranscript, audioDuration: nil)]
        let dayContext = DayContext.make(date: date, entry: day, newInput: demoTranscript, photos: [])
        DayComposer.apply(demoPatch, to: day, context: dayContext, resolver: SamplePlaceResolver())
        day.touch()
    }

    #if DEBUG
    /// 시뮬레이터 확인용으로 기록할 지어낸 글
    static let seedRecordText = "아침엔 동네 공원을 한 바퀴 걸었다. 점심은 회사 근처에서 비빔밥. 오후엔 문서 정리하고, 저녁엔 친구랑 떡볶이 먹고 일찍 들어왔다."
    static let seedAppendText = "집에 와서 책 조금 읽고, 따뜻한 차 마시고 일찍 누웠다."
    private static var didSeedRecord = false

    /// 시뮬레이터 확인용 (-LVSeedRecord first|append): 그날을 비우고(append면 시안의 하루를 넣고) 글을 기록한다.
    /// 정리 결과는 -LVForceFailure · -LVOffline 등으로 정한다. 실행마다 한 번만
    static func seedRecordOnce(_ date: Date, append: Bool, in context: ModelContext) {
        guard !didSeedRecord else { return }
        didSeedRecord = true
        fillTestDay(date, in: context)
        guard let day = DayEntry.find(date, in: context) else { return }
        if !append { day.wipe(in: context) }
        DayOrganizer.shared.organize(day, text: append ? seedAppendText : seedRecordText, kind: .text, audioDuration: nil)
    }

    /// 시뮬레이터 확인용 (-LVStripPlaces YES): 모든 장소의 좌표를 지워 "확인 필요" 상태로 만든다.
    /// 사진 위치는 남겨 둬서 사진 → 확정, 나머지 → 지도 검색 후보가 되는 걸 볼 수 있다
    static func stripPlaceCoordinates(in context: ModelContext) {
        let blocks = (try? context.fetch(FetchDescriptor<Block>())) ?? []
        for block in blocks {
            guard let name = block.place?.name else { continue }
            block.place = Place(name: name, confirmed: false)
            block.needsReview = true
        }
        try? context.save()
    }
    #endif

    // MARK: - Seed

    static func seed(into context: ModelContext, today: Date = .now) {
        let today = today.startOfDay

        // 오늘: 디자인 시안의 하루
        let day = DayEntry(date: today)
        context.insert(day)
        day.inputs = [RawInput(createdAt: .now, kind: .voice, text: demoTranscript, audioDuration: 42)]
        // 오늘 날씨는 비워 둔다 → 실제 WeatherKit 자동 채우기를 볼 수 있게
        let dayContext = DayContext.make(date: today, entry: day, newInput: demoTranscript, photos: [])
        DayComposer.apply(demoPatch, to: day, context: dayContext, resolver: SamplePlaceResolver())
        attachPhotos(to: day, minutes: [
            "성수 카페에서 플랫화이트": [10 * 60 + 42],
            "제육볶음 정식": [12 * 60 + 31],
            "노가리 + 생맥주": [19 * 60 + 34, 20 * 60 + 5],
        ])

        // 최근 며칠
        let yesterday = addSimpleDay(context, today.adding(days: -1), mood: "😊", weather: .partlyCloudy, summary: "연남동 산책하고 친구랑 파스타.", blocks: [
            Block(slot: .afternoon, approxMinutes: 15 * 60, text: "연남동 경의선숲길 산책", place: Place(name: "경의선숲길", latitude: 37.5600, longitude: 126.9250)),
            Block(slot: .dinner, approxMinutes: 19 * 60, text: "생면 파스타", foodName: "파스타", place: Place(name: "연남동 파스타집", latitude: 37.5627, longitude: 126.9236), people: [Person(name: "민지")]),
        ])
        yesterday.song = Song(title: "한 페이지가 될 수 있게", artist: "데이식스", source: .ai)
        addSimpleDay(context, today.adding(days: -2), mood: "😮‍💨", weather: .rain, summary: "비 와서 하루 종일 집. 밀린 빨래와 정리.", blocks: [
            Block(slot: .afternoon, text: "밀린 빨래, 방 정리", place: home),
        ])
        let concert = addSimpleDay(context, today.adding(days: -6), mood: "🤩", weather: .clear, summary: "기다리던 데이식스 콘서트. 떼창하다 목이 다 쉬었다.", blocks: [
            Block(slot: .afternoon, approxMinutes: 16 * 60, text: "굿즈 줄 서기", place: Place(name: "KSPO DOME", latitude: 37.5196, longitude: 127.1272), people: [Person(name: "민지")]),
            Block(slot: .dinner, approxMinutes: 18 * 60, text: "공연 전 김밥으로 저녁", foodName: "김밥", place: Place(name: "올림픽공원", latitude: 37.5206, longitude: 127.1214), people: [Person(name: "민지")]),
            Block(slot: .night, approxMinutes: 19 * 60, text: "데이식스 콘서트", place: Place(name: "KSPO DOME", latitude: 37.5196, longitude: 127.1272), people: [Person(name: "민지")]),
        ])
        concert.special = SpecialDay(kind: .concert, title: "데이식스 콘서트")
        concert.song = Song(title: "예뻤어", artist: "데이식스", source: .ai)
        addSimpleDay(context, today.adding(days: -4), mood: "🤩", weather: .clear, summary: "한강에서 자전거 타고 치맥.", blocks: [
            Block(slot: .afternoon, approxMinutes: 16 * 60, text: "뚝섬 한강공원 자전거", place: Place(name: "뚝섬한강공원", latitude: 37.5295, longitude: 127.0695)),
            Block(slot: .dinner, approxMinutes: 19 * 60, text: "한강 치맥", foodName: "치킨", place: Place(name: "뚝섬한강공원", latitude: 37.5295, longitude: 127.0695), people: [Person(name: "준호")]),
        ])

        // 지난 여행: 부산 2박 3일 (3일째는 기록 없음)
        let busanStart = today.adding(days: -10)
        context.insert(Trip(title: "부산 2박 3일", emoji: "🌊", startDate: busanStart, endDate: busanStart.adding(days: 2)))
        let busan1 = addSimpleDay(context, busanStart, mood: "🤩", weather: .clear, summary: "KTX 타고 부산 도착. 돼지국밥 먹고 해운대 바다.", blocks: [
            Block(slot: .morning, approxMinutes: 10 * 60 + 30, text: "KTX로 부산역 도착", place: Place(name: "부산역", latitude: 35.1151, longitude: 129.0415)),
            Block(slot: .lunch, approxMinutes: 12 * 60 + 10, text: "돼지국밥", foodName: "돼지국밥", place: Place(name: "초량 돼지국밥", latitude: 35.1175, longitude: 129.0390), people: [Person(name: "민지")]),
            Block(slot: .afternoon, approxMinutes: 15 * 60, text: "해운대 해변 산책", place: Place(name: "해운대해수욕장", latitude: 35.1587, longitude: 129.1604), people: [Person(name: "민지")]),
            Block(slot: .dinner, approxMinutes: 19 * 60, text: "해운대 시장 떡볶이 · 어묵", foodName: "떡볶이", place: Place(name: "해운대시장", latitude: 35.1622, longitude: 129.1636), people: [Person(name: "민지")]),
        ])
        attachPhotos(to: busan1, minutes: ["돼지국밥": [12 * 60 + 15], "해운대 해변 산책": [15 * 60 + 5, 15 * 60 + 40]])
        let busan2 = addSimpleDay(context, busanStart.adding(days: 1), mood: "🥰", weather: .partlyCloudy, summary: "감천문화마을 골목 구경, 자갈치에서 회, 밤엔 광안대교.", blocks: [
            Block(slot: .morning, approxMinutes: 10 * 60, text: "감천문화마을 골목 구경", place: Place(name: "감천문화마을", latitude: 35.0975, longitude: 129.0106), people: [Person(name: "민지")]),
            Block(slot: .lunch, approxMinutes: 13 * 60, text: "자갈치시장 모둠회", foodName: "모둠회", place: Place(name: "자갈치시장", latitude: 35.0967, longitude: 129.0306), people: [Person(name: "민지")]),
            Block(slot: .night, approxMinutes: 21 * 60, text: "광안리에서 광안대교 야경", place: Place(name: "광안리해수욕장", latitude: 35.1532, longitude: 129.1186), people: [Person(name: "민지")]),
        ])
        attachPhotos(to: busan2, minutes: ["감천문화마을 골목 구경": [10 * 60 + 20], "자갈치시장 모둠회": [13 * 60 + 5], "광안리에서 광안대교 야경": [21 * 60 + 10]])

        // 예정 여행
        let tokyoStart = today.adding(days: 20)
        context.insert(Trip(title: "도쿄 3박 4일", emoji: "🗼", startDate: tokyoStart, endDate: tokyoStart.adding(days: 3)))

        try? context.save()
    }

    /// 개발용 (기기 포함): 지어낸 3일짜리 여행 하나를 넣는다 (여행 카드 확인용). 기록이 있는 날은 건드리지 않는다
    /// asCandidate: 여행으로 묶지 않고 기록만 넣는다 (여행 후보 · 자동 제안 확인용, 25일 전)
    static func seedSampleTrip(into context: ModelContext, today: Date = .now, asCandidate: Bool = false) {
        let start = today.startOfDay.adding(days: asCandidate ? -25 : -40)
        let days = (0..<3).map { start.adding(days: $0) }
        let existing = (try? context.fetch(FetchDescriptor<DayEntry>())) ?? []
        guard !existing.contains(where: { days.contains($0.date) && !$0.blocks.isEmpty }) else { return }
        if !asCandidate {
            context.insert(Trip(title: "강릉 2박 3일", emoji: "🌊", startDate: start, endDate: days[2]))
        }
        addSimpleDay(context, days[0], mood: "🤩", weather: .clear, summary: "KTX 타고 강릉 도착. 중앙시장 감자전에 닭강정, 저녁엔 경포 바다.", blocks: [
            Block(slot: .morning, approxMinutes: 10 * 60, text: "KTX로 강릉역 도착", place: Place(name: "강릉역", latitude: 37.7637, longitude: 128.8995)),
            Block(slot: .lunch, approxMinutes: 12 * 60 + 30, text: "중앙시장 감자전 · 닭강정", foodName: "감자전", place: Place(name: "강릉중앙시장", latitude: 37.7545, longitude: 128.8995)),
            Block(slot: .dinner, approxMinutes: 18 * 60 + 30, text: "경포해변 산책", place: Place(name: "경포해변", latitude: 37.8055, longitude: 128.9086)),
        ])
        addSimpleDay(context, days[1], mood: "🥰", weather: .partlyCloudy, summary: "여행 둘째 날. 안목 커피거리에서 바다 보며 커피, 초당순두부로 저녁.", blocks: [
            Block(slot: .morning, approxMinutes: 10 * 60 + 30, text: "안목해변 커피거리", foodName: "커피", place: Place(name: "안목해변", latitude: 37.7726, longitude: 128.9476)),
            Block(slot: .afternoon, approxMinutes: 15 * 60, text: "오죽헌 구경", place: Place(name: "오죽헌", latitude: 37.7794, longitude: 128.8781)),
            Block(slot: .dinner, approxMinutes: 19 * 60, text: "초당순두부", foodName: "초당순두부", place: Place(name: "초당순두부마을", latitude: 37.7912, longitude: 128.9142)),
        ])
        addSimpleDay(context, days[2], mood: "😌", weather: .rain, summary: "비 와서 숙소 근처 카페에서 쉬다가 집으로.", blocks: [
            Block(slot: .morning, approxMinutes: 11 * 60, text: "숙소 근처 카페", place: Place(name: "강문해변", latitude: 37.7951, longitude: 128.9188)),
            Block(slot: .afternoon, approxMinutes: 15 * 60, text: "KTX로 집에", place: Place(name: "강릉역", latitude: 37.7637, longitude: 128.8995)),
        ])
        try? context.save()
    }

    /// 개발용 (기기 포함): 지어낸 6박 7일 미국 여행 + 그림 예시 사진 (여행 카드 · 해외 확인용)
    static func seedSampleUSTrip(into context: ModelContext, today: Date = .now) {
        let start = today.startOfDay.adding(days: -80)
        let days = (0..<7).map { start.adding(days: $0) }
        let existing = (try? context.fetch(FetchDescriptor<DayEntry>())) ?? []
        guard !existing.contains(where: { days.contains($0.date) && !$0.blocks.isEmpty }) else { return }
        context.insert(Trip(title: "미국 서부 6박 7일", emoji: "🇺🇸", startDate: start, endDate: days[6]))
        typealias P = (String, Double, Double)
        let plan: [(String, String, WeatherCondition, [(Slot, Int, String, String?, P)], (String, UInt32, UInt32))] = [
            ("🤩", "인천에서 날아 LA 도착. 산타모니카 해변에서 노을 보며 타코.", .clear, [
                (.afternoon, 15 * 60, "LAX 도착, 렌터카 픽업", nil, ("LAX 공항", 33.9416, -118.4085)),
                (.dinner, 18 * 60 + 30, "산타모니카 피어 노을 · 타코", "타코", ("산타모니카 피어", 34.0094, -118.4973)),
            ], ("🌅", 0xF6B26B, 0x6A5ACD)),
            ("😊", "그리피스 천문대에서 할리우드 사인, 저녁은 인앤아웃.", .clear, [
                (.morning, 10 * 60, "그리피스 천문대", nil, ("그리피스 천문대", 34.1184, -118.3004)),
                (.dinner, 19 * 60, "인앤아웃 버거", "햄버거", ("인앤아웃 할리우드", 34.0980, -118.3393)),
            ], ("🔭", 0x8EC5FC, 0xE0C3FC)),
            ("😌", "1번 국도 따라 북쪽으로. 바다 절벽 드라이브.", .partlyCloudy, [
                (.afternoon, 14 * 60, "빅서 해안 드라이브", nil, ("빅서 빅스비 브리지", 36.3715, -121.9017)),
            ], ("🌊", 0x5DADE2, 0xA9DFBF)),
            ("🥰", "샌프란시스코 도착. 금문교 걷고 피셔맨스 워프 클램차우더.", .partlyCloudy, [
                (.morning, 11 * 60, "금문교 걷기", nil, ("금문교", 37.8199, -122.4783)),
                (.dinner, 18 * 60, "피셔맨스 워프 클램차우더", "클램차우더", ("피셔맨스 워프", 37.8080, -122.4177)),
            ], ("🌉", 0xF1948A, 0xF8C471)),
            ("🤩", "요세미티 하루 투어. 폭포 앞에서 한참 서 있었다.", .clear, [
                (.afternoon, 13 * 60, "요세미티 폭포", nil, ("요세미티 밸리", 37.7456, -119.5936)),
            ], ("🏞️", 0x82E0AA, 0x2E86C1)),
            ("😋", "비 오는 샌프란시스코. 카페와 서점에서 느긋하게.", .rain, [
                (.morning, 10 * 60, "블루보틀 커피", "커피", ("블루보틀 페리빌딩", 37.7955, -122.3937)),
                (.afternoon, 15 * 60, "시티라이츠 서점", nil, ("시티라이츠 서점", 37.7976, -122.4065)),
            ], ("☕️", 0xB0A8B9, 0xD7CCC8)),
            ("🥹", "마지막 날. 공항 가는 길에 사워도우 빵 한 봉지.", .cloudy, [
                (.morning, 9 * 60, "보딘 사워도우", "사워도우", ("보딘 베이커리", 37.8087, -122.4148)),
                (.afternoon, 14 * 60, "SFO에서 귀국", nil, ("샌프란시스코 공항", 37.6213, -122.3790)),
            ], ("✈️", 0xAED6F1, 0xFDFEFE)),
        ]
        for (i, day) in plan.enumerated() {
            let blocks = day.3.map { slot, minutes, text, food, place in
                Block(slot: slot, approxMinutes: minutes, text: text, foodName: food, place: Place(name: place.0, latitude: place.1, longitude: place.2))
            }
            let entry = addSimpleDay(context, days[i], mood: day.0, weather: day.2, summary: day.1, blocks: blocks)
            // 예시 사진: 그 칸 첫 블록에 그림 한 장 (사진첩에 없는 sample- 사진, 썸네일로만 보인다)
            if let first = entry.orderedBlocks.first {
                first.photos = [PhotoRef(
                    localIdentifier: "sample-us-\(i)",
                    takenAt: days[i].addingTimeInterval(TimeInterval((first.approxMinutes ?? 12 * 60) * 60 + 300)),
                    latitude: first.place?.latitude,
                    longitude: first.place?.longitude,
                    thumbnail: samplePhoto(emoji: day.4.0, from: day.4.1, to: day.4.2)
                )]
            }
        }
        try? context.save()
    }

    /// 예시 사진: 두 색 그라데이션 위에 큰 이모지 (JPEG)
    private static func samplePhoto(emoji: String, from: UInt32, to: UInt32) -> Data? {
        let size = CGSize(width: 600, height: 600)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [UIColor(hex: from).cgColor, UIColor(hex: to).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            let text = emoji as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 260)]
            let box = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: (size.width - box.width) / 2, y: (size.height - box.height) / 2), withAttributes: attrs)
        }
        return image.jpegData(compressionQuality: 0.8)
    }

    @discardableResult
    private static func addSimpleDay(_ context: ModelContext, _ date: Date, mood: String, weather: WeatherCondition, summary: String, blocks: [Block]) -> DayEntry {
        let day = DayEntry(date: date)
        context.insert(day)
        day.summary = summary
        day.weather = Weather(condition: weather, tempHigh: 20, tempLow: 12, source: .api, locationName: nil)
        for (i, block) in blocks.enumerated() {
            block.order = i
            block.source = .ai
            day.blocks.append(block)
        }
        day.mood = DayMood(emoji: mood, source: .ai)
        return day
    }

    private static func attachPhotos(to day: DayEntry, minutes: [String: [Int]]) {
        for block in day.blocks {
            guard let list = minutes[block.text] else { continue }
            block.photos = list.map { m in
                PhotoRef(
                    localIdentifier: "sample-\(UUID().uuidString)",
                    takenAt: day.date.addingTimeInterval(TimeInterval(m * 60)),
                    latitude: block.place?.latitude,
                    longitude: block.place?.longitude
                )
            }
        }
    }

    static func deleteAll(in context: ModelContext) {
        RecordWipe.deleteAll(in: context)
    }

    /// 프리뷰용 메모리 컨테이너
    static var previewContainer: ModelContainer {
        let container = try! ModelContainer(
            for: DayEntry.self, Block.self, Trip.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        seed(into: container.mainContext)
        return container
    }
}
