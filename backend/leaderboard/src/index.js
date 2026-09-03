// 데일리모자이크 데일리 퍼즐 리더보드 + 데일리 시드 발급 API (Cloudflare Workers + D1).
//
// 계정 시스템이 없으므로(SettingsManager.uid는 기기에서 랜덤 생성된 값) 완전한
// 부정 제출 방지는 불가능하다. 여기서는 "상식적인 범위" 검증 + 1회용 서명 토큰까지만
// 한다 — 이 프로젝트 전반의 기조(안 되는 걸 되는 척하지 않기)를 그대로 따름.
//
// 라우트:
//   GET  /daily?uid=...&date=YYYYMMDD
//        → 그날의 시드/난이도/격자크기 + 제출용 1회용 토큰
//   POST /scores  { uid, nickname, puzzle_date, elapsed_seconds, mistake_count, token }
//   GET  /scores?date=YYYYMMDD&uid=...&limit=50
//   POST /report  { reporter_uid, target_uid, puzzle_date, reason }

const MAX_ELAPSED_SECONDS = 7200; // 2시간 — 이보다 오래 걸렸다는 제출은 비정상으로 간주
const MIN_ELAPSED_SECONDS = 1;
// 제출되는 mistake_count는 "남은 목숨"이 아니라 그 판에서 실제로 저지른 실수의
// 총합(GameManager.total_mistakes)이다. 광고로 "이어하기"를 할 때마다 목숨은
// 5회 제한으로 되돌아가지만 누적 실수는 계속 쌓이므로, 5로 막으면 이어하기를 한
// 사람의 정직한 제출이 거부된다. 상한은 "이 이상은 비정상"이라는 위생 검사용.
const MAX_MISTAKES = 99;
const MAX_NICKNAME_LEN = 20;
const MAX_UID_LEN = 64;
const MAX_REASON_LEN = 200;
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
	"Access-Control-Allow-Headers": "Content-Type",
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

async function handleDaily(request, env) {
	const url = new URL(request.url);
	const uid = String(url.searchParams.get("uid") || "").trim();
	const date = String(url.searchParams.get("date") || todayUtc()).trim();

	if (uid === "" || uid.length > MAX_UID_LEN) {
		return json({ error: "invalid_uid" }, 400);
	}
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
				.bind(uid, nickname, puzzleDate, difficulty, elapsedSeconds, mistakeCount, submittedAt),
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
	const uid = url.searchParams.get("uid") || "";
	const limit = Math.min(Number(url.searchParams.get("limit")) || DEFAULT_LIMIT, MAX_LIMIT);

	if (dateToUtcMs(date) === null) {
		return json({ error: "invalid_date" }, 400);
	}

	// 조회 난이도도 날짜에서 유도한다 — 그 날의 데일리는 하나뿐이라 클라이언트가
	// 난이도를 따로 고를 이유가 없다. (difficulty 쿼리 파라미터는 하위 호환으로
	// 받아주되 무시한다.)
	const difficulty = dailyDifficultyForDate(date);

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

	return json({
		date,
		difficulty,
		entries: topRows.results.map((row) => ({
			rank: row.rank,
			uid: row.uid,
			nickname: row.nickname,
			elapsed_seconds: row.elapsed_seconds,
			mistake_count: row.mistake_count,
		})),
		me,
	});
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
	const targetUid = String(body.target_uid ?? "").trim();
	const puzzleDate = String(body.puzzle_date ?? "").trim();
	const reason = String(body.reason ?? "").trim().slice(0, MAX_REASON_LEN);

	if (reporterUid === "" || reporterUid.length > MAX_UID_LEN) {
		return json({ error: "invalid_reporter_uid" }, 400);
	}
	if (targetUid === "" || targetUid.length > MAX_UID_LEN) {
		return json({ error: "invalid_target_uid" }, 400);
	}
	if (dateToUtcMs(puzzleDate) === null) {
		return json({ error: "invalid_puzzle_date" }, 400);
	}

	const difficulty = dailyDifficultyForDate(puzzleDate);
	const targetRow = await env.mosaic_leaderboard
		.prepare("SELECT nickname FROM scores WHERE uid = ?1 AND puzzle_date = ?2 AND difficulty = ?3")
		.bind(targetUid, puzzleDate, difficulty)
		.first();
	const targetNickname = targetRow ? targetRow.nickname : "";

	// 같은 사람이 같은 대상을 같은 날짜로 여러 번 신고해도 한 줄만 남긴다(연타로
	// D1을 채우는 걸 막고, 사람이 검수할 큐도 깨끗하게 유지).
	await env.mosaic_leaderboard
		.prepare(
			`INSERT INTO reports (reporter_uid, target_uid, target_nickname, puzzle_date, difficulty, reason, created_at, status)
			 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, 'open')
			 ON CONFLICT(reporter_uid, target_uid, puzzle_date) DO NOTHING`
		)
		.bind(reporterUid, targetUid, targetNickname, puzzleDate, difficulty, reason, Math.floor(Date.now() / 1000))
		.run();

	return json({ ok: true });
}

export default {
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
		return json({ error: "not_found" }, 404);
	},
};
