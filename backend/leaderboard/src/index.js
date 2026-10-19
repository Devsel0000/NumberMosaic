// 데일리모자이크 데일리 퍼즐 리더보드 + 데일리 시드 발급 API (Cloudflare Workers + D1).
//
// 계정 시스템이 없으므로(SettingsManager.uid는 기기에서 랜덤 생성된 값) 완전한
// 부정 제출 방지는 불가능하다. 여기서는 "상식적인 범위" 검증 + 1회용 서명 토큰까지만
// 한다 — 이 프로젝트 전반의 기조(안 되는 걸 되는 척하지 않기)를 그대로 따름.
//
// 라우트:
//   (★ = Authorization: Bearer <그 uid의 인증 키> 필요. 아래 "요청 인증" 절 참고)
//   GET  /daily?uid=...&date=YYYYMMDD ★
//        → 그날의 시드/난이도/격자크기 + 제출용 1회용 토큰
//   POST /scores  { uid, nickname, puzzle_date, elapsed_seconds, mistake_count, token } ★
//   GET  /scores?date=YYYYMMDD&uid=...&limit=50   (키가 있으면 me/is_me, 응답에 uid 없음)
//   POST /report  { reporter_uid, entry_id, puzzle_date, reason } ★(reporter_uid)
//   GET  /stats?uid=... ★ / POST /stats { uid, stats } ★  — 개인 기록
//   POST /link-account  { device_uid, auth_code, choice? } ★(device_uid) — 기기 uid를 구글 계정에 연결

const MAX_ELAPSED_SECONDS = 7200; // 2시간 — 이보다 오래 걸렸다는 제출은 비정상으로 간주
const MIN_ELAPSED_SECONDS = 1;
// 제출되는 mistake_count는 "남은 목숨"이 아니라 그 판에서 실제로 저지른 실수의
// 총합(GameManager.total_mistakes)이다. 광고로 "이어하기"를 할 때마다 목숨은
// 5회 제한으로 되돌아가지만 누적 실수는 계속 쌓이므로, 5로 막으면 이어하기를 한
// 사람의 정직한 제출이 거부된다. 상한은 "이 이상은 비정상"이라는 위생 검사용.
const MAX_MISTAKES = 99;
// 클라이언트(main.gd의 max_length / substr)와 같은 값. API를 직접 치면 20자가 들어가
// 리더보드 한 줄 레이아웃이 밀렸다 — 클라이언트 쪽을 늘리지 않는 한 올리지 말 것.
const MAX_NICKNAME_LEN = 12;
const MAX_UID_LEN = 64;
const MAX_REASON_LEN = 200;
// 검수 후 닉네임을 잠근 사람의 제출에 대신 들어가는 이름. README의 수동 조치 쿼리가
// 기존 행을 바꿀 때 쓰는 문자열과 같아야 한다.
const LOCKED_NICKNAME = "(닉네임 변경됨)";
const DATE_SLOP_DAYS = 1; // 기기와 서버(UTC)의 날짜 경계 오차 허용 범위
const DEFAULT_LIMIT = 50;
const MAX_LIMIT = 100;
const TOKEN_VALID_SECONDS = 24 * 3600;

// 데일리 퍼즐의 난이도/격자는 이제 서버가 유일한 출처(single source of truth)다.
// 클라이언트(SettingsManager.PRESETS / GameManager.daily_difficulty_for_weekday)에도
// 같은 값이 있지만 그건 화면에 미리 보여주기 위한 사본일 뿐이고, 실제로 어떤 판을
// 푸는지는 항상 GET /daily 응답이 결정한다.
const DIFFICULTY_NORMAL = 1;
const DIFFICULTY_HARD = 2;
const DAILY_PRESETS = {
	[DIFFICULTY_NORMAL]: { grid_size: 12, clue_reveal_ratio: 0.55 },
	[DIFFICULTY_HARD]: { grid_size: 16, clue_reveal_ratio: 0.25 },
};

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
// 이전까지 막았던 건 "조작"(무한 재화, 순위 위조)이고, 이건 "물량"(D1 쓰기
// 한도·Workers 요청 한도 소진)이다. 계정이 없어서 uid는 클라이언트가 마음대로
// 새로 만들 수 있어 신뢰할 수 있는 식별자가 아니므로, cf-connecting-ip(요청을
// 실제로 보낸 IP — Cloudflare가 검증해서 넣어주는 헤더라 스푸핑 불가)를 키로
// 쓴다. 바인딩이 없으면(로컬 개발 중 이 기능을 지원하지 않는 wrangler 버전 등)
// 조용히 통과시킨다 — 한도 체크는 가용성을 지키기 위한 부가 방어이지, 없다고
// 요청 자체를 막을 이유는 아니다.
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

// ---------- 날짜 ----------

function todayUtc() {
	const d = new Date();
	return `${d.getUTCFullYear()}${String(d.getUTCMonth() + 1).padStart(2, "0")}${String(d.getUTCDate()).padStart(2, "0")}`;
}

// "YYYYMMDD" → 그 날 00:00 UTC의 밀리초. 형식이 틀렸거나 실제로 존재하지 않는
// 날짜(예: 20259999, 20260231)면 null. 예전엔 정규식만 보고 Date.UTC의 자동
// 롤오버(2026-02-31 → 2026-03-03)를 그대로 통과시켰다.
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

// "지금으로부터 며칠짜리 날짜인가"를 날짜 단위로 비교한다. 예전 구현은 그 날
// 00:00과 현재 시각을 밀리초로 빼서 비교해서, 같은 날인데도 시각에 따라 하루치가
// 더 붙는 비대칭 판정이었다.
function withinDateSlop(dateStr) {
	const ms = dateToUtcMs(dateStr);
	if (ms === null) return false;
	const day = Math.floor(ms / 86400000);
	const today = Math.floor(Date.now() / 86400000);
	return Math.abs(day - today) <= DATE_SLOP_DAYS;
}

