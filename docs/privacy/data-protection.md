# 데이터 보호 결정 (2026-10-25)

## 앱이 기기에 두는 파일

| 파일 | 위치 | 내용 | 잠긴 동안 접근 필요 |
|---|---|---|---|
| SwiftData 저장소 `default.store` (+ `-wal`, `-shm`, CloudKit 미러링 메타데이터) | Library/Application Support | 기록 전체, 썸네일 | **예**: CloudKit 무음 푸시로 잠긴 상태에서 앱이 깨어나 받아 오기 · 보내기를 한다 (`UIBackgroundModes: remote-notification`) |
| UserDefaults plist | Library/Preferences | 설정, 동의 여부, 정리 횟수, 기록하기 임시저장 글(날짜별, 이 기기에만) | 예 (실행 시 바로 읽음) |
| URL 캐시 `Cache.db` | Library/Caches | 앨범아트 등 GET 응답 | 아니요 (캐시라 실패해도 됨) |
| App Attest 키 · 토큰 | Keychain (`AfterFirstUnlockThisDeviceOnly`, 패키지 기본) | 인증 정보 | 예 |
| 공유 카드 이미지 | 메모리만. 공유 시트 · 사진첩 저장은 시스템이 처리 | — | — |
| 임시 파일 | 개발용(`#if DEBUG`)만: CloudKit 스키마 초기화 저장소, `/tmp` 공유 카드 PNG | — | — |

앱이 직접 만드는 캐시 · 내보내기 · 임시 파일은 출시 빌드에 없다. 그래서 "백그라운드 접근이 필요 없는 파일만 Complete로" 할 대상이 사실상 URL 캐시뿐이다.

## 보호 등급 비교

| 등급 | 잠긴 동안 | 라비 저장소에 쓰면 |
|---|---|---|
| Complete | 잠기면 약 10초 뒤 읽기 · 쓰기 불가 | 잠긴 상태의 CloudKit 받아 오기 실패. 무음 푸시로 **잠긴 채 실행**되면 저장소를 못 열어 `CloudSync.makeContainer`의 `fatalError`로 **크래시** |
| CompleteUnlessOpen | 열려 있던 파일만 계속 사용, 이미 있는 파일을 새로 열 수 없음 | 잠긴 채 실행되면 위와 같이 못 엶. SQLite가 WAL · shm을 다시 여는 경우도 실패 가능 |
| CompleteUntilFirstUserAuthentication (기본) | 재시동 뒤 첫 잠금 해제부터 사용 가능 | 지금 상태. 백그라운드 동기화 · 다시 연결 시 자동 정리 · 앞으로의 위젯 모두 동작 |

고려한 기능:
- **CloudKit 백그라운드 동기화**: 잠긴 동안 다른 기기의 기록을 받아 와야 한다 → 저장소는 잠긴 동안 열려야 한다.
- **다시 연결 시 자동 정리**(`DayOrganizer.resumeWaiting`): 앱이 백그라운드에 있다 연결되면 저장소를 읽고 쓴다.
- **앞으로의 위젯**: 위젯은 잠금 화면에서 저장소(앱 그룹)를 읽는다 → Complete면 잠금 화면 위젯이 빈칸이 된다.

## 결정

1. **저장소 보호 등급은 기본값(CompleteUntilFirstUserAuthentication) 유지.** 바꾸면 백그라운드 실행 시 크래시 · 동기화 실패 위험이 있다.
2. **`com.apple.developer.default-data-protection` 엔타이틀먼트는 넣지 않는다.** `NSFileProtectionComplete`로 두면 저장소까지 Complete가 되어 1번의 문제가 생긴다. 기본값과 같은 값을 명시하는 건 효과가 없다.
3. **구현함: 검색 요청은 디스크 캐시를 남기지 않는다.**
   - 기본 `URLSession.shared`는 GET 응답을 `Library/Caches/<번들 ID>/Cache.db`에 **URL째** 저장한다. 장소 검색(`/local?query=장소 이름`)과 노래 검색(`term=제목`)이 기록에서 나온 내용이라, 기록 저장소와 별개로 기기에 남고 있었다.
   - `URLSession.noStore`(ephemeral, `urlCache = nil`, 쿠키 없음)를 추가하고 `NaverPlaceSearch` · `MusicSearch.itunes` · `MusicArtwork.search`에서 쓴다 (`Lavie/Services/NaverPlaceSearch.swift`). 검색은 원래 매번 새로 했으므로 동작 변화 없음.
   - Apple Music 카탈로그 검색은 MusicKit(`MusicDataRequest`)이 처리하므로 그대로 둔다.
   - Caches 폴더 자체를 Complete로 바꾸는 방법은 쓰지 않았다: Claude 요청 · 앨범아트가 잠긴 동안 캐시에 쓰다 실패할 수 있고, 위 조치로 민감한 검색어는 이미 남지 않는다.
4. **구현함: 중계 서버 로그 끄기.** `relay/wrangler.toml`에 `[observability] enabled = false`. 다시 배포해야 적용된다.

## 더 할 수 있는 것 (권장, 구현 안 함)

- **CloudKit 암호화 필드** (`@Attribute(.allowsCloudEncryption)`): 사용자가 iCloud 고급 데이터 보호를 켜면 이 필드는 종단 간 암호화된다(Apple: "third-party app data stored in … CloudKit encrypted fields and assets are end-to-end encrypted"). 다만
  - production 스키마는 이미 배포됐다(TestFlight 동기화 확인, 2026-10-24). **배포된 필드의 암호화 여부는 바꿀 수 없다.** 기존 필드(`text`, `inputs` 등)에 적용하려면 새 필드를 만들어 옮기는 마이그레이션이 필요하고, 옛 필드에 남은 값도 따로 비워야 한다.
  - iCloud 키체인을 잃거나 종단 간 데이터를 재설정하면 암호화 필드는 복구할 수 없다.
  - 그래서 출시 전에는 하지 않고, 1.x에서 실제 기기 두 대로 시험한 뒤 결정한다. 새로 추가하는 민감한 필드는 처음부터 암호화 필드로 만드는 것을 권한다.
- **앱 잠금**은 이미 있다(Face ID · 기기 암호, 앱 전환기 가림). 잠금을 켠 사용자는 화면 노출 위험이 줄어든다.
- 위젯을 만들 때는 앱 그룹 공유 저장소에 요약만 따로 두고, 보호 등급은 기본값으로 둔다.
