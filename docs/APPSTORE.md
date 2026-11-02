# App Store 등록 문구

App Store Connect에 넣을 문구 초안 (한국어, 1.0). 기능 근거는 [FEATURES.md](FEATURES.md). 글자 수 제한은 괄호 안, 초안 옆 숫자는 실제 글자 수.

## 이름 · 부제

**이름** (30자) — 홈 화면 이름과 같은 **라비** (2 · 2026-10-26 확정)

- App Store 이름은 다른 앱과 겹칠 수 없다. "라비"가 이미 쓰이고 있어 저장이 안 되면 "라비 LaVie"로 한다.

**부제** (30자)

**말하듯 쓰기만 하면 정리되는 하루 기록** (21 · 2026-10-26 확정)

이름 · 부제에 들어간 단어는 검색에 이미 잡히므로 키워드에서 뺐다(라비, 하루, 기록, 정리). "일기"는 이름 · 부제에 없어서 키워드에 넣었다.

## 프로모션 텍스트 (170자)

심사 없이 언제든 바꿀 수 있다. 시즌 · 업데이트 소식에 쓴다.

> 오늘 있었던 일을 친구한테 말하듯 쓰면, 라비가 아침부터 밤까지 다섯 칸에 정리해요. 그날 찍은 사진은 알아서 붙고, 기분 · 날씨 · 오늘의 음악까지 하루가 한 장에 모여요.

## 키워드 (100자, 쉼표로 구분 · 띄어쓰기 없이)

```
다이어리,일기장,감성일기,사진일기,여행일기,여행기록,음성일기,기분,무드,회고,추억,데일리,라이프로그,타임라인,맛집,캘린더,기록장,말로쓰는일기,일상,메모,기억,감정,오늘,일기,AI
```

- 지금 99자. "AI"와 "일기"를 따로 넣어도 App Store가 조합해서 "AI 일기" 검색에 잡힌다. App Store Connect 입력란의 남은 글자 수로 한 번 더 확인할 것.
- 단수 · 복수, 이름 · 부제와 겹치는 말은 넣지 않는다.
- 경쟁 앱 이름은 넣지 않는다(심사 거절 사유).

## 설명 (4,000자)

짧게 쓴다. 앱 페이지에서는 처음 세 줄 정도만 보이고 나머지는 "더 보기"로 접힌다.

```
쓰기만 하면 하루가 정리돼요.

오늘 있었던 일을 편하게 이야기하면, 라비가 AI로 아침부터 밤까지 정리해서 하루를 기록해요. 다닌 곳 · 먹은 것 · 만난 사람을 나누고, 하루요약과 기분 · 날씨도 함께 채워요.

· 그날 찍은 사진은 시간에 맞는 칸에 알아서 붙어요
· 기분 · 날씨 · 오늘의 음악을 한 장의 카드에 모아요
· 다녀온 날들을 여행으로 묶으면 경로 지도와 사진이 한곳에 모여요
· 달력과 지도로 지난 날을 다시 보고, 하루를 공유 카드로 만들어요

계정 없이 쓰고, 기록은 내 iPhone과 내 iCloud에만 저장돼요. 하루 정리는 동의한 뒤에만 그날 쓴 글을 Anthropic의 Claude로 보내요. 사진 원본과 녹음은 보내지 않아요.
```

## 카테고리 · 기타

| 항목 | 값 |
|---|---|
| 주 카테고리 | 라이프스타일 |
| 부 카테고리 | 여행 |
| 연령 등급 | 4+ (설문 모두 "없음") |
| 저작권 | 2026 (본인 이름 또는 사업자명) |
| 지원 URL | 필요. 간단한 소개 페이지나 노션 공개 페이지로 충분 |
| 개인정보처리방침 URL | https://lavie-privacy.pages.dev (앱 설정에도 링크) |
| 마케팅 URL | 선택 |

## 심사 메모 (App Review Information › Notes)

```
LaVie is a diary app. Users write (or dictate on-device) what happened during a day, and the app organizes it into five time slots using Anthropic's Claude API.

- No account or login is required.
- Before the first organize request, the app asks for explicit consent and shows what is sent (the day's text, photo capture times and approximate locations rounded to 2 decimals). Photos and audio are never sent. Declining keeps the text saved locally without sending anything.
- API requests are authenticated with App Attest; no API key ships in the app.
- Organizing is limited to 3 times per day per device.
- Place search uses a relay server for Naver Local Search; weather uses WeatherKit.

To test: finish onboarding, tap 기록하기 on the day screen, type a few sentences about a day, and tap 하루 정리하기.
```

## 스크린샷

### 크기

- 6.9형 iPhone(1320×2868 세로)만 올리면 작은 화면 크기는 자동으로 줄여 쓴다. 제출 전 App Store Connect에서 그해 필수 크기를 한 번 확인할 것.
- iPhone 전용 앱이라 iPad 스크린샷은 필요 없다.
- 최대 10장, 처음 3장이 검색 결과에 보인다.

### 그냥 캡처 vs 문구 넣은 이미지

캡처 그대로도 심사는 통과한다. 다만 검색 결과에서 처음 3장으로 앱을 고르기 때문에, **위에 짧은 문구 + 아래 캡처**로 만든 이미지가 훨씬 잘 읽힌다. 라비는 "쓰면 → 정리된다"는 흐름을 보여 줘야 해서 문구가 특히 도움이 된다.

- 캡처는 시뮬레이터(가장 큰 iPhone)에서 예시 데이터로 찍는다. 실제 기록을 쓰지 않는다.
- 상태 바는 `xcrun simctl status_bar booted override --time 9:41 --batteryLevel 100 --cellularBars 4`로 정리한다.
- 배경은 그날의 색 · 시간대 파스텔 색을 장마다 바꾸고, 글꼴은 앱과 같은 IBM Plex Sans KR.

### 순서 · 문구 초안

| # | 화면 | 문구 |
|---|---|---|
| 1 | 기록하기(반말로 편하게 쓴 글, 하이라이트) | 친구한테 말하듯 쓰면 |
| 2 | 하루 화면(다섯 칸이 채워진 날) | 라비가 하루를 정리해요 |
| 3 | 하루 요약 카드 확대 | 기분 · 날씨 · 오늘의 음악까지 한 장에 |
| 4 | 오늘의 사진 · 블록에 붙은 사진 | 그날 찍은 사진은 알아서 |
| 5 | 여행 상세(경로 지도) | 여행은 다녀온 날들을 묶어서 |
| 6 | 모아보기 달력 | 날마다 다른 색으로 채워지는 달력 |
| 7 | 공유 카드 편집 | 하루를 카드 한 장으로 |
| 8 | 온보딩 3쪽 또는 설정 | 계정 없이, 내 iPhone과 내 iCloud에 |

디버그 실행 옵션(`-LVTab` · `-LVRecordText` · `-LVOpenTrip` · `-LVShareCard` 등, README 참고)으로 각 화면을 바로 열 수 있어서 캡처를 스크립트로 뽑을 수 있다.

### 미리보기 영상 (선택)

온보딩의 정리 애니메이션처럼 "글 → 다섯 칸" 장면을 15~30초로 찍으면 첫 장 대신 자동 재생된다. 1.0에는 없어도 된다.