// GameManager.daily_difficulty_for_weekday와 같은 규칙: 월~목=보통, 금~일=어려움.
// 전 세계가 같은 판을 풀어야 리더보드 비교가 의미 있으므로, 난이도는 사용자
// 설정이 아니라 날짜에서만 결정된다. 클라이언트가 보낸 difficulty를 믿지 않고
// 서버가 직접 계산해서 쓴다.
function dailyDifficultyForDate(dateStr) {
	const ms = dateToUtcMs(dateStr);
	if (ms === null) return null;
	const weekday = new Date(ms).getUTCDay(); // 0=일요일
	return weekday >= 1 && weekday <= 4 ? DIFFICULTY_NORMAL : DIFFICULTY_HARD;
}

// ---------- 서명 ----------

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

async function importHmacKey(env) {
	const encoder = new TextEncoder();
	return crypto.subtle.importKey(
		"raw",
		encoder.encode(env.LEADERBOARD_HMAC_SECRET),
		{ name: "HMAC", hash: "SHA-256" },
		false,
		["sign", "verify"]
	);
}

// ---------- 데일리 시드 ----------
//
// 시드는 D1에 저장하지 않고 HMAC(비밀키, 날짜)에서 결정론적으로 유도한다. 덕분에
//   - 서버는 상태를 하나도 안 들고도 항상 같은 답을 준다(재배포/장애와 무관).
//   - 비밀키를 모르면 내일 시드를 미리 계산할 수 없다(미리 풀어두고 0초 제출 방지).
// 클라이언트의 PuzzleGenerator는 이 시드를 RandomNumberGenerator.seed로 그대로
// 넣어 결정론적으로 같은 판을 만든다 — 보드 데이터를 네트워크로 보낼 필요가 없다.
//
// 주의: LEADERBOARD_HMAC_SECRET을 바꾸면 그 날부터 시드가 전부 바뀐다. 진행 중인
// 데일리 판이 무효가 되므로 로테이션은 UTC 자정 직후에만 한다.
async function dailySeedForDate(env, dateStr) {
	const key = await importHmacKey(env);
	const signature = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`daily-seed:v1:${dateStr}`));
	const bytes = new Uint8Array(signature);
	// 최상위 비트를 떨궈 항상 [0, 2^31) 범위의 양수로 만든다(Godot int 안전 범위).
	return ((bytes[0] & 0x7f) << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
}

// ---------- 제출 토큰 (1회용) ----------
//
// 퍼즐을 시작할 때(GET /daily) 서버가 (uid, 날짜, 난이도, 시드, nonce)를 서명한
// 토큰을 발급하고, 제출할 때 그 토큰을 요구한다. nonce는 used_daily_tokens에
// 한 번만 들어갈 수 있어서(PRIMARY KEY), 네트워크를 들여다보고 토큰을 캡처해도
// 같은 토큰으로 두 번 제출할 수 없다.
//
// 여전히 elapsed_seconds/mistake_count 자체는 클라이언트 자기 신고이고, /daily를
// 다시 호출하면 새 토큰을 받을 수 있으므로 "완전 차단"이 아니라 "장벽을 올리는"
// 용도다 — 진짜 방지는 계정 시스템 + 서버 측 풀이 검증이 있어야 가능하다.
async function mintSubmitToken(env, uid, puzzleDate, difficulty, seed) {
	const payload = JSON.stringify({
		uid,
		puzzle_date: puzzleDate,
		difficulty,
		seed,
		nonce: crypto.randomUUID(),
		issued_at: Math.floor(Date.now() / 1000),
	});
	const payloadBytes = new TextEncoder().encode(payload);
	const key = await importHmacKey(env);
	const signature = await crypto.subtle.sign("HMAC", key, payloadBytes);
	return `${base64UrlEncode(payloadBytes)}.${base64UrlEncode(signature)}`;
}

// 서명·유효기간·바인딩된 값이 전부 맞으면 payload를, 아니면 null을 돌려준다.
async function verifySubmitToken(env, token, uid, puzzleDate, difficulty) {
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
	if (payload.uid !== uid || payload.puzzle_date !== puzzleDate || payload.difficulty !== difficulty) {
		return null;
	}
	if (typeof payload.nonce !== "string" || payload.nonce === "") return null;
	if (typeof payload.issued_at !== "number") return null;
	const now = Math.floor(Date.now() / 1000);
	if (now - payload.issued_at > TOKEN_VALID_SECONDS || payload.issued_at > now + 60) {
		return null;
	}
	const key = await importHmacKey(env);
	const valid = await crypto.subtle.verify("HMAC", key, sigBytes, payloadBytes);
	return valid ? payload : null;
}

// ---------- 라우트 ----------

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

// ---------- 순위 항목 id ----------
//
// 순위 응답에는 uid 대신 이 값을 싣는다. HMAC(LEADERBOARD_HMAC_SECRET, 날짜+uid)라
// 날짜마다 달라서 여러 날의 순위를 모아도 같은 사람인지 알 수 없고, 되돌릴 수도 없다.
// 신고가 들어오면 서버가 그 날짜의 점수 행을 훑어 원래 uid를 찾는다(handleReport).
const ENTRY_ID_LEN = 22;

async function entryIdKey(env) {
	return importHmacKey(env);
}

async function entryIdFor(key, date, uid) {
	const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`entry:v1:${date}:${uid}`));
	return base64UrlEncode(sig).slice(0, ENTRY_ID_LEN);
}

