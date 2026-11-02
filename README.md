# 라비 (LaVie)

쓰거나 말하면 하루가 시간대별로 정리되는 iOS 일기 앱. 기획은 [PRD.md](PRD.md)(로컬 전용), 지금 들어간 기능은 [docs/FEATURES.md](docs/FEATURES.md).

- SwiftUI · SwiftData, iOS 27, Xcode 27.1
- 정리: [ClaudeForFoundationModels](https://github.com/anthropics/ClaudeForFoundationModels) 0.2.x로 Claude Sonnet 5.5 호출 (effort medium)
- 날씨: WeatherKit, 음악 검색: Apple Music 카탈로그(없으면 iTunes Search API), 받아쓰기: 기기 내 Speech
- 장소 검색: 네이버 지역 검색(Cloudflare Worker `relay/` 경유, 설정 `Lavie/Config/Relay.plist` · git 제외), 없으면 Apple 지도
- 기록은 기기에 저장, 켜면 iCloud(CloudKit 비공개 DB)로 같은 Apple 계정 기기끼리 동기화 (계정 · 로그인 없음)

## 시작하기

1. `Lavie.xcodeproj` 열기 → 팀 `QN943833XG`, 번들 ID `com.kkang.lavie.app`
2. 시뮬레이터에서 정리를 쓰려면 API 키 파일을 만든다 (git에 안 올라감)

   `Lavie/Config/Secrets.plist`
   ```xml
   <?xml version="1.0" encoding="UTF-8"?>
   <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
   <plist version="1.0"><dict><key>ANTHROPIC_API_KEY</key><string>sk-ant-…</string></dict></plist>
   ```

### 인증 방식

| 빌드 | 인증 |
|---|---|
| 시뮬레이터 | `Secrets.plist`의 API 키. 없으면 가짜 파서(MockDayParser) |
| 실기기 (Debug · Release) | App Attest. 클라이언트 ID는 `Lavie/Services/Secrets.swift` |

- `Secrets.plist`는 기기용 빌드(Debug 포함)와 Release에서 빠진다 (`EXCLUDED_SOURCE_FILE_NAMES`). 폰에 설치되는 앱에는 키가 없다.
- App Attest는 시뮬레이터에서 동작하지 않는다. Anthropic 콘솔의 App integrations에 팀 ID + 번들 ID로 등록돼 있다.
- 엔타이틀먼트: Debug `Config/Lavie.entitlements`(development), Release `Config/LavieRelease.entitlements`(production).

### iCloud 동기화

- 컨테이너 `iCloud.com.kkang.lavie.app`, 비공개 DB. `Services/CloudSync.swift`가 저장소를 연다.
- 온보딩 3쪽 "iCloud에 백업"(기본 켬) · 설정 › 데이터 "iCloud 동기화". 설정에서 바꾸면 **다음 실행부터** 적용.
- 모델 규칙(CloudKit): 고유 제약 없음, 모든 속성은 기본값이나 옵셔널. 하루 하나는 `DayEntry.findOrCreate`로 지키고, 겹치면 `DayDedupe`가 실행할 때 · 받아 온 뒤 합친다. **`DayEntry(date:)`를 직접 만들지 말 것.**
- 시뮬레이터는 샘플 데이터가 올라가지 않게 iCloud를 쓰지 않는다(`-LVSimCloud YES`로만). 샘플은 시뮬레이터 · 로컬 저장소에만 넣는다.
- Debug 빌드는 CloudKit **development** 환경, Release(TestFlight · App Store)는 **production** 환경이라 서로 데이터가 안 보인다.
- **출시 전**: [CloudKit Console](https://icloud.developer.apple.com) › `iCloud.com.kkang.lavie.app` › Schema › **Deploy Schema Changes**로 development 스키마를 production에 배포한다. 스키마는 development에서 첫 동기화 때 만들어진다. 배포 뒤엔 필드를 지우거나 이름을 바꿀 수 없다(추가만).

### 기기에 설치

```sh
xcodebuild -project Lavie.xcodeproj -scheme Lavie -configuration Debug \
  -destination "generic/platform=iOS" -allowProvisioningUpdates build
xcrun devicectl device install app --device <기기 ID> <빌드된 Lavie.app>
```

## 구조

```
Lavie/
  App/        앱 진입, 탭(RootView), 라우터
  Models/     DayEntry · Block · Trip (SwiftData), 값 타입
  Services/   정리(ClaudeDayParser · DayPatch · DayContext · DayOrganizer),
              사진 · 캘린더 · 날씨 · 음악 · 받아쓰기, 하이라이트 단어장(EntityLexicon)
  Features/   Day(하루) · Record(기록하기) · Collect(모아보기) · Trip(여행) · Settings
  Design/     Theme · 공통 컴포넌트 · Duo 펼침(Spread) · 폰트(IBM Plex, OFL)
Config/       엔타이틀먼트, Info.plist(폰트 등록)
LavieTests/   단위 테스트, 실제 API 테스트(ClaudeParserTests), 품질 평가(Eval/)
relay/        장소 검색 중계(Cloudflare Worker). 배포는 relay/README.md
docs/         기능 정리(FEATURES.md), App Store 문구(APPSTORE.md)
```

## 정리(AI) 동작에서 주의할 점

- 모델은 하루 전체가 아니라 **바뀐 것만**(DayPatch: add · update · remove) 돌려준다. 사용자가 고친 값은 덮어쓰지 않는다.
- **`DayContext.instructions`의 예시는 키를 알파벳 순서 · 모든 필드로 쓴다.** 패키지가 스키마 키를 알파벳순으로 보내서 출력 순서가 그렇게 강제되는데, 예시 순서가 다르면 빈 응답이 잦다(첫 기록 약 30%). `DayPatch` · `BlockChange` 필드를 바꾸면 예시도 같이 맞출 것.
- 빈 · 잘린 응답은 한 번 다시 시도한다(시도당 30초 제한).
- 하루 정리는 **기기 날짜 기준 하루 5번**(`OrganizeQuota`). 결과가 붙은 성공과 200자 이상인데 하루 기록이 아니라고 판단된 정리를 세고, 횟수는 iCloud 키값 저장소(동기화를 끄거나 iCloud가 없으면 UserDefaults)에 둔다. 다 쓰면 원문만 저장(`awaitingQuota`)했다가 다음 날 실행 · 복귀 때 오래된 것부터 정리한다.
- 한 번 기록은 **1,000자까지**(`InputCheck.maxLength`). 넘으면 자르지 않고 정리를 막는다.

## 테스트

```sh
# 단위 테스트
xcodebuild test -project Lavie.xcodeproj -scheme Lavie \
  -destination "platform=iOS Simulator,name=iPhone 18 Pro" \
  -only-testing:LavieTests/LavieTests -only-testing:LavieTests/EntityLexiconTests

# 실제 API 테스트 (Secrets.plist 키가 있을 때만 실행)
  … -only-testing:LavieTests/ClaudeParserTests

# 품질 평가 (API 비용 발생, 샘플은 LavieTests/Eval/samples.json · git 제외)
TEST_RUNNER_LAVIE_EVAL=1 TEST_RUNNER_LAVIE_EVAL_MODELS=sonnetMedium \
TEST_RUNNER_LAVIE_EVAL_PROMPTS=v1 TEST_RUNNER_LAVIE_EVAL_RUNS=3 \
  xcodebuild test … -only-testing:LavieTests/EvalTests
# 결과: /tmp/claude-501/eval/results.jsonl, 실행별 원본 runs/
```

## 디버그 실행 옵션 (Debug 빌드)

| 인자 | 동작 |
|---|---|
| `-LVDaysAgo N` | N일 전 날짜로 시작 |
| `-LVRecord YES` | 기록하기 화면을 바로 연다 |
| `-LVTab collect` / `trips` | 시작 탭 지정 |
| `-LVCollectMode map` | 모아보기를 지도로 |
| `-LVOpenTrip YES` | 첫 여행 상세를 연다 |
| `-LVEmptyToday YES` | 오늘 샘플 기록을 지우고 시작 (기록이 있는 상태에서 오늘 빈 하루 확인용) |
| `-LVFakeDayPhotos N` | 빈 하루에 자리 표시 사진 N장을 보여 준다 (사진 권한 없이 "오늘 찍은 사진" 줄 확인용) |
| `-didSeedSampleData YES` | 샘플 데이터를 넣지 않는다. 새로 설치하고 쓰면 기록이 하나도 없는 첫 실행 화면 |
| `-LVSkipOnboarding YES` | 온보딩을 건너뛴다 (개발 빌드는 실행할 때마다 온보딩이 뜬다) |
| `-LVShowTips YES` | 팁(TipKit)을 조건과 상관없이 모두 띄운다 |
| `-LVShowToneTip YES` | 하루요약 말투 팁만 띄운다 |
| `-LVHideTips YES` | 팁을 모두 숨긴다 (화면 캡처용) |
| `-LVSeedRecord first` / `append` | 보고 있는 날에 지어낸 글을 기록하고 정리한다 (`append`는 시안의 하루에 더 기록하기). 실행마다 한 번 |
| `-LVForceFailure 갈래` | 정리를 보내지 않고 실패시킨다: `ourSide`(우리 쪽 문제) · `badInput`(입력 문제) · `offline`(연결 끊김) · `capped`(오늘 정리 상한 도달) |
| `-LVQuotaUsed N` | 오늘 정리를 N번 한 것으로 시작 (`4` → 한 번 남음, `5` → 상한) |
| `-LVSlowOrganize N` | 정리를 N초 늦춘다 (10초 · 20초 뒤 바뀌는 "정리하고 있어요" 문구 확인용) |
| `-LVQuotaOff YES` | 하루 정리 상한을 적용하지 않는다 (설정 › 개발용 "정리 상한 끄기") |
| `-LVSimCloud YES` | 시뮬레이터에서도 iCloud 저장소로 연다 (iCloud 로그인 안 된 시뮬레이터에서 상태 문구 확인용) |
| `-LVOffline YES` | 계속 오프라인으로 본다 |
| `-LVOfflineFor N` | N초 동안 오프라인으로 보다가 다시 연결 (자동 정리 · 알림 확인용) |
| `-LVMockParser YES` | API를 부르지 않고 가짜 정리 결과를 쓴다 |
| `-LVRecordText "…"` | 기록하기 화면 입력창을 채워 연다 |
| `-LVStripPlaces YES` | 모든 장소 좌표를 지운다 (사진 위치 · 지도 검색으로 다시 채우고, 확인 안 된 장소 · 확인 시트를 본다) |
| `-LVShareCard A` / `C` / `all` | 보고 있는 날의 공유 편집을 열고, 카드 PNG(기본 · `-names` 이름 보이기 · `-nosong` 음악 빼기)를 `/tmp/claude-501/share-out/`에 쓴다. `-LVShareSize story` / `feed`로 크기 하나만 |
| `-LVHinge book` / `tabletop` / `open` | Duo 경첩 자세를 흉내 낸다 (시뮬레이터는 경첩을 바꿀 수 없다). `book`: 접는 선을 화면 가운데 세로로 보고 펼친 두 페이지를 맞춘다 · `tabletop`: 가로 선으로 보고 위 내용 / 아래 조작 (하루 탭 · 기록하기) · `open`: 다 펼침(지금 그대로). 방향은 화면 모양과 상관없이 고정 |
| `-LVForceTall YES` / `NO` | Duo 펼침 화면의 모아보기 · 여행 상세를 창 모양과 상관없이 위 · 아래(`YES`) / 왼쪽 · 오른쪽(`NO`)으로 나눈다 (시뮬레이터는 CLI로 돌릴 수 없다). 반쯤 접은 자세(`-LVHinge`)가 있으면 그쪽이 우선 |

시뮬레이터 앱은 처음 실행할 때(온보딩을 마칠 때) 예시 데이터를 넣는다. 폰에는 넣지 않는다.

## 원칙

- 지난 하루를 **기록**하는 앱이다. 여행 · 일정을 미리 계획하는 기능은 넣지 않는다.
- 화면 문구에 "AI"라고 쓰지 않는다 (추천, 하루요약).
- 코드 · 테스트 · 주석에 실제 개인 기록을 쓰지 않는다. 예시는 지어낸 내용으로.
