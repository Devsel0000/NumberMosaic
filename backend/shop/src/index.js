// 데일리모자이크 상점/재화 API (Cloudflare Workers + D1).
//
// 세 가지 재화 출처를 다룬다:
//   1. 유료 픽 구매 — Google Play Billing 영수증을 Google Play Developer API로
//      검증한 뒤에만 지급 (POST /verify-purchase). 첫 구매(sku당 1회)는 2배 지급.
//   2. 무료 일일 보상 — 데일리 챌린지/일반모드 완료 시 하루 한 번씩
//      (GET /reward-token → POST /claim-reward). 계정 시스템이 없어서 서명된
//      토큰으로 "서버를 거치지 않은 조작"만 막는다 — leaderboard 백엔드의
//      데일리 토큰과 같은 설계(backend/leaderboard/README.md 참고).
//   3. 광고 시청 보상 — AdMob SSV(서버 사이드 검증) 콜백에서만 지급
//      (GET /admob-ssv). 이건 Google이 서명하므로 위 두 가지보다 훨씬 안전함.
//
// 아직 Play Console/AdMob 계정이 실제로 연결되지 않아서 1번과 3번은 실사용
// 전에 반드시 실제 콜백으로 재검증 필요 — README.md 참고.
//
// 라우트:
//   POST /verify-purchase   { uid, sku, purchase_token }
//   GET  /balance?uid=...
//   GET  /entitlements?uid=...
//   GET  /reward-token?uid=&date=&reward_type=daily_challenge|normal_mode&difficulty=0-2
//   POST /claim-reward      { uid, date, reward_type, difficulty, token }
//   GET  /admob-ssv         (AdMob가 직접 호출 — 사람이 호출하는 API 아님)
//   POST /purchase-item     { uid, item_id }           — 픽으로 코스메틱(개별 색상/아바타 아이콘) 구매
//   GET  /owned-items?uid=...
//   POST /spend-pix         { uid, reason, nonce }     — 게임 내 힌트 등 반복 소비
//   POST /link-account      { device_uid, auth_code, choice? } — 기기 uid를 구글 계정에 연결

// sku -> 지급할 픽 개수. shop.gd의 PIX_PACKS와 반드시 맞춰야 한다.
//
// 이 값이 예전엔 pix_300/550/1200/2600으로 클라이언트(pix_100/400/800/2000)와
// 완전히 다른 sku를 쓰고 있었다 — 클라이언트가 실제로 보내는 sku는 여기 하나도
// 없어서(pix_100만 우연히 겹침) 나머지 세 상품은 결제해도 unknown_sku로
// 거부되거나(등록 전이라 지금은 도달 전이지만) 지급량이 클라이언트 표시가와
// 완전히 다르게 나갈 뻔했다.
const PIX_AMOUNTS = {
	pix_100: 100,
	pix_400: 400,
	pix_800: 800,
	pix_2000: 2000,
};

// id의 "30d"는 처음 정한 기간이 남은 것이다. 2026-10-06 소유자 결정으로 90일이 됐지만 Play 상품 ID는
// 바꿀 수 없어(만든 ID는 지워도 재사용 불가) 그대로 둔다. **id를 기간에 맞춰 바꾸지 말 것.**
const AD_REMOVAL_SKU = "ad_removal_30d";
const AD_REMOVAL_DAYS = 90;

// ---------- 픽으로 사는 코스메틱/힌트 ----------
//
// item_id -> 가격(픽). 한 번 사면 계속 소유하는 것들(개별 색상, 아바타 아이콘).
// scripts/ui/customize_presets.gd의 같은 id 항목과 반드시 맞춰야 한다 — 단,
// 실제로 얼마를 깎을지는 항상 이 표를 기준으로 하고 클라이언트가 보낸 가격은
// 절대 믿지 않는다(클라이언트가 price:0을 보내도 서버가 무시하게).
const PIX_ITEM_PRICES = {
	color_bg_lavender_mist: 80,
	color_bg_charcoal_rose: 80,
	color_fill_forest: 80,
	color_fill_burgundy: 80,
	color_empty_mint_cream: 60,
	color_empty_lilac: 60,
	color_font_forest: 60,
	color_font_burgundy: 60,
	avatar_icon_cat: 50,
	avatar_icon_fox: 50,
	avatar_icon_panda: 50,
	avatar_icon_owl: 50,
	avatar_icon_penguin: 50,
	avatar_icon_lion: 50,
	// 테마 묶음 — docs/pricing.xlsx의 "특수 텍스쳐" 등급. 시트는 800이지만 2026-10-05
	// 소유자 결정으로 전부 1000. 테마 하나를 사면
	// scripts/ui/customize_presets.gd의 THEMES가 배경/채우기/비우기/글자색 4개를
	// 한 번에 열어준다(그 색들은 낱개로는 팔지 않으므로 여기 표에도 없다 —
	// 소유 판정은 항상 이 테마 id 하나로 한다).
	theme_wood: 1000,
	theme_leaf: 1000,
	theme_water: 1000,
	theme_metal: 1000,
	theme_marble: 1000,
	theme_cherry: 1000,
	theme_sky: 1000,
	theme_sand: 1000,
	theme_snow: 1000,
	theme_night: 1000,
	theme_slate: 1000,
};

// reason -> 가격(픽). owned_items와 달리 반복 구매가 정상이라(힌트는 여러 번
// 쓴다) 소유권으로 dedup하지 않고, 요청마다 새 nonce로 소비만 기록한다.
// scripts/ui/game.gd의 힌트 버튼 가격과 반드시 맞춰야 한다.
const HINT_PRICES = {
	hint_reveal_cell: 20, // 한 칸 보기 — 선택한 칸을 정답대로 채워줌
	hint_reveal_clue: 60, // 단서 하나 보기 — 선택한 단서의 3x3 이웃을 전부 정답대로 채워줌
	hint_add_clue: 40, // 단서 추가 — 선택한 칸의 숨겨진 단서 숫자를 보여줌
};

// 일반 모드 완료 보상: 하루 한 번, 난이도 무관(CUSTOM 포함) 10픽(2026-10-05 소유자 결정).
// 예전엔 그날 깬 최고 난이도 기준 2/5/10(pricing.xlsx)이었고 CUSTOM은 제외였다.
const NORMAL_MODE_PIX = 10;
const DAILY_CHALLENGE_PIX = 10;
const AD_REWARD_PIX = 50;
const AD_REWARD_DAILY_CAP = 2;
// 한 달(UTC 기준 reward_date의 YYYYMM)에 데일리를 N번 깨면 한 번 더 주는 보너스.
// 클라이언트 표시용 사본은 scripts/ui/daily.gd의 MONTHLY_MILESTONE_PIX — 양쪽을 같이 고칠 것
// (tools/backend_check/price_parity_test.mjs가 검사한다).
const MONTHLY_MILESTONE_PIX = {
	7: 50,
	14: 50,
	21: 100,
	28: 200,
};

const MAX_UID_LEN = 64;
const REWARD_TOKEN_VALID_SECONDS = 24 * 3600;
const DATE_SLOP_DAYS = 1; // 기기와 서버(UTC)의 날짜 경계 오차 허용 범위

const CORS_HEADERS = {
	"Access-Control-Allow-Origin": "*",
	"Access-Control-Allow-Methods": "GET, POST, OPTIONS",
	"Access-Control-Allow-Headers": "Content-Type, Authorization",
};

function json(data, status = 200) {
	return new Response(JSON.stringify(data), {
		status,
		headers: { "Content-Type": "application/json", ...CORS_HEADERS },
	});
}

// ---------- 요청 한도(rate limit) ----------
//
// backend/leaderboard/src/index.js의 checkRateLimit과 같은 설계·이유 —
// 계정이 없어 uid를 신뢰할 수 없으므로 cf-connecting-ip를 키로 쓴다.
async function checkRateLimit(env, binding, request) {
	const limiter = env[binding];
	if (!limiter) return true;
	const ip = request.headers.get("cf-connecting-ip") || "unknown";
	try {
		const { success } = await limiter.limit({ key: `${binding}:${ip}` });
		return success;
	} catch (_e) {
		return true;
	}
}

function tooManyRequests() {
	return json({ error: "rate_limited" }, 429);
}

function todayUtc() {
	const d = new Date();
	return `${d.getUTCFullYear()}${String(d.getUTCMonth() + 1).padStart(2, "0")}${String(d.getUTCDate()).padStart(2, "0")}`;
}

// "YYYYMMDD" → 그 날 00:00 UTC의 밀리초. 형식이 틀렸거나 실제로 존재하지 않는
// 날짜(예: 20259999, 20260231)면 null.
function dateToUtcMs(dateStr) {
	if (!/^\d{8}$/.test(dateStr)) return null;
	const y = Number(dateStr.slice(0, 4));
	const m = Number(dateStr.slice(4, 6));
	const d = Number(dateStr.slice(6, 8));
	const ms = Date.UTC(y, m - 1, d);
	const back = new Date(ms);
	if (back.getUTCFullYear() !== y || back.getUTCMonth() !== m - 1 || back.getUTCDate() !== d) {
		return null;
	}
	return ms;
}

