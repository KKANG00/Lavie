// 라비 장소 검색 중계: 앱 → 이 Worker → 네이버 API HUB 지역 검색
// - 네이버 키는 Worker 비밀값(NAVER_KEY_ID, NAVER_KEY)에만 있다. 앱에는 없다
// - 앱은 X-Lavie-Token(APP_TOKEN)을 보내야 한다. 남용 막기용 가벼운 확인 (+ IP당 분당 제한)
// - 응답은 앱이 쓰기 쉬운 모양으로 바꿔 준다: 이름(태그 제거) · 주소 · 위도/경도

const NAVER_LOCAL = "https://naverapihub.apigw.ntruss.com/search/v1/local";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method !== "GET" || url.pathname !== "/local") {
      return json({ error: "not_found" }, 404);
    }
    if (!env.APP_TOKEN || request.headers.get("X-Lavie-Token") !== env.APP_TOKEN) {
      return json({ error: "unauthorized" }, 401);
    }
    const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
    if (env.LIMITER) {
      const { success } = await env.LIMITER.limit({ key: ip });
      if (!success) return json({ error: "rate_limited" }, 429);
    }
    const query = (url.searchParams.get("query") ?? "").trim();
    if (!query || query.length > 100) return json({ error: "bad_query" }, 400);

    const upstream = new URL(NAVER_LOCAL);
    upstream.searchParams.set("query", query);
    upstream.searchParams.set("display", "5");
    const response = await fetch(upstream, {
      headers: {
        "X-NCP-APIGW-API-KEY-ID": env.NAVER_KEY_ID ?? "",
        "X-NCP-APIGW-API-KEY": env.NAVER_KEY ?? "",
      },
    });
    if (!response.ok) {
      // 네이버 오류 메시지(키 값은 들어 있지 않다)를 앞부분만 함께 돌려줘서 원인을 볼 수 있게 한다
      const detail = (await response.text()).slice(0, 300);
      return json({ error: "upstream", status: response.status, detail }, 502);
    }
    const data = await response.json();
    const places = (data.items ?? []).map(toPlace).filter(Boolean);
    return json({ places });
  },
};

// mapx · mapy: WGS84 경위도 × 10^7 정수 문자열 (2023년 이후 형식)
function toPlace(item) {
  const longitude = Number(item.mapx) / 1e7;
  const latitude = Number(item.mapy) / 1e7;
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude) || latitude === 0) return null;
  return {
    name: stripTags(item.title ?? ""),
    address: item.roadAddress || item.address || null,
    category: item.category || null,
    latitude,
    longitude,
  };
}

function stripTags(text) {
  return text
    .replace(/<[^>]*>/g, "")
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'");
}

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}