// ---------- 개인 기록 (2026-09-14) ----------
//
// 난이도×모드별 {완료 횟수, 최고 기록, 누적 시간}과 연속 도전. 예전엔 기기(user://stats.cfg)
// 에만 있어서 재설치하면 사라졌다. 사용자당 한 줄(player_stats)이고 기간이 지나도 지우지 않는다.
//
// 합치는 규칙(기기 여러 대, 오프라인 후 동기화):
//   - 칸마다 완료 횟수가 많은 쪽의 {횟수, 누적 시간}. 같으면 누적 시간이 큰 쪽.
//   - 최고 기록은 두 쪽 중 빠른 값.
//   - 연속 도전은 마지막 플레이 날짜가 늦은 쪽. 같으면 큰 값.
// 더하지 않고 큰 쪽을 고르는 이유: 같은 기록이 두 번 올라와도(재시도·재설치) 부풀지 않게.
// 대신 두 기기가 오프라인으로 따로 쌓은 판은 적은 쪽이 빠진다 — 개인 기록이라 감수한다.
// 클라이언트 StatsManager.merge()와 같은 규칙이어야 한다. 한쪽만 바꾸지 말 것.
//
// 이 값은 클라이언트가 보내는 자기 신고라 순위나 보상에 쓰지 않는다. 인증 키가 있어야
// 쓸 수 있으므로 남이 내 기록을 부풀릴 수는 없다.
const MAX_STATS_JSON_LEN = 4096;
const STATS_KEY_PATTERN = /^[0-3]_[01]$/;
const MAX_STATS_BEST_SECONDS = 360000;

function sanitizeStats(raw) {
	if (raw === null || typeof raw !== "object" || Array.isArray(raw)) return null;
	const entriesIn = raw.entries ?? {};
	if (entriesIn === null || typeof entriesIn !== "object" || Array.isArray(entriesIn)) return null;
	const entries = {};
	for (const [key, e] of Object.entries(entriesIn)) {
		if (!STATS_KEY_PATTERN.test(key) || e === null || typeof e !== "object") return null;
		const completions = Number(e.completions);
		const best = Number(e.best_seconds);
		const total = Number(e.total_seconds);
		if (!Number.isInteger(completions) || completions < 0 || completions > 1000000) return null;
		if (!Number.isFinite(total) || total < 0 || total > 1e9) return null;
		if (!Number.isFinite(best) || !(best === -1 || (best > 0 && best <= MAX_STATS_BEST_SECONDS))) return null;
		entries[key] = { completions, best_seconds: best, total_seconds: total };
	}
	const streakIn = raw.streak ?? {};
	const current = Number(streakIn.current ?? 0);
	const lastPlayDate = String(streakIn.last_play_date ?? "");
	if (!Number.isInteger(current) || current < 0 || current > 100000) return null;
	if (lastPlayDate !== "" && dateToUtcMs(lastPlayDate) === null) return null;
	return { entries, streak: { current, last_play_date: lastPlayDate } };
}

function mergeStats(a, b) {
	if (!a) return b;
	if (!b) return a;
	const entries = {};
	for (const key of new Set([...Object.keys(a.entries), ...Object.keys(b.entries)])) {
		const x = a.entries[key];
		const y = b.entries[key];
		if (!x || !y) {
			entries[key] = x ?? y;
			continue;
		}
		const base = y.completions > x.completions || (y.completions === x.completions && y.total_seconds > x.total_seconds) ? y : x;
		const bests = [x.best_seconds, y.best_seconds].filter((v) => v > 0);
		entries[key] = {
			completions: base.completions,
			total_seconds: base.total_seconds,
			best_seconds: bests.length > 0 ? Math.min(...bests) : -1,
		};
	}
	const sa = a.streak;
	const sb = b.streak;
	const streak = sb.last_play_date > sa.last_play_date || (sb.last_play_date === sa.last_play_date && sb.current > sa.current) ? sb : sa;
	return { entries, streak };
}

async function readStats(env, uid) {
	const row = await env.mosaic_leaderboard.prepare("SELECT stats FROM player_stats WHERE uid = ?1").bind(uid).first();
	if (!row) return null;
	try {
		return sanitizeStats(JSON.parse(row.stats));
	} catch (_e) {
		return null;
	}
}

async function handleGetStats(request, env) {
	const url = new URL(request.url);
	const uid = String(url.searchParams.get("uid") || "").trim();
	if (uid === "" || uid.length > MAX_UID_LEN) return json({ error: "invalid_uid" }, 400);
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	return json({ uid, stats: await readStats(env, uid) });
}

async function handlePostStats(request, env) {
	const text = await request.text();
	if (text.length > MAX_STATS_JSON_LEN * 2) return json({ error: "too_large" }, 413);
	let body;
	try {
		body = JSON.parse(text);
	} catch (_e) {
		return json({ error: "invalid_json" }, 400);
	}
	const uid = String(body.uid ?? "").trim();
	if (uid === "" || uid.length > MAX_UID_LEN) return json({ error: "invalid_uid" }, 400);
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	const incoming = sanitizeStats(body.stats);
	if (!incoming) return json({ error: "invalid_stats" }, 400);
	const merged = mergeStats(await readStats(env, uid), incoming);
	const serialized = JSON.stringify(merged);
	if (serialized.length > MAX_STATS_JSON_LEN) return json({ error: "too_large" }, 413);
	await env.mosaic_leaderboard
		.prepare(
			`INSERT INTO player_stats (uid, stats, updated_at) VALUES (?1, ?2, ?3)
			 ON CONFLICT(uid) DO UPDATE SET stats = excluded.stats, updated_at = excluded.updated_at`
		)
		.bind(uid, serialized, Math.floor(Date.now() / 1000))
		.run();
	return json({ ok: true, stats: merged });
}