// 보상 청구에서 가장 중요한 검증. 예전엔 날짜를 /^\d{8}$/로만 확인해서, 하루
// 한 번 제한(daily_rewards의 PK)이 "날짜당" 제한일 뿐이라는 걸 그대로 악용할 수
// 있었다 — date=19700101, 19700102, ... 로 바꿔가며 호출하면 300만 개가 넘는
// 서로 다른 날짜로 픽을 무한 발급받을 수 있었다. 이제 오늘 ±1일만 허용한다.
function withinDateSlop(dateStr) {
	const ms = dateToUtcMs(dateStr);
	if (ms === null) return false;
	const day = Math.floor(ms / 86400000);
	const today = Math.floor(Date.now() / 86400000);
	return Math.abs(day - today) <= DATE_SLOP_DAYS;
}

function base64UrlEncode(bytes) {
	let binary = "";
	for (const b of new Uint8Array(bytes)) binary += String.fromCharCode(b);
	return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function base64UrlDecode(str) {
	const padded = str.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((str.length + 3) % 4);
	const binary = atob(padded);
	const bytes = new Uint8Array(binary.length);
	for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
	return bytes;
}

// ECDSA DER 서명(SEQUENCE{ INTEGER r, INTEGER s })을 Web Crypto가 요구하는
// raw r||s(각 32바이트, P-256 기준) 형식으로 변환한다. Google 쪽 서명 시스템은
// 보통 DER을 쓰는데 Web Crypto의 verify()는 DER을 못 읽고 raw만 받아서 필요함.
function derToRawEcdsaSignature(der, componentLength = 32) {
	let offset = 0;
	if (der[offset++] !== 0x30) throw new Error("invalid_der_sequence");
	let seqLen = der[offset++];
	if (seqLen & 0x80) {
		const numBytes = seqLen & 0x7f;
		seqLen = 0;
		for (let i = 0; i < numBytes; i++) seqLen = (seqLen << 8) | der[offset++];
	}
	function readInt() {
		if (der[offset++] !== 0x02) throw new Error("invalid_der_integer");
		let len = der[offset++];
		let bytes = der.slice(offset, offset + len);
		offset += len;
		while (bytes.length > componentLength && bytes[0] === 0x00) {
			bytes = bytes.slice(1);
		}
		if (bytes.length < componentLength) {
			const padded = new Uint8Array(componentLength);
			padded.set(bytes, componentLength - bytes.length);
			bytes = padded;
		}
		return bytes;
	}
	const r = readInt();
	const s = readInt();
	const raw = new Uint8Array(componentLength * 2);
	raw.set(r, 0);
	raw.set(s, componentLength);
	return raw;
}

// 서명이 이미 raw r||s(64바이트, P-256 기준)면 그대로 두고, 그보다 길면(보통
// DER은 패딩 때문에 70~72바이트) DER로 보고 변환한다 — 실제 콜백을 받아보기
// 전엔 어느 쪽인지 100% 확신할 수 없어서 방어적으로 둘 다 처리.
function normalizeEcdsaSignature(sigBytes, componentLength = 32) {
	if (sigBytes.length === componentLength * 2) {
		return sigBytes;
	}
	return derToRawEcdsaSignature(sigBytes, componentLength);
}

// ---------- 픽 원장 ----------

// ---------- 요청 인증 (2026-09-14) ----------
//
// ⚠️ 예전엔 uid 하나만 알면 누구 요청이든 통과했다. 그런데 리더보드 응답이 순위에 오른
// 모두의 uid를 그대로 내보내고 있어서, 남의 uid로 그 사람의 픽을 쓰거나(/purchase-item,
// /spend-pix) 기록을 건드릴 수 있었다. 이제 uid에 대한 요청은 그 uid의 인증 키를
// Authorization: Bearer 헤더로 함께 보내야 한다. 키 없이 받도록 되돌리지 말 것.
//
// 키는 HMAC(AUTH_HMAC_SECRET, "auth:v1:" + uid)다. 상태를 저장하지 않으므로 두 워커가
// **같은 AUTH_HMAC_SECRET**만 가지면 서로 발급한 키를 검증할 수 있다(두 D1은 별개라
// 공유 표를 둘 수 없다). 발급 경로는 딱 둘:
//   - 기기 uid: 상점 워커 POST /register — uid당 처음 한 번만(registered_uids).
//   - 계정 id: POST /link-account 성공 — 구글 auth code로 본인임을 증명한 뒤에만.
// 비밀값을 바꾸면 모든 키가 무효가 된다(전원 재로그인·재등록 필요). 바꾸지 말 것.
const AUTH_TOKEN_CONTEXT = "auth:v1:";

async function mintAuthToken(env, uid) {
	const key = await crypto.subtle.importKey(
		"raw",
		new TextEncoder().encode(env.AUTH_HMAC_SECRET),
		{ name: "HMAC", hash: "SHA-256" },
		false,
		["sign"]
	);
	const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(AUTH_TOKEN_CONTEXT + uid));
	return base64UrlEncode(sig);
}

// 길이가 같으면 모든 글자를 끝까지 비교한다(어디서 틀렸는지 시간으로 새지 않게).
function constantTimeEqual(a, b) {
	if (a.length !== b.length) return false;
	let diff = 0;
	for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
	return diff === 0;
}

async function isAuthorized(env, request, uid) {
	if (!env.AUTH_HMAC_SECRET || uid === "") return false;
	const header = request.headers.get("Authorization") || "";
	if (!header.startsWith("Bearer ")) return false;
	return constantTimeEqual(header.slice(7).trim(), await mintAuthToken(env, uid));
}

// 비밀값이 아직 안 들어갔으면 401이 아니라 503으로 정직하게 알린다(설정 문제와
// 잘못된 키를 구분하기 위함).
function unauthorized(env) {
	if (!env.AUTH_HMAC_SECRET) return json({ error: "auth_unconfigured" }, 503);
	return json({ error: "unauthorized" }, 401);
}

// 기기 uid의 인증 키를 처음 한 번만 발급한다.
//
// uid당 한 번뿐이라, 키를 잃어버린 기기(앱 데이터 삭제 등)는 같은 uid로 다시 받을 수 없다 —
// 그땐 새 uid로 시작하거나 구글 계정 연결로 되찾는다. 여러 번 발급하게 바꾸면 uid를 아는
// 누구나 키를 받아갈 수 있어 인증이 의미가 없어진다. 되돌리지 말 것.
//
// 이 코드가 배포되기 전부터 쓰던 기기는 등록 기록이 없으므로 처음 요청하는 쪽이 받는다
// (선착순). uid가 새던 리더보드 응답을 같은 배포에서 막았고, 출시 전이라 감수한다.
const DEVICE_UID_PATTERN = /^[A-Za-z0-9_-]{8,64}$/;

async function handleRegister(request, env) {
	if (!env.AUTH_HMAC_SECRET) return json({ error: "auth_unconfigured" }, 503);
	let body;
	try {
		body = await request.json();
	} catch (_e) {
		return json({ error: "invalid_json" }, 400);
	}
	const uid = String(body.uid ?? "").trim();
	// 계정 id("g:" 접두사)는 등록으로 받을 수 없다 — 구글 인증을 거친 연결로만 받는다.
	if (!DEVICE_UID_PATTERN.test(uid) || uid.startsWith(ACCOUNT_ID_PREFIX)) {
		return json({ error: "invalid_uid" }, 400);
	}
	const result = await env.mosaic_shop
		.prepare("INSERT INTO registered_uids (uid, registered_at) VALUES (?1, ?2) ON CONFLICT(uid) DO NOTHING")
		.bind(uid, Math.floor(Date.now() / 1000))
		.run();
	if ((result?.meta?.changes ?? 0) === 0) {
		return json({ error: "already_registered" }, 409);
	}
	return json({ ok: true, uid, auth_token: await mintAuthToken(env, uid) });
}

async function getBalance(env, uid) {
	const row = await env.mosaic_shop.prepare("SELECT balance FROM pix_balances WHERE uid = ?1").bind(uid).first();
	return row ? row.balance : 0;
}

async function creditPix(env, uid, amount) {
	if (amount <= 0) return;
	await env.mosaic_shop
		.prepare(
			`INSERT INTO pix_balances (uid, balance) VALUES (?1, ?2)
			 ON CONFLICT(uid) DO UPDATE SET balance = balance + excluded.balance`
		)
		.bind(uid, amount)
		.run();
}

async function getAdRemovalExpiry(env, uid) {
	const row = await env.mosaic_shop.prepare("SELECT expires_at FROM ad_removal WHERE uid = ?1").bind(uid).first();
	return row ? row.expires_at : null;
}

