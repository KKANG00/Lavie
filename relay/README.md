# lavie-search (Cloudflare Worker)

장소 확인 시트의 후보 검색을 네이버 API HUB 지역 검색으로 중계한다. 네이버 키는 앱에 넣지 않는다.

```sh
cd relay
npx wrangler secret put NAVER_KEY_ID   # API HUB의 API Key ID
npx wrangler secret put NAVER_KEY      # API HUB의 API Key
npx wrangler secret put APP_TOKEN      # 앱이 보내는 X-Lavie-Token (Lavie/Config/Relay.plist와 같은 값)
npx wrangler deploy
```

- `GET /local?query=성수 카페` → `{ "places": [{ name, address, category, latitude, longitude }] }`
- IP당 분당 30회 제한. 무료 플랜(하루 10만 요청)으로 충분하다.
- 네이버가 주소 · 헤더를 바꾸면 여기만 고치면 된다 (앱은 그대로).