async function handleDaily(request, env) {
	const url = new URL(request.url);
	const uid = String(url.searchParams.get("uid") || "").trim();
	const date = String(url.searchParams.get("date") || todayUtc()).trim();

	if (uid === "" || uid.length > MAX_UID_LEN) {
		return json({ error: "invalid_uid" }, 400);
	}
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	if (!withinDateSlop(date)) {
		return json({ error: "invalid_date" }, 400);
	}

	const difficulty = dailyDifficultyForDate(date);
	const preset = DAILY_PRESETS[difficulty];
	const seed = await dailySeedForDate(env, date);
	const token = await mintSubmitToken(env, uid, date, difficulty, seed);

	return json({
		date,
		difficulty,
		grid_size: preset.grid_size,
		clue_reveal_ratio: preset.clue_reveal_ratio,
		seed,
		token,
	});
}

async function handleSubmit(request, env) {
	let body;
	try {
		body = await request.json();
	} catch (_e) {
		return json({ error: "invalid_json" }, 400);
	}

	const uid = String(body.uid ?? "").trim();
	const nickname = String(body.nickname ?? "").trim().slice(0, MAX_NICKNAME_LEN);
	const puzzleDate = String(body.puzzle_date ?? "").trim();
	const elapsedSeconds = Number(body.elapsed_seconds);
	const mistakeCount = Number(body.mistake_count);

	if (uid === "" || uid.length > MAX_UID_LEN) {
		return json({ error: "invalid_uid" }, 400);
	}
	if (!(await isAuthorized(env, request, uid))) return unauthorized(env);
	if (nickname === "") {
		return json({ error: "invalid_nickname" }, 400);
	}
	if (!withinDateSlop(puzzleDate)) {
		return json({ error: "invalid_puzzle_date" }, 400);
	}
	if (!Number.isFinite(elapsedSeconds) || elapsedSeconds < MIN_ELAPSED_SECONDS || elapsedSeconds > MAX_ELAPSED_SECONDS) {
		return json({ error: "invalid_elapsed_seconds" }, 400);
	}
	if (!Number.isInteger(mistakeCount) || mistakeCount < 0 || mistakeCount > MAX_MISTAKES) {
		return json({ error: "invalid_mistake_count" }, 400);
	}

	// 난이도는 클라이언트가 보낸 값을 쓰지 않고 날짜에서 서버가 직접 계산한다.
	// (예전엔 0~3 아무 값이나 받아줘서, 데일리에 존재하지도 않는 난이도 칸에
	// 쓰레기 순위표를 만들 수 있었다.)
	const difficulty = dailyDifficultyForDate(puzzleDate);

	const payload = await verifySubmitToken(env, body.token, uid, puzzleDate, difficulty);
	if (payload === null) {
		return json({ error: "invalid_or_missing_token" }, 401);
	}

	// 신고 검수로 닉네임이 잠긴 사람이면 보낸 닉네임 대신 LOCKED_NICKNAME을 쓴다.
	// 예전엔 기존 행의 닉네임만 SQL로 바꿀 수 있어서, 데일리는 날짜마다 새 행이
	// 생기므로 다음 날 제출하자마자 같은 닉네임이 순위표에 다시 올라왔다.
	//
	// 계정에 연결된 기기가 잠겨 있어도 잠긴 것으로 본다(linked_devices). 안 그러면
	// 잠긴 기기를 새 구글 계정에 연결하는 것만으로 잠금이 풀린다 — 입양이든 기기
	// 데이터를 버리든(설계 4-3절) 제출 uid가 account_id로 바뀌기 때문이다.
	//
	// 조회가 실패하면(schema.sql을 적용하기 전에 이 코드를 배포해 표가 아직 없는 등)
	// 잠기지 않은 것으로 보고 제출은 받는다 — 닉네임 검수는 부가 기능이라 이것 때문에
	// 모든 순위 제출이 500으로 떨어지면 안 된다.
	let lock = null;
	try {
		lock = await env.mosaic_leaderboard
			.prepare(
				`SELECT 1 FROM nickname_locks
				 WHERE uid = ?1 OR uid IN (SELECT device_uid FROM linked_devices WHERE account_id = ?1)
				 LIMIT 1`
			)
			.bind(uid)
			.first();
	} catch (_e) {
		lock = null;
	}
	const storedNickname = lock ? LOCKED_NICKNAME : nickname;

	const submittedAt = Math.floor(Date.now() / 1000);

	// 정책: 그 날의 데일리는 "처음 성공한 한 번"만 리더보드에 반영된다. 데일리는
	// 전 세계가 같은 판을 풀어야 순위 비교가 의미 있는데, 실패(또는 완료) 후
	// 판을 다시 시작하면(재시도, 혹은 메인 화면에서 데일리를 다시 눌러도) 정답을
	// 이미 부분적으로/완전히 알고 있는 채로 다시 풀 수 있다 — "연습해서 외운 뒤
	// 깨끗한 판에서 블리츠"가 가능해져서 "다들 처음 보는 판을 푼다"는 전제가
	// 깨진다. 그래서 (uid, puzzle_date, difficulty) 조합의 점수는 한 번
	// 기록되면 이후 제출은 전부 무시한다(ON CONFLICT DO NOTHING) — 예전처럼
	// "더 빠른 기록이면 갱신"하지 않는다. 재시도 자체는 막지 않는다: 계속
	// 연습해서 완주해도 되지만, 그 결과는 리더보드에 반영되지 않을 뿐이다.
	//
	// nonce 소비와 점수 기록을 D1 batch(암묵적 트랜잭션)로 묶는다. nonce가 이미
	// 쓰였으면 PRIMARY KEY 제약에 걸려 batch 전체가 롤백되므로, "토큰은 소비됐는데
	// 점수는 안 들어감" 또는 그 반대가 생기지 않는다.
	let results;
	try {
		results = await env.mosaic_leaderboard.batch([
			env.mosaic_leaderboard
				.prepare("INSERT INTO used_daily_tokens (nonce, uid, puzzle_date, used_at) VALUES (?1, ?2, ?3, ?4)")
				.bind(payload.nonce, uid, puzzleDate, submittedAt),
			env.mosaic_leaderboard
				.prepare(
					`INSERT INTO scores (uid, nickname, puzzle_date, difficulty, elapsed_seconds, mistake_count, submitted_at)
					 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
					 ON CONFLICT(uid, puzzle_date, difficulty) DO NOTHING`
				)
				.bind(uid, storedNickname, puzzleDate, difficulty, elapsedSeconds, mistakeCount, submittedAt),
		]);
	} catch (_e) {
		// 이 토큰(nonce)으로는 이미 제출했다. 네트워크 재시도로 같은 요청이 두 번
		// 올 수 있으므로 에러가 아니라 "이미 처리됨"으로 응답한다(멱등).
		return json({ ok: true, already_submitted: true, difficulty });
	}

	// DO NOTHING이 실제로 아무 것도 안 바꿨으면(오늘 기록이 이미 있었으면)
	// changes가 0이다 — 그 경우도 "이미 제출됨"으로 알려준다. 토큰(nonce)
	// 자체는 이번에 처음 쓰인 것이라도(재시도로 새로 GET /daily를 받았을 수
	// 있으므로) 위 catch와는 다른 경로로 여기 도달한다.
	const scoreInsertChanges = results?.[1]?.meta?.changes ?? 0;
	if (scoreInsertChanges === 0) {
		return json({ ok: true, already_submitted: true, difficulty });
	}

	return json({ ok: true, difficulty });
}