// 조건부 원자적 차감 — "잔액 >= amount일 때만" 한 문장으로 검사와 차감을 같이
// 하므로 두 요청이 동시에 들어와도 잔액이 음수로 내려가지 않는다(체크 후
// 차감을 따로 하면 그 사이 경쟁 조건이 생길 수 있음). 실제로 깎였으면 true,
// 잔액이 모자라 아무 것도 안 바뀌었으면(uid에 아예 행이 없는 경우 포함) false.
async function debitPix(env, uid, amount) {
	if (amount <= 0) return true;
	const result = await env.mosaic_shop
		.prepare("UPDATE pix_balances SET balance = balance - ?2 WHERE uid = ?1 AND balance >= ?2")
		.bind(uid, amount)
		.run();
	return result.meta.changes > 0;
}

async function refundPix(env, uid, amount) {
	if (amount <= 0) return;
	await env.mosaic_shop.prepare("UPDATE pix_balances SET balance = balance + ?2 WHERE uid = ?1").bind(uid, amount).run();
}

// ---------- 픽으로 코스메틱 구매 (한 번 사면 계속 소유) ----------
//
// 정책: 이미 소유한 아이템이면 재차감 없이 already_owned로 응답한다(재시도
// 안전). 차감 → 소유권 기록 순서로 진행하고, 소유권 INSERT가 실패하면
// 방금 뺀 픽을 되돌린다 — "돈은 나갔는데 아이템은 없음" 상태를 만들지 않기
// 위해서다. 두 문장을 하나의 batch로 묶지 않는 이유: batch는 "조건부 UPDATE가
// 0행을 바꿨다"는 것만으로는 나머지 문장 실행을 막지 못해서(에러를 던지는
// 게 아니라 그냥 0행 갱신일 뿐이라), 잔액이 모자란 상태에서도 소유권 INSERT가
// 그대로 실행돼 공짜로 아이템을 받아가는 구멍이 생긴다.
async function handlePurchaseItem(request, env) {
	let body;
	try {
		body = await request.json();
	} catch (_e) {
		return json({ error: "invalid_json" }, 400);
	}

	const uid = String(body.uid ?? "").trim();
	const itemId = String(body.item_id ?? "").trim();

	if (uid === "" || uid.length > MAX_UID_LEN) return json({ error: "invalid_uid" }, 400);
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	const price = PIX_ITEM_PRICES[itemId];
	if (price === undefined) return json({ error: "unknown_item" }, 400);

	const existing = await env.mosaic_shop.prepare("SELECT 1 FROM owned_items WHERE uid = ?1 AND item_id = ?2").bind(uid, itemId).first();
	if (existing) {
		return json({ ok: true, already_owned: true, balance: await getBalance(env, uid) });
	}

	const debited = await debitPix(env, uid, price);
	if (!debited) {
		return json({ error: "insufficient_balance" }, 402);
	}

	try {
		await env.mosaic_shop
			.prepare("INSERT INTO owned_items (uid, item_id, purchased_at) VALUES (?1, ?2, ?3)")
			.bind(uid, itemId, Math.floor(Date.now() / 1000))
			.run();
	} catch (_e) {
		await refundPix(env, uid, price);
		// 같은 구매가 동시에 두 번 들어와(버튼 연타·재시도) 다른 쪽이 먼저 기록했으면 실패가 아니다.
		const owned = await env.mosaic_shop.prepare("SELECT 1 FROM owned_items WHERE uid = ?1 AND item_id = ?2").bind(uid, itemId).first();
		if (owned) return json({ ok: true, already_owned: true, balance: await getBalance(env, uid) });
		return json({ error: "purchase_failed" }, 500);
	}

	return json({ ok: true, item_id: itemId, balance: await getBalance(env, uid) });
}

async function handleOwnedItems(request, env) {
	const url = new URL(request.url);
	const uid = url.searchParams.get("uid") || "";
	if (uid === "") return json({ error: "missing_uid" }, 400);
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);

	const rows = await env.mosaic_shop.prepare("SELECT item_id FROM owned_items WHERE uid = ?1").bind(uid).all();
	return json({ uid, items: rows.results.map((r) => r.item_id) });
}

// ---------- 픽 소비(게임 내 힌트 등, 반복 구매 가능) ----------
//
// owned_items와 달리 "또 사는 것"이 정상이라 (uid, reason)을 유일하게 두지
// 않는다. 대신 클라이언트가 매 요청마다 새로 만드는 nonce로 "같은 요청이
// 네트워크 재시도 등으로 두 번 처리되는 것"만 막는다(pix_spends.nonce가
// PRIMARY KEY). 차감 → 지출 기록 순서와 실패 시 환불은 handlePurchaseItem과
// 같은 이유로 같은 방식을 쓴다.
async function handleSpendPix(request, env) {
	let body;
	try {
		body = await request.json();
	} catch (_e) {
		return json({ error: "invalid_json" }, 400);
	}

	const uid = String(body.uid ?? "").trim();
	const reason = String(body.reason ?? "").trim();
	const nonce = String(body.nonce ?? "").trim();

	if (uid === "" || uid.length > MAX_UID_LEN) return json({ error: "invalid_uid" }, 400);
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	if (nonce === "") return json({ error: "missing_nonce" }, 400);
	const price = HINT_PRICES[reason];
	if (price === undefined) return json({ error: "unknown_reason" }, 400);

	const existing = await env.mosaic_shop.prepare("SELECT amount FROM pix_spends WHERE nonce = ?1").bind(nonce).first();
	if (existing) {
		return json({ ok: true, already_spent: true, amount_spent: existing.amount, balance: await getBalance(env, uid) });
	}

	const debited = await debitPix(env, uid, price);
	if (!debited) {
		return json({ error: "insufficient_balance" }, 402);
	}

	try {
		await env.mosaic_shop
			.prepare("INSERT INTO pix_spends (nonce, uid, reason, amount, spent_at) VALUES (?1, ?2, ?3, ?4, ?5)")
			.bind(nonce, uid, reason, price, Math.floor(Date.now() / 1000))
			.run();
	} catch (_e) {
		await refundPix(env, uid, price);
		// 같은 nonce가 동시에 두 번 들어와 다른 쪽이 먼저 기록했다 — 한 번만 차감됐으니 성공이다.
		const spent = await env.mosaic_shop.prepare("SELECT amount FROM pix_spends WHERE nonce = ?1").bind(nonce).first();
		if (spent) return json({ ok: true, already_spent: true, amount_spent: spent.amount, balance: await getBalance(env, uid) });
		return json({ error: "spend_failed" }, 500);
	}

	return json({ ok: true, amount_spent: price, balance: await getBalance(env, uid) });
}

async function handleEntitlements(request, env) {
	const url = new URL(request.url);
	const uid = url.searchParams.get("uid") || "";
	if (uid === "") return json({ error: "missing_uid" }, 400);
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);

	const expiresAt = await getAdRemovalExpiry(env, uid);
	const now = Math.floor(Date.now() / 1000);
	return json({
		uid,
		balance: await getBalance(env, uid),
		ad_removed: !!(expiresAt && expiresAt > now),
		ad_removed_until: expiresAt,
	});
}

async function handleBalance(request, env) {
	const url = new URL(request.url);
	const uid = url.searchParams.get("uid") || "";
	if (uid === "") {
		return json({ error: "missing_uid" }, 400);
	}
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	return json({ uid, balance: await getBalance(env, uid) });
}

// ---------- 유료 구매 (Google Play Billing 검증) ----------

// pem: JSON 키 파일의 private_key 값. JSON 안에서 복사하면 줄바꿈이 실제 줄바꿈이 아니라 글자 그대로
// "\n"(역슬래시+n)로 들어온다(2026-10-06 소유자가 실제로 그렇게 등록했다). 그것도 같이 지운다 —
// 안 지우면 atob이 역슬래시에서 터져 모든 결제 검증이 verification_request_failed가 된다.
async function importPrivateKey(pem) {
	const body = pem
		.replace(/\\n/g, "")
		.replace(/-----BEGIN PRIVATE KEY-----/, "")
		.replace(/-----END PRIVATE KEY-----/, "")
		.replace(/[\s"]/g, "");
	const der = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
	return crypto.subtle.importKey(
		"pkcs8",
		der.buffer,
		{ name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
		false,
		["sign"]
	);
}

// GCP 서비스 계정으로 서명한 JWT를 만들어 Google OAuth2 토큰과 교환한다.
// (androidpublisher API를 호출하려면 이 access token이 필요함)
async function getAccessToken(env) {
	const encoder = new TextEncoder();
	const now = Math.floor(Date.now() / 1000);
	const header = { alg: "RS256", typ: "JWT" };
	const claim = {
		iss: env.GOOGLE_SERVICE_ACCOUNT_EMAIL,
		scope: "https://www.googleapis.com/auth/androidpublisher",
		aud: "https://oauth2.googleapis.com/token",
		iat: now,
		exp: now + 3600,
	};
	const signingInput = `${base64UrlEncode(encoder.encode(JSON.stringify(header)))}.${base64UrlEncode(encoder.encode(JSON.stringify(claim)))}`;
	const key = await importPrivateKey(env.GOOGLE_SERVICE_ACCOUNT_PRIVATE_KEY);
	const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, encoder.encode(signingInput));
	const jwt = `${signingInput}.${base64UrlEncode(signature)}`;

	const resp = await fetch("https://oauth2.googleapis.com/token", {
		method: "POST",
		headers: { "Content-Type": "application/x-www-form-urlencoded" },
		body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
	});
	if (!resp.ok) {
		throw new Error(`oauth_token_exchange_failed:${resp.status}`);
	}
	const data = await resp.json();
	return data.access_token;
}

// purchaseState: 0=구매완료, 1=취소, 2=보류. 문서:
// https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.products
async function verifyProductPurchase(env, sku, token) {
	const accessToken = await getAccessToken(env);
	const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${env.PACKAGE_NAME}/purchases/products/${sku}/tokens/${token}`;
	const resp = await fetch(url, { headers: { Authorization: `Bearer ${accessToken}` } });
	if (!resp.ok) return null;
	return resp.json();
}

async function handleVerifyPurchase(request, env) {
	let body;
	try {
		body = await request.json();
	} catch (_e) {
		return json({ error: "invalid_json" }, 400);
	}

	const uid = String(body.uid ?? "").trim();
	const sku = String(body.sku ?? "").trim();
	const token = String(body.purchase_token ?? "").trim();

	if (uid === "" || sku === "" || token === "") {
		return json({ error: "missing_fields" }, 400);
	}
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	if (!PIX_AMOUNTS.hasOwnProperty(sku) && sku !== AD_REMOVAL_SKU) {
		return json({ error: "unknown_sku" }, 400);
	}

	// 이미 처리한 토큰이면(클라이언트 재시도 등) 재지급하지 않고 현재 상태만 돌려준다.
	const existing = await env.mosaic_shop.prepare("SELECT uid FROM purchases WHERE purchase_token = ?1").bind(token).first();
	if (existing) {
		return json({ ok: true, already_processed: true, balance: await getBalance(env, uid) });
	}

	let purchase;
	try {
		purchase = await verifyProductPurchase(env, sku, token);
	} catch (_e) {
		return json({ error: "verification_request_failed" }, 502);
	}
	if (!purchase || purchase.purchaseState !== 0) {
		return json({ error: "purchase_not_valid" }, 402);
	}

	// 픽팩 한정 "첫 구매 2배" — sku별로 이 uid가 전에 이 sku를 산 적이 있는지로 판단.
	const priorForSku = await env.mosaic_shop
		.prepare("SELECT COUNT(*) as cnt FROM purchases WHERE uid = ?1 AND sku = ?2")
		.bind(uid, sku)
		.first();
	const isFirstPurchaseOfSku = !priorForSku || priorForSku.cnt === 0;

	const verifiedAt = Math.floor(Date.now() / 1000);
	await env.mosaic_shop
		.prepare("INSERT INTO purchases (uid, sku, purchase_token, verified_at) VALUES (?1, ?2, ?3, ?4)")
		.bind(uid, sku, token, verifiedAt)
		.run();

	let pixToGrant = PIX_AMOUNTS[sku] || 0;
	if (pixToGrant > 0 && isFirstPurchaseOfSku) {
		pixToGrant *= 2;
	}
	await creditPix(env, uid, pixToGrant);

	if (sku === AD_REMOVAL_SKU) {
		// 이미 활성 상태에서 또 사면 지금부터가 아니라 만료 시점부터 AD_REMOVAL_DAYS(90일) 연장.
		const currentExpiry = await getAdRemovalExpiry(env, uid);
		const base = currentExpiry && currentExpiry > verifiedAt ? currentExpiry : verifiedAt;
		const newExpiry = base + AD_REMOVAL_DAYS * 86400;
		await env.mosaic_shop
			.prepare(
				`INSERT INTO ad_removal (uid, expires_at) VALUES (?1, ?2)
				 ON CONFLICT(uid) DO UPDATE SET expires_at = excluded.expires_at`
			)
			.bind(uid, newExpiry)
			.run();
	}

	return json({ ok: true, pix_granted: pixToGrant, balance: await getBalance(env, uid) });
}

// ---------- 무료 일일 보상 (서명 토큰 + dedup) ----------

async function importHmacKey(env) {
	const encoder = new TextEncoder();
	return crypto.subtle.importKey(
		"raw",
		encoder.encode(env.SHOP_HMAC_SECRET),
		{ name: "HMAC", hash: "SHA-256" },
		false,
		["sign", "verify"]
	);
}

async function mintRewardToken(env, uid, date, rewardType, difficulty) {
	const encoder = new TextEncoder();
	const payload = JSON.stringify({
		uid,
		date,
		reward_type: rewardType,
		difficulty,
		nonce: crypto.randomUUID(),
		issued_at: Math.floor(Date.now() / 1000),
	});
	const payloadBytes = encoder.encode(payload);
	const key = await importHmacKey(env);
	const signature = await crypto.subtle.sign("HMAC", key, payloadBytes);
	return `${base64UrlEncode(payloadBytes)}.${base64UrlEncode(signature)}`;
}

// 서명·유효기간·바인딩된 값이 전부 맞으면 payload를, 아니면 null을 돌려준다
// (nonce를 호출부에서 소비해야 해서 bool이 아니라 payload를 반환한다).
async function verifyRewardToken(env, token, uid, date, rewardType, difficulty) {
	if (typeof token !== "string" || !token.includes(".")) return null;
	const [payloadB64, sigB64] = token.split(".");
	let payloadBytes, payload, sigBytes;
	try {
		payloadBytes = base64UrlDecode(payloadB64);
		payload = JSON.parse(new TextDecoder().decode(payloadBytes));
		sigBytes = base64UrlDecode(sigB64);
	} catch (_e) {
		return null;
	}
	if (payload.uid !== uid || payload.date !== date || payload.reward_type !== rewardType || payload.difficulty !== difficulty) {
		return null;
	}
	if (typeof payload.nonce !== "string" || payload.nonce === "") return null;
	if (typeof payload.issued_at !== "number") return null;
	const now = Math.floor(Date.now() / 1000);
	if (now - payload.issued_at > REWARD_TOKEN_VALID_SECONDS || payload.issued_at > now + 60) {
		return null;
	}
	const key = await importHmacKey(env);
	const valid = await crypto.subtle.verify("HMAC", key, sigBytes, payloadBytes);
	return valid ? payload : null;
}

async function handleRewardToken(request, env) {
	const url = new URL(request.url);
	const uid = String(url.searchParams.get("uid") || "").trim();
	const date = String(url.searchParams.get("date") || todayUtc()).trim();
	const rewardType = String(url.searchParams.get("reward_type") || "").trim();
	const difficulty = Number(url.searchParams.get("difficulty"));

	if (uid === "" || uid.length > MAX_UID_LEN) return json({ error: "invalid_uid" }, 400);
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	if (!withinDateSlop(date)) return json({ error: "invalid_date" }, 400);
	if (rewardType !== "daily_challenge" && rewardType !== "normal_mode") {
		return json({ error: "invalid_reward_type" }, 400);
	}
	if (!Number.isInteger(difficulty) || difficulty < 0 || difficulty > (rewardType === "normal_mode" ? 3 : 2)) {
		return json({ error: "invalid_difficulty" }, 400);
	}

	const token = await mintRewardToken(env, uid, date, rewardType, difficulty);
	return json({ token });
}

async function handleClaimReward(request, env) {
	let body;
	try {
		body = await request.json();
	} catch (_e) {
		return json({ error: "invalid_json" }, 400);
	}

	const uid = String(body.uid ?? "").trim();
	const date = String(body.date ?? "").trim();
	const rewardType = String(body.reward_type ?? "").trim();
	const difficulty = Number(body.difficulty);

	if (uid === "" || uid.length > MAX_UID_LEN) return json({ error: "invalid_uid" }, 400);
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	// 날짜를 오늘 ±1일로 제한하는 이 한 줄이 "임의 날짜로 픽 무한 발급" 구멍을 막는다.
	if (!withinDateSlop(date)) return json({ error: "invalid_date" }, 400);
	if (rewardType !== "daily_challenge" && rewardType !== "normal_mode") {
		return json({ error: "invalid_reward_type" }, 400);
	}
	if (!Number.isInteger(difficulty) || difficulty < 0 || difficulty > (rewardType === "normal_mode" ? 3 : 2)) {
		return json({ error: "invalid_difficulty" }, 400);
	}

	const payload = await verifyRewardToken(env, body.token, uid, date, rewardType, difficulty);
	if (payload === null) {
		return json({ error: "invalid_or_missing_token" }, 401);
	}

	const now = Math.floor(Date.now() / 1000);
	const db = env.mosaic_shop;

	// nonce 소비를 항상 지급 쓰기와 같은 batch(암묵적 트랜잭션)에 넣는다. 이미 쓴
	// 토큰이면 PRIMARY KEY 충돌로 batch 전체가 롤백되므로 "토큰만 소비되고 지급은
	// 안 됨"이나 그 반대가 생기지 않는다. 지급할 게 없는 경로(이미 청구함)에서는
	// 토큰을 소비하지 않고 그대로 둔다 — 재시도해도 같은 응답이 나오면 그만이다.
	const consumeNonce = db
		.prepare("INSERT INTO used_reward_tokens (nonce, uid, reward_date, reward_type, used_at) VALUES (?1, ?2, ?3, ?4, ?5)")
		.bind(payload.nonce, uid, date, rewardType, now);

	const creditStatement = (amount) =>
		db
			.prepare(
				`INSERT INTO pix_balances (uid, balance) VALUES (?1, ?2)
				 ON CONFLICT(uid) DO UPDATE SET balance = balance + excluded.balance`
			)
			.bind(uid, amount);

	if (rewardType === "daily_challenge") {
		const existing = await db
			.prepare("SELECT pix_granted FROM daily_rewards WHERE uid = ?1 AND reward_date = ?2 AND reward_type = 'daily_challenge'")
			.bind(uid, date)
			.first();
		if (existing) {
			return json({ ok: true, already_claimed: true, pix_granted: 0, balance: await getBalance(env, uid) });
		}
		try {
			await db.batch([
				consumeNonce,
				db
					.prepare(
						`INSERT INTO daily_rewards (uid, reward_date, reward_type, tier, pix_granted, claimed_at)
						 VALUES (?1, ?2, 'daily_challenge', 0, ?3, ?4)`
					)
					.bind(uid, date, DAILY_CHALLENGE_PIX, now),
				creditStatement(DAILY_CHALLENGE_PIX),
			]);
		} catch (_e) {
			// 이미 쓴 토큰이거나 그 사이에 다른 요청이 먼저 청구했다.
			return json({ ok: true, already_claimed: true, pix_granted: 0, balance: await getBalance(env, uid) });
		}
		await updateDailyStreak(db, uid, date);
		const milestone = await grantMonthlyMilestones(env, uid, date);
		return json({
			ok: true,
			pix_granted: DAILY_CHALLENGE_PIX,
			milestone_bonus: milestone.bonus,
			month_count: milestone.count,
			balance: await getBalance(env, uid),
		});
	}

	// normal_mode: 난이도 무관 하루 한 번. tier에는 기록용으로 깬 난이도만 남긴다.
	const existing = await db
		.prepare("SELECT 1 FROM daily_rewards WHERE uid = ?1 AND reward_date = ?2 AND reward_type = 'normal_mode'")
		.bind(uid, date)
		.first();
	if (existing) {
		return json({ ok: true, already_claimed: true, pix_granted: 0, balance: await getBalance(env, uid) });
	}
	try {
		await db.batch([
			consumeNonce,
			db
				.prepare(
					`INSERT INTO daily_rewards (uid, reward_date, reward_type, tier, pix_granted, claimed_at)
					 VALUES (?1, ?2, 'normal_mode', ?3, ?4, ?5)`
				)
				.bind(uid, date, difficulty, NORMAL_MODE_PIX, now),
			creditStatement(NORMAL_MODE_PIX),
		]);
	} catch (_e) {
		return json({ ok: true, already_claimed: true, pix_granted: 0, balance: await getBalance(env, uid) });
	}
	return json({ ok: true, pix_granted: NORMAL_MODE_PIX, balance: await getBalance(env, uid) });
}

// ---------- 월간 데일리 출석 보너스 ----------
//
// daily_rewards의 'daily_challenge' 행이 곧 "그날 데일리를 깼다"는 기록이다(그래서 이 행은
// **지난달 1일까지** 남긴다 — runRetentionCleanup 참고. 지난달 말일 판을 다음 달 1일에 청구해도
// 지난달 횟수로 세야 하므로 이번 달만 남기면 안 된다). 그 달 행 수가 기준을 넘었는데
// 아직 안 준 보너스를 전부 준다. "딱 7번째일 때만"이 아니라 "7 이상인데 안 받았으면"인 이유:
// 두 날짜를 거의 동시에 청구하면 둘 다 8을 세서 7이 영영 빠질 수 있다.
// 기준마다 기록 insert + 지급을 한 batch로 묶어, PK 충돌(이미 받음)이면 둘 다 롤백된다.
function monthCountStatement(db, uid, month) {
	return db
		.prepare("SELECT COUNT(*) AS cnt FROM daily_rewards WHERE uid = ?1 AND reward_type = 'daily_challenge' AND reward_date LIKE ?2")
		.bind(uid, `${month}%`);
}

async function grantMonthlyMilestones(env, uid, date) {
	const db = env.mosaic_shop;
	const month = date.slice(0, 6);
	const row = await monthCountStatement(db, uid, month).first();
	const count = row ? row.cnt : 0;
	let bonus = 0;
	for (const [threshold, pix] of Object.entries(MONTHLY_MILESTONE_PIX)) {
		if (count < Number(threshold)) continue;
		try {
			await db.batch([
				db
					.prepare("INSERT INTO monthly_milestones (uid, month, milestone, pix_granted, claimed_at) VALUES (?1, ?2, ?3, ?4, ?5)")
					.bind(uid, month, Number(threshold), pix, Math.floor(Date.now() / 1000)),
				db
					.prepare(
						`INSERT INTO pix_balances (uid, balance) VALUES (?1, ?2)
						 ON CONFLICT(uid) DO UPDATE SET balance = balance + excluded.balance`
					)
					.bind(uid, pix),
			]);
			bonus += pix;
		} catch (_e) {
			// 이미 받은 기준.
		}
	}
	return { count, bonus };
}

// 연속 데일리 일수. daily_rewards 행은 지난달까지만 남기므로(보관 기간 정리) 행을 세어서는
// 두 달 넘는 연속 기록을 알 수 없다 — 그래서 따로 저장한다(daily_streaks).
//
// nextStreak: 새로 청구한 날짜 date로 갱신한 값. 순서가 뒤바뀐 청구(재시도로 어제 것이 오늘 것
// 뒤에 도착)면 null — 호출부가 남은 행으로 다시 센다.
function nextStreak(prev, date) {
	if (!prev) return { last_date: date, streak: 1 };
	if (date === prev.last_date) return prev;
	if (date < prev.last_date) return null;
	const dayBefore = utcDateString(dateToUtcMs(date) - 86400000);
	return { last_date: date, streak: dayBefore === prev.last_date ? prev.streak + 1 : 1 };
}

function utcDateString(ms) {
	const d = new Date(ms);
	return `${d.getUTCFullYear()}${String(d.getUTCMonth() + 1).padStart(2, "0")}${String(d.getUTCDate()).padStart(2, "0")}`;
}

// lastDate부터 하루씩 거슬러 dates에 연달아 있는 날 수.
function countBack(dates, lastDate) {
	let ms = dateToUtcMs(lastDate);
	let n = 0;
	while (ms !== null && dates.has(utcDateString(ms))) {
		n++;
		ms -= 86400000;
	}
	return n;
}

async function updateDailyStreak(db, uid, date) {
	const prev = await db.prepare("SELECT last_date, streak FROM daily_streaks WHERE uid = ?1").bind(uid).first();
	let next = nextStreak(prev, date);
	if (next === null) {
		// 빠져 있던 날이 메워졌을 수 있다. 남은 행(지난달부터)으로 다시 세고, 원래 값보다 작으면
		// (기록이 보관 기간 밖에서 시작됐으면) 원래 값을 지킨다.
		const rows = await db
			.prepare("SELECT reward_date FROM daily_rewards WHERE uid = ?1 AND reward_type = 'daily_challenge'")
			.bind(uid)
			.all();
		const n = countBack(new Set(rows.results.map((r) => r.reward_date)), prev.last_date);
		next = { last_date: prev.last_date, streak: Math.max(prev.streak, n) };
	}
	await db
		.prepare(
			`INSERT INTO daily_streaks (uid, last_date, streak) VALUES (?1, ?2, ?3)
			 ON CONFLICT(uid) DO UPDATE SET last_date = excluded.last_date, streak = excluded.streak`
		)
		.bind(uid, next.last_date, next.streak)
		.run();
}

// 데일리 화면의 달력·연속 기록·보너스 진행. 날짜는 전부 데일리 퍼즐 날짜(UTC)다.
//   GET /daily-progress?uid=&month=YYYYMM
//   → { month, days: ["YYYYMMDD", ...], count, claimed: [7, ...], milestones: {7: 50, ...}, streak }
// days는 지난달·이번 달만 있다(보관 기간). streak: 마지막으로 깬 날이 오늘이나 어제면 그 값, 아니면 0.
async function handleDailyProgress(request, env) {
	const url = new URL(request.url);
	const uid = String(url.searchParams.get("uid") || "").trim();
	const month = String(url.searchParams.get("month") || todayUtc().slice(0, 6)).trim();
	if (uid === "" || uid.length > MAX_UID_LEN) return json({ error: "invalid_uid" }, 400);
	if (!/^\d{6}$/.test(month)) return json({ error: "invalid_month" }, 400);
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);

	const db = env.mosaic_shop;
	const [monthRows, claimedRows, streakRows] = await db.batch([
		db
			.prepare("SELECT reward_date FROM daily_rewards WHERE uid = ?1 AND reward_type = 'daily_challenge' AND reward_date LIKE ?2 ORDER BY reward_date")
			.bind(uid, `${month}%`),
		db.prepare("SELECT milestone FROM monthly_milestones WHERE uid = ?1 AND month = ?2").bind(uid, month),
		db.prepare("SELECT last_date, streak FROM daily_streaks WHERE uid = ?1").bind(uid),
	]);
	const days = monthRows.results.map((r) => r.reward_date);
	const s = streakRows.results[0];
	return json({
		month,
		days,
		count: days.length,
		claimed: claimedRows.results.map((r) => r.milestone),
		milestones: MONTHLY_MILESTONE_PIX,
		streak: s && s.last_date >= utcDateString(Date.now() - 86400000) ? s.streak : 0,
	});
}

// ---------- 광고 시청 보상 (AdMob SSV) ----------
//
// AdMob 콘솔에서 리워드 광고 단위에 SSV 콜백 URL로 이 Worker의 /admob-ssv를
// 등록하면 Google이 광고 시청 완료 시 직접 이 엔드포인트를 호출한다.
// 참고: https://developers.google.com/admob/android/ssv
//
// 검증 키(https://www.gstatic.com/admob/reward/verifier-keys.json)는
// { keyId, pem, base64 } 형태로 온다 — pem/base64는 SPKI(X.509 SubjectPublicKeyInfo)
// 인코딩된 EC(P-256) 공개키다. JWK(x/y 좌표)가 아니라 "spki" 포맷으로 바로
// import해야 한다.

// 표준 base64(패딩 '=' 포함, +/- 사용)를 디코드한다 — base64UrlDecode()는
// base64url(패딩 없는, -/_ 사용)용이라 이 응답엔 안 맞는다.
function base64Decode(str) {
	const binary = atob(str);
	const bytes = new Uint8Array(binary.length);
	for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
	return bytes;
}

async function fetchAdmobVerifierKeys() {
	const resp = await fetch("https://www.gstatic.com/admob/reward/verifier-keys.json");
	if (!resp.ok) throw new Error(`verifier_keys_fetch_failed:${resp.status}`);
	const data = await resp.json();
	return data.keys || [];
}

async function verifyAdmobSignature(url) {
	const params = url.searchParams;
	const signature = params.get("signature");
	const keyId = params.get("key_id");
	if (!signature || !keyId) return { valid: false, reason: "missing_signature" };

	// 서명 대상 문자열: signature/key_id를 제외한 쿼리 파라미터를 원래 순서
	// 그대로 이어붙인 것(Google 문서 규격). signature/key_id는 항상 이 순서로
	// 마지막에 붙어서 오므로, "&signature="보다 앞부분만 잘라내면 된다.
	const rawQuery = url.search.slice(1); // 맨 앞 '?' 제거
	const sigIndex = rawQuery.indexOf("&signature=");
	if (sigIndex === -1) return { valid: false, reason: "malformed_query" };
	const contentToVerify = rawQuery.slice(0, sigIndex);

	let keys;
	try {
		keys = await fetchAdmobVerifierKeys();
	} catch (_e) {
		return { valid: false, reason: "verifier_keys_unavailable" };
	}
	const matchingKey = keys.find((k) => String(k.keyId) === String(keyId));
	if (!matchingKey) return { valid: false, reason: "unknown_key_id" };

	try {
		const publicKey = await crypto.subtle.importKey(
			"spki",
			base64Decode(matchingKey.base64).buffer,
			{ name: "ECDSA", namedCurve: "P-256" },
			false,
			["verify"]
		);
		// signature 쿼리 파라미터 자체는 base64url 인코딩(Google 문서 예시 기준).
		const sigBytes = normalizeEcdsaSignature(base64UrlDecode(signature));
		const encoder = new TextEncoder();
		const valid = await crypto.subtle.verify(
			{ name: "ECDSA", hash: "SHA-256" },
			publicKey,
			sigBytes,
			encoder.encode(contentToVerify)
		);
		return { valid, reason: valid ? "" : "signature_mismatch" };
	} catch (_e) {
		return { valid: false, reason: "verify_error" };
	}
}

async function handleAdmobSsv(request, env) {
	const url = new URL(request.url);
	const { valid, reason } = await verifyAdmobSignature(url);
	if (!valid) {
		return json({ error: "invalid_signature", reason }, 401);
	}

	// custom_data에 우리 쪽 uid를 실어보낸다(광고 요청 시 클라이언트가 설정) —
	// AdMob 자체 user_id는 우리 uid 체계와 무관해서 쓰지 않는다. 이건 검증
	// 실패가 아니라 "지급할 uid를 특정 못 함"이라 4xx로 에러 취급하지 않는다 —
	// AdMob 콘솔이 콜백 URL을 검증할 때 보내는 테스트 요청엔 custom_data가
	// 아예 없을 수 있어서(실제 앱이 광고를 요청할 때만 실림), 200으로 정상
	// 접수했지만 지급은 안 했다고만 알려준다.
	const uid = String(url.searchParams.get("custom_data") || "").trim();
	if (uid === "" || uid.length > MAX_UID_LEN) {
		return json({ ok: true, granted: false, reason: "missing_custom_data" });
	}

	const date = todayUtc();
	const row = await env.mosaic_shop.prepare("SELECT count FROM ad_rewards WHERE uid = ?1 AND reward_date = ?2").bind(uid, date).first();
	const currentCount = row ? row.count : 0;
	if (currentCount >= AD_REWARD_DAILY_CAP) {
		return json({ ok: true, granted: false, reason: "daily_cap_reached" });
	}

	await env.mosaic_shop
		.prepare(
			`INSERT INTO ad_rewards (uid, reward_date, count) VALUES (?1, ?2, 1)
			 ON CONFLICT(uid, reward_date) DO UPDATE SET count = count + 1`
		)
		.bind(uid, date)
		.run();
	await creditPix(env, uid, AD_REWARD_PIX);

	return json({ ok: true, granted: true, pix_granted: AD_REWARD_PIX, balance: await getBalance(env, uid) });
}

// ---------- 계정 연결 (Google Play Games Services) ----------
//
// docs/account-plan.md 4절. 이 구역에서 제일 중요한 건 4-1절이다:
// **클라이언트가 보낸 player ID를 그대로 믿으면 안 된다.** 믿으면 아무나 남의
// player ID를 적어 보내서 그 계정의 픽을 쓸 수 있다. 그래서 클라이언트는
// PGS의 server-side access로 받은 auth code만 보내고, 서버는 그걸 Google과
// 직접 교환해서 얻은 player ID만 신뢰한다.
//
// shop과 leaderboard는 별개 D1이라 교차 트랜잭션이 안 된다(설계 4-2절).
// 두 워커가 각자 자기 DB만 보고 독립적으로 판단하므로, 클라이언트는 양쪽
// 워커에 각각 /link-account를 부른다. auth code는 1회용이라 **워커마다 새
// auth code가 필요하다**(requestServerSideAccess를 두 번 부르면 된다).

// player ID(숫자 문자열) 앞에 붙이는 표식. uid 컬럼에는 기기 uid(32자리 hex)와
// 계정 id가 섞여 들어가므로 값만 보고 어느 쪽인지 구분되게 접두사를 둔다.
// 이 접두사는 저장되는 값의 일부다 — 바꾸면 기존 연결이 전부 깨진다.
const ACCOUNT_ID_PREFIX = "g:";
const MAX_AUTH_CODE_LEN = 1024;

// 입양 시 uid를 갈아끼워야 하는 shop 쪽 테이블 전부(설계 4-3절).
// 여기 이름은 코드 안 상수라 SQL에 그대로 끼워 넣어도 주입 위험이 없다.
const SHOP_UID_TABLES = [
	"pix_balances",
	"owned_items",
	"ad_removal",
	"daily_rewards",
	"monthly_milestones",
	"daily_streaks",
	"ad_rewards",
	"purchases",
	"pix_spends",
	"used_reward_tokens",
];

// "이 uid에 데이터가 있는가" 판정에 쓰는 표. used_reward_tokens는 리플레이 방지용
// 흔적일 뿐 사용자 데이터가 아니라서 뺐다(토큰을 썼다면 daily_rewards에 반드시
// 행이 남으므로 판정 결과도 달라지지 않는다). 입양 때는 그래도 같이 옮긴다.
const SHOP_DATA_TABLES = SHOP_UID_TABLES.filter((t) => t !== "used_reward_tokens");

// auth code를 Google과 교환해서 **검증된** player ID를 얻는다.
//   1) oauth2.googleapis.com/token          — auth code   -> access token
//   2) games.googleapis.com/games/v1/players/me — access token -> playerId
// 실패하면 { ok: false, status, reason }을 돌려준다.
async function verifiedAccountId(env, authCode) {
	// 아직 Play Console에 PGS를 구성하지 않았으면 시크릿이 비어 있다. 그 상태로
	// 성공한 척하면 안 되므로(CLAUDE.md: 안 되는 걸 되는 척하지 않는다) 준비가
	// 안 됐다고 정직하게 알린다.
	if (!env.PGS_OAUTH_CLIENT_ID || !env.PGS_OAUTH_CLIENT_SECRET) {
		return { ok: false, status: 503, reason: "account_linking_unconfigured" };
	}

	let tokenResp;
	try {
		tokenResp = await fetch("https://oauth2.googleapis.com/token", {
			method: "POST",
			headers: { "Content-Type": "application/x-www-form-urlencoded" },
			body: new URLSearchParams({
				grant_type: "authorization_code",
				code: authCode,
				client_id: env.PGS_OAUTH_CLIENT_ID,
				client_secret: env.PGS_OAUTH_CLIENT_SECRET,
				// PGS의 server-side access에는 웹 리디렉션이 없어서 빈 문자열을
				// 보낸다(Google "Enabling Server-Side Access" 문서가 지정한 값).
				redirect_uri: "",
			}).toString(),
		});
	} catch (_e) {
		return { ok: false, status: 502, reason: "token_exchange_failed" };
	}
	if (!tokenResp.ok) {
		// 400이면 코드가 이미 쓰였거나 만료된 것 — auth code는 1회용이다.
		// 클라이언트가 새 코드를 받아 다시 부르면 되므로 4xx로 돌려준다.
		return {
			ok: false,
			status: tokenResp.status === 400 ? 401 : 502,
			reason: tokenResp.status === 400 ? "invalid_auth_code" : "token_exchange_failed",
		};
	}

	let accessToken = "";
	try {
		accessToken = String((await tokenResp.json()).access_token ?? "");
	} catch (_e) {
		return { ok: false, status: 502, reason: "token_exchange_failed" };
	}
	if (accessToken === "") return { ok: false, status: 502, reason: "token_exchange_failed" };

	let playerResp;
	try {
		playerResp = await fetch("https://games.googleapis.com/games/v1/players/me", {
			headers: { Authorization: `Bearer ${accessToken}` },
		});
	} catch (_e) {
		return { ok: false, status: 502, reason: "player_lookup_failed" };
	}
	if (!playerResp.ok) return { ok: false, status: 502, reason: "player_lookup_failed" };

	let playerId = "";
	try {
		playerId = String((await playerResp.json()).playerId ?? "").trim();
	} catch (_e) {
		return { ok: false, status: 502, reason: "player_lookup_failed" };
	}
	// 길이 검사는 위생 목적 — 이 값이 그대로 uid 컬럼에 들어가므로 다른 경로의
	// MAX_UID_LEN 검사를 통과할 수 있어야 한다.
	if (playerId === "" || ACCOUNT_ID_PREFIX.length + playerId.length > MAX_UID_LEN) {
		return { ok: false, status: 502, reason: "player_lookup_failed" };
	}
	return { ok: true, account_id: ACCOUNT_ID_PREFIX + playerId };
}

// 충돌 화면에 보여줄 shop 쪽 요약(설계 4-3절). leaderboard 워커가 clears /
// best_seconds를 따로 돌려주므로 클라이언트가 두 응답을 합쳐서 보여준다.
async function shopSummary(env, uid) {
	const row = await env.mosaic_shop
		.prepare(
			`SELECT COALESCE((SELECT balance FROM pix_balances WHERE uid = ?1), 0) AS pix,
			        (SELECT COUNT(*) FROM owned_items WHERE uid = ?1) AS owned_items`
		)
		.bind(uid)
		.first();
	return {
		pix: row && row.pix !== null ? row.pix : 0,
		owned_items: row ? row.owned_items : 0,
	};
}

// 이 uid로 남아 있는 행이 몇 개인가. 0이면 "데이터 없음"이라 입양해도 아무것도
// 덮어쓰지 않는다.
async function shopRowCount(env, uid) {
	const sums = SHOP_DATA_TABLES.map((t) => `(SELECT COUNT(*) FROM ${t} WHERE uid = ?1)`).join(" + ");
	const row = await env.mosaic_shop.prepare(`SELECT ${sums} AS cnt`).bind(uid).first();
	return row ? row.cnt : 0;
}

async function handleLinkAccount(request, env) {
	let body;
	try {
		body = await request.json();
	} catch (_e) {
		return json({ error: "invalid_json" }, 400);
	}

	const deviceUid = String(body.device_uid ?? "").trim();
	const authCode = String(body.auth_code ?? "").trim();
	const choice = String(body.choice ?? "").trim();

	if (deviceUid === "" || deviceUid.length > MAX_UID_LEN) return json({ error: "invalid_device_uid" }, 400);
	if (deviceUid.startsWith(ACCOUNT_ID_PREFIX)) return json({ error: "invalid_device_uid" }, 400);
	if (authCode === "" || authCode.length > MAX_AUTH_CODE_LEN) return json({ error: "invalid_auth_code" }, 400);
	// ⚠️ 기기 uid의 인증 키도 요구한다. 없으면 남의 기기 uid를 자기 구글 계정에 연결해
	// (계정이 비어 있으면 입양으로) 그 기기의 픽·기록을 통째로 가져갈 수 있다.
	if (!(await isAuthorized(env, request, deviceUid))) return unauthorized(env);
	// "기기 데이터로 계정을 덮어쓰기"는 **일부러 만들지 않았다**(설계 4-3절).
	// 계정 쪽에 실제 결제로 산 것이 있으면 그건 돈을 지우는 조작이고, 되돌릴 수
	// 없는 파괴적 선택은 사용자에게 물어서도 안 된다. 되살리지 말 것.
	if (choice !== "" && choice !== "account") return json({ error: "unsupported_choice" }, 400);

	const verified = await verifiedAccountId(env, authCode);
	if (!verified.ok) return json({ error: verified.reason }, verified.status);
	const accountId = verified.account_id;

	// 이미 연결된 기기면 아무것도 쓰지 않고 기록된 값만 돌려준다(멱등).
	// 검증을 먼저 하고 여기 오는 이유: 남의 폰에 자기 구글 계정으로 로그인해서
	// 그 폰에 기록된 account_id를 받아가는 걸 막으려면, 기록된 계정과 방금
	// 검증된 계정이 같은지 확인해야 한다.
	const linked = await env.mosaic_shop
		.prepare("SELECT account_id, outcome FROM linked_devices WHERE device_uid = ?1")
		.bind(deviceUid)
		.first();
	if (linked) {
		if (linked.account_id !== accountId) {
			// 이 기기는 이미 다른 계정에 연결돼 있다. 연결을 옮기는 건 재화가
			// 걸린 조작이라 자동으로 처리하지 않는다(해제 경로는 아직 없다 —
			// docs/account-plan.md 9절 미결정).
			return json({ error: "device_linked_to_other_account" }, 409);
		}
		return json({
			status: "linked",
			already_linked: true,
			account_id: accountId,
			auth_token: await mintAuthToken(env, accountId),
			outcome: linked.outcome,
			summary: await shopSummary(env, accountId),
		});
	}

	const accountRows = await shopRowCount(env, accountId);

	if (accountRows > 0) {
		if (choice !== "account") {
			// 설계 4-3절: 사용자가 고르기 전에는 **아무것도 쓰지 않는다.**
			// 숫자를 보여주지 않고 묻는 건 눈 감고 고르게 하는 것과 같다.
			return json({
				status: "conflict",
				account_id: accountId,
				device: await shopSummary(env, deviceUid),
				account: await shopSummary(env, accountId),
			});
		}
		// "계정 데이터로 계속" — 연결만 기록하고 기기 행은 **건드리지 않는다.**
		// 진 쪽이 원래 uid 아래 그대로 남아 있어야 로그아웃으로 되돌릴 수 있다.
		await env.mosaic_shop
			.prepare(
				`INSERT INTO linked_devices (device_uid, account_id, linked_at, outcome)
				 VALUES (?1, ?2, ?3, 'discarded')
				 ON CONFLICT(device_uid) DO NOTHING`
			)
			.bind(deviceUid, accountId, Math.floor(Date.now() / 1000))
			.run();
		return json({
			status: "linked",
			account_id: accountId,
			auth_token: await mintAuthToken(env, accountId),
			outcome: "discarded",
			summary: await shopSummary(env, accountId),
		});
	}

	// 계정이 비었다 → 입양. 기기 uid의 행을 전부 account_id로 옮긴다.
	// (choice가 "account"로 와도 마찬가지다 — 계정 쪽에 지켜줄 게 없으므로
	//  옮기는 쪽이 아무것도 잃지 않는다.)
	//
	// UPDATE OR IGNORE인 이유: uid에 PK/UNIQUE가 걸린 표(pix_balances, ad_removal,
	// owned_items, daily_rewards, ad_rewards)는 계정 쪽에 같은 키가 있으면 갱신이
	// 실패한다. 입양은 계정이 비었을 때만 하므로 실제로는 일어날 수 없지만, 만에
	// 하나 그렇게 되더라도 batch 전체가 터지는 대신 못 옮긴 행이 기기 uid 아래
	// **그대로 남게** 한다. 설계 문서는 "남은 행 삭제"를 적어뒀지만 그건 같은
	// 문서 4-3절의 "아무것도 지우지 않는다" 원칙과 어긋나서 지우지 않는다 —
	// 대신 남은 행 수를 응답에 실어 조용히 묻히지 않게 한다.
	const stmts = SHOP_UID_TABLES.map((t) =>
		env.mosaic_shop.prepare(`UPDATE OR IGNORE ${t} SET uid = ?1 WHERE uid = ?2`).bind(accountId, deviceUid)
	);
	stmts.push(
		env.mosaic_shop
			.prepare(
				`INSERT INTO linked_devices (device_uid, account_id, linked_at, outcome)
				 VALUES (?1, ?2, ?3, 'adopted')
				 ON CONFLICT(device_uid) DO NOTHING`
			)
			.bind(deviceUid, accountId, Math.floor(Date.now() / 1000))
	);
	// batch는 하나의 트랜잭션이라 중간에 실패하면 전부 롤백된다 — "행은 옮겼는데
	// 연결 기록이 없다"(또는 그 반대) 상태가 생기지 않는다.
	await env.mosaic_shop.batch(stmts);

	const leftover = await shopRowCount(env, deviceUid);
	const resp = {
		status: "linked",
		account_id: accountId,
		auth_token: await mintAuthToken(env, accountId),
		outcome: "adopted",
		summary: await shopSummary(env, accountId),
	};
	if (leftover > 0) resp.leftover_device_rows = leftover;
	return json(resp);
}

// ---------- 보관 기간 정리 (cron — wrangler.toml [triggers]) ----------
//
// 중복 지급을 막으려고 남기는 "흔적" 표만 지운다. 하루 한 번.
//   - used_reward_tokens: 보상 토큰 유효기간(24시간)이 지나면 nonce가 다시 쓰일 수 없다.
//   - daily_rewards 'normal_mode' 행 / ad_rewards: 보상 날짜는 오늘 ±1일만 받는다
//     (withinDateSlop / todayUtc). 그보다 오래된 날짜의 행은 다시 조회될 일이 없다. 여유를 둬 3일.
//   - daily_rewards 'daily_challenge' 행: 데일리 달력 기록이라 **지난달 1일부터** 남긴다(소유자 결정
//     2026-10-05 — 앱 달력도 이번 달·지난달만 보여준다). 연속 일수는 daily_streaks에 따로 있어
//     행을 지워도 끊기지 않는다.
//
// ⚠️ **돈이 걸린 기록은 지우지 않는다**: purchases(같은 purchase_token 재지급 방지 —
// 지우면 옛 영수증으로 픽을 다시 받을 수 있다), pix_spends(차감 원장 — 환불 분쟁 근거),
// pix_balances / owned_items / ad_removal(현재 상태), linked_devices, monthly_milestones,
// daily_streaks. daily_challenge 행을 이번 달만 남기도록 좁히지 말 것 — 월초에 지난달 말일
// 판이 청구되면 지난달 횟수가 줄어 월간 보너스 판정이 틀어진다. 여기 추가하지 말 것.
const USED_REWARD_TOKEN_RETENTION_SECONDS = 2 * 24 * 3600;
const REWARD_DEDUP_RETENTION_DAYS = 3;

function utcDateStringDaysAgo(days) {
	const d = new Date(Date.now() - days * 86400000);
	return `${d.getUTCFullYear()}${String(d.getUTCMonth() + 1).padStart(2, "0")}${String(d.getUTCDate()).padStart(2, "0")}`;
}

// 지난달 1일(UTC) "YYYYMM01".
function previousMonthStartUtc(nowMs = Date.now()) {
	const d = new Date(nowMs);
	return utcDateString(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() - 1, 1));
}

async function runRetentionCleanup(env) {
	const now = Math.floor(Date.now() / 1000);
	const cutoffDate = utcDateStringDaysAgo(REWARD_DEDUP_RETENTION_DAYS);
	// reward_date는 "YYYYMMDD" 문자열이라 사전순 비교가 곧 날짜 비교다.
	const results = await env.mosaic_shop.batch([
		env.mosaic_shop
			.prepare("DELETE FROM used_reward_tokens WHERE used_at < ?1")
			.bind(now - USED_REWARD_TOKEN_RETENTION_SECONDS),
		env.mosaic_shop.prepare("DELETE FROM daily_rewards WHERE reward_type = 'normal_mode' AND reward_date < ?1").bind(cutoffDate),
		// 'daily_challenge' 행은 데일리 달력·월간 보너스가 센다 — 지난달 1일부터는 남긴다.
		env.mosaic_shop
			.prepare("DELETE FROM daily_rewards WHERE reward_type = 'daily_challenge' AND reward_date < ?1")
			.bind(previousMonthStartUtc()),
		env.mosaic_shop.prepare("DELETE FROM ad_rewards WHERE reward_date < ?1").bind(cutoffDate),
	]);
	const [tokens, daily, dailyChallenge, ads] = results.map((r) => r?.meta?.changes ?? 0);
	console.log(`retention cleanup: used_reward_tokens=${tokens} daily_rewards=${daily} daily_challenge=${dailyChallenge} ad_rewards=${ads}`);
}

export { importPrivateKey, nextStreak, countBack, previousMonthStartUtc, grantMonthlyMilestones };

export default {
	async scheduled(_event, env, ctx) {
		ctx.waitUntil(runRetentionCleanup(env));
	},

	async fetch(request, env) {
		const url = new URL(request.url);

		if (request.method === "OPTIONS") {
			return new Response(null, { headers: CORS_HEADERS });
		}
		if (url.pathname === "/health") {
			return json({ ok: true });
		}
		if (url.pathname === "/register" && request.method === "POST") {
			// 새 기기가 한 번 부르는 경로지만 uid를 바꿔가며 두드릴 수 있어 STRICT.
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handleRegister(request, env);
		}
		if (url.pathname === "/verify-purchase" && request.method === "POST") {
			// 캐시 미스면 Google OAuth 토큰 교환 + Developer API 호출까지 나가는
			// 경로라(외부 API 비용) 가장 낮은 한도를 건다.
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handleVerifyPurchase(request, env);
		}
		if (url.pathname === "/balance" && request.method === "GET") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_LENIENT", request))) return tooManyRequests();
			return handleBalance(request, env);
		}
		if (url.pathname === "/entitlements" && request.method === "GET") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_LENIENT", request))) return tooManyRequests();
			return handleEntitlements(request, env);
		}
		if (url.pathname === "/reward-token" && request.method === "GET") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_LENIENT", request))) return tooManyRequests();
			return handleRewardToken(request, env);
		}
		if (url.pathname === "/daily-progress" && request.method === "GET") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_LENIENT", request))) return tooManyRequests();
			return handleDailyProgress(request, env);
		}
		if (url.pathname === "/claim-reward" && request.method === "POST") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handleClaimReward(request, env);
		}
		if (url.pathname === "/purchase-item" && request.method === "POST") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handlePurchaseItem(request, env);
		}
		if (url.pathname === "/owned-items" && request.method === "GET") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_LENIENT", request))) return tooManyRequests();
			return handleOwnedItems(request, env);
		}
		if (url.pathname === "/spend-pix" && request.method === "POST") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handleSpendPix(request, env);
		}
		if (url.pathname === "/link-account" && request.method === "POST") {
			// 재화가 걸린 쓰기 + Google 토큰 교환까지 나가는 경로라 STRICT(설계 4-4절).
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handleLinkAccount(request, env);
		}
		if (url.pathname === "/admob-ssv" && request.method === "GET") {
			// Google의 SSV 콜백이라 우리 쪽 IP 기준 한도를 걸지 않는다 — 서명
			// 검증(verifyAdmobSignature)이 이미 "Google만 호출 가능"을 보장한다.
			return handleAdmobSsv(request, env);
		}
		return json({ error: "not_found" }, 404);
	},
};