async function handleQuery(request, env) {
	const url = new URL(request.url);
	const date = url.searchParams.get("date") || todayUtc();
	const requestedUid = url.searchParams.get("uid") || "";
	// 1~MAX_LIMIT 정수로 자른다. 예전엔 음수가 그대로 SQL LIMIT에 들어가 SQLite가 "제한 없음"으로
	// 읽었다 — limit=-1 하나로 그 날 순위 전체를 한 번에 긁어갈 수 있었다.
	const limit = Math.max(1, Math.min(Math.floor(Number(url.searchParams.get("limit"))) || DEFAULT_LIMIT, MAX_LIMIT));

	if (dateToUtcMs(date) === null) {
		return json({ error: "invalid_date" }, 400);
	}

	// 조회 난이도도 날짜에서 유도한다 — 그 날의 데일리는 하나뿐이라 클라이언트가
	// 난이도를 따로 고를 이유가 없다. (difficulty 쿼리 파라미터는 하위 호환으로
	// 받아주되 무시한다.)
	const difficulty = dailyDifficultyForDate(date);

	// "내 기록"은 인증된 uid일 때만 계산한다. 키 없이 남의 uid를 넣으면 그냥 무시한다
	// (순위와 기록 자체는 공개 정보라 거절까지 할 필요는 없다).
	const uid = requestedUid !== "" && (await isAuthorized(env, request, requestedUid)) ? requestedUid : "";

	const topRows = await env.mosaic_leaderboard.prepare(
		`SELECT uid, nickname, elapsed_seconds, mistake_count,
		        ROW_NUMBER() OVER (ORDER BY elapsed_seconds ASC, mistake_count ASC, submitted_at ASC) AS rank
		 FROM scores
		 WHERE puzzle_date = ?1 AND difficulty = ?2
		 ORDER BY rank ASC
		 LIMIT ?3`
	)
		.bind(date, difficulty, limit)
		.all();

	let me = null;
	if (uid !== "") {
		const meRow = await env.mosaic_leaderboard.prepare(
			`SELECT uid, nickname, elapsed_seconds, mistake_count, rank FROM (
			   SELECT uid, nickname, elapsed_seconds, mistake_count,
			          ROW_NUMBER() OVER (ORDER BY elapsed_seconds ASC, mistake_count ASC, submitted_at ASC) AS rank
			   FROM scores
			   WHERE puzzle_date = ?1 AND difficulty = ?2
			 ) WHERE uid = ?3`
		)
			.bind(date, difficulty, uid)
			.first();
		if (meRow) {
			me = {
				rank: meRow.rank,
				elapsed_seconds: meRow.elapsed_seconds,
				mistake_count: meRow.mistake_count,
				in_top: meRow.rank <= limit,
			};
		}
	}

	// ⚠️ 응답에 uid를 싣지 않는다. 예전엔 모든 항목에 uid가 그대로 있었고, uid만 알면
	// 그 사람의 픽을 쓸 수 있었다(인증이 붙기 전). 인증이 붙은 지금도 uid는 계정·기기를
	// 가리키는 식별자라 공개할 이유가 없다. 신고는 entry_id로 받는다. 되돌리지 말 것.
	const key = await entryIdKey(env);
	const entries = [];
	for (const row of topRows.results) {
		entries.push({
			rank: row.rank,
			entry_id: await entryIdFor(key, date, row.uid),
			is_me: uid !== "" && row.uid === uid,
			nickname: row.nickname,
			elapsed_seconds: row.elapsed_seconds,
			mistake_count: row.mistake_count,
		});
	}

	return json({ date, difficulty, entries, me });
}

// 불쾌한 닉네임 신고. 자동 필터/조치는 없고 reports 테이블에 쌓아두기만 한다 —
// 실제 처리(닉네임 초기화 등)는 사람이 직접 D1을 조회해서 판단(README.md 참고).
async function handleReport(request, env) {
	let body;
	try {
		body = await request.json();
	} catch (_e) {
		return json({ error: "invalid_json" }, 400);
	}

	const reporterUid = String(body.reporter_uid ?? "").trim();
	const entryId = String(body.entry_id ?? "").trim();
	const puzzleDate = String(body.puzzle_date ?? "").trim();
	const reason = String(body.reason ?? "").trim().slice(0, MAX_REASON_LEN);

	if (reporterUid === "" || reporterUid.length > MAX_UID_LEN) {
		return json({ error: "invalid_reporter_uid" }, 400);
	}
	// 신고자도 인증한다 — 안 그러면 남의 이름으로 신고를 쌓을 수 있다.
	if (!(await isAuthorized(env, request, reporterUid))) return unauthorized(env);
	if (entryId === "" || entryId.length > 64) {
		return json({ error: "invalid_entry_id" }, 400);
	}
	if (dateToUtcMs(puzzleDate) === null) {
		return json({ error: "invalid_puzzle_date" }, 400);
	}

	// 앱은 다른 사람의 uid를 모르지만, 제재(nickname_locks)는 uid 단위라 여기서 원래 uid를
	// 찾아 reports에 **그대로 기록한다**. 검수 절차(README)는 예전과 같다.
	// 그 날짜의 점수 행만 훑는다 — 하루치라 규모가 커져도 이 비용은 신고 건수에만 비례한다.
	const difficulty = dailyDifficultyForDate(puzzleDate);
	const rows = await env.mosaic_leaderboard
		.prepare("SELECT uid, nickname FROM scores WHERE puzzle_date = ?1 AND difficulty = ?2")
		.bind(puzzleDate, difficulty)
		.all();
	const key = await entryIdKey(env);
	let target = null;
	for (const row of rows.results) {
		if ((await entryIdFor(key, puzzleDate, row.uid)) === entryId) {
			target = row;
			break;
		}
	}
	if (!target) return json({ error: "entry_not_found" }, 404);
	if (target.uid === reporterUid) return json({ error: "cannot_report_self" }, 400);

	// 같은 사람이 같은 대상을 같은 날짜로 여러 번 신고해도 한 줄만 남긴다(연타로
	// D1을 채우는 걸 막고, 사람이 검수할 큐도 깨끗하게 유지).
	await env.mosaic_leaderboard
		.prepare(
			`INSERT INTO reports (reporter_uid, target_uid, target_nickname, puzzle_date, difficulty, reason, created_at, status)
			 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, 'open')
			 ON CONFLICT(reporter_uid, target_uid, puzzle_date) DO NOTHING`
		)
		.bind(reporterUid, target.uid, target.nickname, puzzleDate, difficulty, reason, Math.floor(Date.now() / 1000))
		.run();

	return json({ ok: true });
}

// ---------- 계정 연결 (Google Play Games Services) ----------
//
// docs/account-plan.md 4절. backend/shop/src/index.js의 같은 구역과 판박이인데,
// 두 워커가 **별개 D1**이라 교차 트랜잭션이 안 돼서(설계 4-2절) 공유 모듈로
// 묶지 않고 각자 자기 DB만 보고 독립적으로 판단한다. 이 파일이 checkRateLimit /
// todayUtc / dateToUtcMs를 shop과 따로 갖고 있는 것과 같은 이유다.
//
// 제일 중요한 건 4-1절이다: **클라이언트가 보낸 player ID를 그대로 믿으면 안 된다.**
// 믿으면 아무나 남의 player ID를 적어 보내서 그 계정 순위를 덮어쓸 수 있다.
// 클라이언트는 PGS의 server-side access로 받은 auth code만 보내고, 서버는 그걸
// Google과 직접 교환해서 얻은 player ID만 신뢰한다.
//
// 클라이언트는 shop 워커와 이 워커에 각각 /link-account를 부른다. auth code는
// 1회용이라 **워커마다 새 auth code가 필요하다**(requestServerSideAccess를 두 번).

// player ID(숫자 문자열) 앞에 붙이는 표식. uid 컬럼에는 기기 uid(32자리 hex)와
// 계정 id가 섞여 들어가므로 값만 보고 어느 쪽인지 구분되게 접두사를 둔다.
// shop 쪽과 **반드시 같은 값**이어야 한다 — 두 DB에 같은 계정 id가 들어가야
// 클라이언트가 하나의 uid로 양쪽을 부를 수 있다. 바꾸면 기존 연결이 깨진다.
const ACCOUNT_ID_PREFIX = "g:";
const MAX_AUTH_CODE_LEN = 1024;

// auth code를 Google과 교환해서 **검증된** player ID를 얻는다.
//   1) oauth2.googleapis.com/token             — auth code   -> access token
//   2) games.googleapis.com/games/v1/players/me — access token -> playerId
// 실패하면 { ok: false, status, reason }을 돌려준다.
async function verifiedAccountId(env, authCode) {
	// 아직 Play Console에 PGS를 구성하지 않았으면 시크릿이 비어 있다. 그 상태로
	// 성공한 척하면 안 되므로 준비가 안 됐다고 정직하게 알린다.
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

// 충돌 화면에 보여줄 leaderboard 쪽 요약(설계 4-3절). pix / owned_items는 shop
// 워커가 따로 돌려주므로 클라이언트가 두 응답을 합쳐서 보여준다.
//
// best_seconds는 기록이 하나도 없으면 0이 아니라 **null**이다 — 0으로 주면
// "0초에 깼다"는 거짓말이 된다(CLAUDE.md의 -1/— 규칙과 같은 취지).
async function leaderboardSummary(env, uid) {
	// 개인 기록이 있으면 그걸로 센다(전체 기간). 점수 표는 8일만 보관해서 "최근"밖에 못 센다.
	const stats = await readStats(env, uid);
	if (stats) {
		let clears = 0;
		const bests = [];
		for (const e of Object.values(stats.entries)) {
			clears += e.completions;
			if (e.best_seconds > 0) bests.push(e.best_seconds);
		}
		return { clears, best_seconds: bests.length > 0 ? Math.min(...bests) : null };
	}
	const row = await env.mosaic_leaderboard
		.prepare("SELECT COUNT(*) AS clears, MIN(elapsed_seconds) AS best FROM scores WHERE uid = ?1")
		.bind(uid)
		.first();
	return {
		clears: row ? row.clears : 0,
		best_seconds: row && row.best !== null ? row.best : null,
	};
}

// "이 uid에 데이터가 있는가" 판정. scores만 본다 — 사용자가 잃을까 봐 걱정하는
// leaderboard 데이터는 순위 기록뿐이고, 충돌 화면에 보여주는 숫자도 그것뿐이다.
//   - used_daily_tokens: 토큰만 받고 제출은 안 한 흔적. 옮겨도 잃을 게 없다.
//   - reports: 남이 이 계정을 신고한 줄일 수도 있다. 그걸 "계정에 데이터가 있다"로
//     세면 남이 신고 한 번 넣는 것만으로 남의 연결을 충돌 화면으로 밀어낼 수 있다.
async function leaderboardDataCount(env, uid) {
	// ⚠️ 점수 표만 보면 8일 넘게 쉰 계정이 "빈 계정"으로 보여 입양이 일어난다(점수는
	// 보관 기간 정리로 지워진다). 지우지 않는 개인 기록도 같이 센다.
	const row = await env.mosaic_leaderboard
		.prepare("SELECT (SELECT COUNT(*) FROM scores WHERE uid = ?1) + (SELECT COUNT(*) FROM player_stats WHERE uid = ?1) AS cnt")
		.bind(uid)
		.first();
	return row ? row.cnt : 0;
}

// 입양 뒤 기기 uid 아래 남은 행 수(아래 UPDATE OR IGNORE 주석 참고).
async function leaderboardLeftoverCount(env, uid) {
	const row = await env.mosaic_leaderboard
		.prepare(
			`SELECT (SELECT COUNT(*) FROM scores WHERE uid = ?1)
			      + (SELECT COUNT(*) FROM used_daily_tokens WHERE uid = ?1)
			      + (SELECT COUNT(*) FROM reports WHERE reporter_uid = ?1 OR target_uid = ?1)
			      + (SELECT COUNT(*) FROM player_stats WHERE uid = ?1) AS cnt`
		)
		.bind(uid)
		.first();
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
	// shop 쪽에서는 그게 돈을 지우는 조작이 되고, 여기서도 같은 이유로 두 워커의
	// 선택지를 다르게 두지 않는다. 되살리지 말 것.
	if (choice !== "" && choice !== "account") return json({ error: "unsupported_choice" }, 400);

	const verified = await verifiedAccountId(env, authCode);
	if (!verified.ok) return json({ error: verified.reason }, verified.status);
	const accountId = verified.account_id;

	// 이미 연결된 기기면 아무것도 쓰지 않고 기록된 값만 돌려준다(멱등).
	// 검증을 먼저 하고 여기 오는 이유: 남의 폰에 자기 구글 계정으로 로그인해서
	// 그 폰에 기록된 account_id를 받아가는 걸 막으려면, 기록된 계정과 방금
	// 검증된 계정이 같은지 확인해야 한다.
	const linked = await env.mosaic_leaderboard
		.prepare("SELECT account_id, outcome FROM linked_devices WHERE device_uid = ?1")
		.bind(deviceUid)
		.first();
	if (linked) {
		if (linked.account_id !== accountId) {
			// 이 기기는 이미 다른 계정에 연결돼 있다. 해제 경로는 아직 없다
			// (docs/account-plan.md 9절 미결정).
			return json({ error: "device_linked_to_other_account" }, 409);
		}
		return json({
			status: "linked",
			already_linked: true,
			account_id: accountId,
			auth_token: await mintAuthToken(env, accountId),
			outcome: linked.outcome,
			summary: await leaderboardSummary(env, accountId),
		});
	}

	const accountRows = await leaderboardDataCount(env, accountId);

	if (accountRows > 0) {
		if (choice !== "account") {
			// 설계 4-3절: 사용자가 고르기 전에는 **아무것도 쓰지 않는다.**
			return json({
				status: "conflict",
				account_id: accountId,
				device: await leaderboardSummary(env, deviceUid),
				account: await leaderboardSummary(env, accountId),
			});
		}
		// "계정 데이터로 계속" — 연결만 기록하고 기기 행은 **건드리지 않는다.**
		// 진 쪽이 원래 uid 아래 그대로 남아 있어야 로그아웃으로 되돌릴 수 있다.
		await env.mosaic_leaderboard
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
			summary: await leaderboardSummary(env, accountId),
		});
	}

	// 계정이 비었다 → 입양. 기기 uid의 행을 전부 account_id로 옮긴다(설계 4-3절의
	// leaderboard 목록: scores, used_daily_tokens, reports의 reporter_uid/target_uid).
	//
	// UPDATE OR IGNORE인 이유: scores에는 UNIQUE(uid, puzzle_date, difficulty)가,
	// reports에는 UNIQUE(reporter_uid, target_uid, puzzle_date)가 걸려 있어서 계정
	// 쪽에 같은 키가 있으면 갱신이 실패한다. 입양은 계정에 기록이 없을 때만 하므로
	// 실제로는 일어날 수 없지만, 만에 하나 그렇게 되더라도 batch 전체가 터지는
	// 대신 못 옮긴 행이 기기 uid 아래 **그대로 남게** 한다. 설계 문서는
	// "INSERT OR IGNORE + 남은 행 삭제"를 적어뒀지만 그 '삭제'는 같은 문서 4-3절의
	// "아무것도 지우지 않는다" 원칙과 어긋나서 쓰지 않는다 — 대신 남은 행 수를
	// 응답에 실어 조용히 묻히지 않게 한다.
	const now = Math.floor(Date.now() / 1000);
	// batch는 하나의 트랜잭션이라 중간에 실패하면 전부 롤백된다 — "행은 옮겼는데
	// 연결 기록이 없다"(또는 그 반대) 상태가 생기지 않는다.
	await env.mosaic_leaderboard.batch([
		env.mosaic_leaderboard.prepare("UPDATE OR IGNORE scores SET uid = ?1 WHERE uid = ?2").bind(accountId, deviceUid),
		env.mosaic_leaderboard.prepare("UPDATE OR IGNORE used_daily_tokens SET uid = ?1 WHERE uid = ?2").bind(accountId, deviceUid),
		env.mosaic_leaderboard.prepare("UPDATE OR IGNORE player_stats SET uid = ?1 WHERE uid = ?2").bind(accountId, deviceUid),
		env.mosaic_leaderboard.prepare("UPDATE OR IGNORE reports SET reporter_uid = ?1 WHERE reporter_uid = ?2").bind(accountId, deviceUid),
		env.mosaic_leaderboard.prepare("UPDATE OR IGNORE reports SET target_uid = ?1 WHERE target_uid = ?2").bind(accountId, deviceUid),
		env.mosaic_leaderboard
			.prepare(
				`INSERT INTO linked_devices (device_uid, account_id, linked_at, outcome)
				 VALUES (?1, ?2, ?3, 'adopted')
				 ON CONFLICT(device_uid) DO NOTHING`
			)
			.bind(deviceUid, accountId, now),
	]);

	const leftover = await leaderboardLeftoverCount(env, deviceUid);
	const resp = {
		status: "linked",
		account_id: accountId,
		auth_token: await mintAuthToken(env, accountId),
		outcome: "adopted",
		summary: await leaderboardSummary(env, accountId),
	};
	if (leftover > 0) resp.leftover_device_rows = leftover;
	return json(resp);
}

// ---------- 보관 기간 정리 (cron — wrangler.toml [triggers]) ----------
//
// 예전엔 정리 작업이 없어서 점수·토큰·신고가 무한히 쌓였다(schema.sql에 DELETE를
// 주석으로만 적어뒀다). 하루 한 번 아래 기준으로 지운다.
//
// ⚠️ 기간을 줄이기 전에 기댄 곳을 확인할 것:
//   - 점수: 리더보드 화면이 최근 7일 탭을 보여준다(leaderboard.gd DATE_TAB_COUNT).
//     기기 날짜가 UTC보다 하루 늦을 수 있어서 하루를 더해 8일.
//     계정 충돌 요약의 clears/best_seconds도 이 표에서 세므로 "최근 기록"이 된다.
//   - 토큰 nonce: 토큰 유효기간이 24시간(TOKEN_VALID_SECONDS)이라 그보다 오래된
//     nonce는 다시 쓰일 수 없다. 두 배 여유.
//   - 신고: **처리 안 된 것(open)은 절대 지우지 않는다.** 처리 끝난 것만 30일 뒤.
//     nickname_locks·linked_devices는 기간과 무관한 상태라 지우지 않는다.
const SCORE_RETENTION_DAYS = 8;
const USED_TOKEN_RETENTION_SECONDS = 2 * TOKEN_VALID_SECONDS;
const RESOLVED_REPORT_RETENTION_SECONDS = 30 * 24 * 3600;

function utcDateStringDaysAgo(days) {
	const d = new Date(Date.now() - days * 86400000);
	return `${d.getUTCFullYear()}${String(d.getUTCMonth() + 1).padStart(2, "0")}${String(d.getUTCDate()).padStart(2, "0")}`;
}

async function runRetentionCleanup(env) {
	const now = Math.floor(Date.now() / 1000);
	// puzzle_date는 "YYYYMMDD" 문자열이라 사전순 비교가 곧 날짜 비교다.
	const results = await env.mosaic_leaderboard.batch([
		env.mosaic_leaderboard
			.prepare("DELETE FROM scores WHERE puzzle_date < ?1")
			.bind(utcDateStringDaysAgo(SCORE_RETENTION_DAYS)),
		env.mosaic_leaderboard
			.prepare("DELETE FROM used_daily_tokens WHERE used_at < ?1")
			.bind(now - USED_TOKEN_RETENTION_SECONDS),
		env.mosaic_leaderboard
			.prepare("DELETE FROM reports WHERE status = 'resolved' AND created_at < ?1")
			.bind(now - RESOLVED_REPORT_RETENTION_SECONDS),
	]);
	const [scores, tokens, reports] = results.map((r) => r?.meta?.changes ?? 0);
	console.log(`retention cleanup: scores=${scores} used_daily_tokens=${tokens} resolved_reports=${reports}`);
}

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
		if (url.pathname === "/daily" && request.method === "GET") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_LENIENT", request))) return tooManyRequests();
			return handleDaily(request, env);
		}
		if (url.pathname === "/scores" && request.method === "POST") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handleSubmit(request, env);
		}
		if (url.pathname === "/scores" && request.method === "GET") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_LENIENT", request))) return tooManyRequests();
			return handleQuery(request, env);
		}
		if (url.pathname === "/report" && request.method === "POST") {
			// 유일하게 계속 새 행이 쌓이는(dedup은 있지만 그 전에 매번 D1 조회 +
			// INSERT가 나감) 쓰기 경로라 가장 낮은 한도를 건다.
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handleReport(request, env);
		}
		if (url.pathname === "/stats" && request.method === "GET") {
			if (!(await checkRateLimit(env, "RATE_LIMITER_LENIENT", request))) return tooManyRequests();
			return handleGetStats(request, env);
		}
		if (url.pathname === "/stats" && request.method === "POST") {
			// 판을 끝낼 때마다 한 번 — 사람 손 속도라 STRICT로 충분하다.
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handlePostStats(request, env);
		}
		if (url.pathname === "/link-account" && request.method === "POST") {
			// 재화(순위 기록)가 걸린 쓰기 + Google 토큰 교환까지 나가는 경로라 STRICT(설계 4-4절).
			if (!(await checkRateLimit(env, "RATE_LIMITER_STRICT", request))) return tooManyRequests();
			return handleLinkAccount(request, env);
		}
		return json({ error: "not_found" }, 404);
	},
};
