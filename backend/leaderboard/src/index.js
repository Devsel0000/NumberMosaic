// 데일리모자이크 데일리 퍼즐 리더보드 API (Cloudflare Workers + D1).
//
// 계정 시스템이 없으므로(SettingsManager.uid는 기기에서 랜덤 생성된 값) 완전한
// 부정 제출 방지는 불가능하다. 여기서는 "상식적인 범위" 검증만 한다 — 이 프로젝트
// 전반의 기조(안 되는 걸 되는 척하지 않기)를 그대로 따름.
//
// 라우트:
//   POST /scores  { uid, nickname, puzzle_date, difficulty, elapsed_seconds, mistake_count }
//   GET  /scores?date=YYYYMMDD&difficulty=0-3&uid=...&limit=50

const MAX_ELAPSED_SECONDS = 7200; // 2시간 — 이보다 오래 걸렸다는 제출은 비정상으로 간주
const MIN_ELAPSED_SECONDS = 1;
const MAX_MISTAKES = 5; // GameManager.mistake_limit과 동일
const MAX_NICKNAME_LEN = 20;
const MAX_UID_LEN = 32;
const MAX_REASON_LEN = 200;
const DATE_SLOP_DAYS = 2; // 기기 로컬 날짜와 서버(UTC) 날짜 오차 허용 범위
const DEFAULT_LIMIT = 50;
const MAX_LIMIT = 100;
const TOKEN_VALID_SECONDS = 24 * 3600; // daily-token 유효기간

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

function todayUtc() {
	const d = new Date();
	return `${d.getUTCFullYear()}${String(d.getUTCMonth() + 1).padStart(2, "0")}${String(d.getUTCDate()).padStart(2, "0")}`;
}

function withinDateSlop(dateStr) {
	const y = Number(dateStr.slice(0, 4));
	const m = Number(dateStr.slice(4, 6));
	const d = Number(dateStr.slice(6, 8));
	const candidate = Date.UTC(y, m - 1, d);
	const now = Date.now();
	const slopMs = DATE_SLOP_DAYS * 86400 * 1000;
	return Math.abs(candidate - now) <= slopMs;
}

// ---------- 데일리 토큰(HMAC 서명) ----------
//
// 계정 시스템이 없어서 완전한 부정 제출 방지는 불가능하지만, 최소한 "서버를
// 한 번도 안 거치고 curl 한 줄로 순위를 조작"하는 수준은 막는다: 퍼즐을
// 시작할 때 서버가 (uid, 날짜, 난이도)를 서명한 토큰을 발급하고, 제출할 때
// 그 토큰을 같이 요구한다. 서명 비밀키는 서버에만 있으므로 클라이언트가
// 토큰을 위조할 수 없다. 진짜로 퍼즐을 풀었다는 증거는 아니고, 네트워크
// 트래픽을 들여다보고 토큰을 재사용하면 여전히 뚫릴 수 있다 — "완전 차단"이
// 아니라 "장벽을 올리는" 용도.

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

async function mintDailyToken(env, uid, puzzleDate, difficulty) {
	const encoder = new TextEncoder();
	const payload = JSON.stringify({ uid, puzzle_date: puzzleDate, difficulty, issued_at: Math.floor(Date.now() / 1000) });
	const payloadBytes = encoder.encode(payload);
	const key = await importHmacKey(env);
	const signature = await crypto.subtle.sign("HMAC", key, payloadBytes);
	return `${base64UrlEncode(payloadBytes)}.${base64UrlEncode(signature)}`;
}

async function verifyDailyToken(env, token, uid, puzzleDate, difficulty) {
	if (typeof token !== "string" || !token.includes(".")) return false;
	const [payloadB64, sigB64] = token.split(".");
	let payloadBytes, payload;
	try {
		payloadBytes = base64UrlDecode(payloadB64);
		payload = JSON.parse(new TextDecoder().decode(payloadBytes));
	} catch (_e) {
		return false;
	}
	if (payload.uid !== uid || payload.puzzle_date !== puzzleDate || payload.difficulty !== difficulty) {
		return false;
	}
	if (typeof payload.issued_at !== "number") return false;
	const now = Math.floor(Date.now() / 1000);
	if (now - payload.issued_at > TOKEN_VALID_SECONDS || payload.issued_at > now + 60) {
		return false;
	}
	let sigBytes;
	try {
		sigBytes = base64UrlDecode(sigB64);
	} catch (_e) {
		return false;
	}
	const key = await importHmacKey(env);
	return crypto.subtle.verify("HMAC", key, sigBytes, payloadBytes);
}

async function handleDailyToken(request, env) {
	const url = new URL(request.url);
	const uid = String(url.searchParams.get("uid") || "").trim();
	const puzzleDate = String(url.searchParams.get("puzzle_date") || "").trim();
	const difficulty = Number(url.searchParams.get("difficulty"));

	if (uid === "" || uid.length > MAX_UID_LEN) {
		return json({ error: "invalid_uid" }, 400);
	}
	if (!/^\d{8}$/.test(puzzleDate) || !withinDateSlop(puzzleDate)) {
		return json({ error: "invalid_puzzle_date" }, 400);
	}
	if (!Number.isInteger(difficulty) || difficulty < 0 || difficulty > 3) {
		return json({ error: "invalid_difficulty" }, 400);
	}

	const token = await mintDailyToken(env, uid, puzzleDate, difficulty);
	return json({ token });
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
	const difficulty = Number(body.difficulty);
	const elapsedSeconds = Number(body.elapsed_seconds);
	const mistakeCount = Number(body.mistake_count);

	if (uid === "" || uid.length > MAX_UID_LEN) {
		return json({ error: "invalid_uid" }, 400);
	}
	if (nickname === "") {
		return json({ error: "invalid_nickname" }, 400);
	}
	if (!/^\d{8}$/.test(puzzleDate) || !withinDateSlop(puzzleDate)) {
		return json({ error: "invalid_puzzle_date" }, 400);
	}
	if (!Number.isInteger(difficulty) || difficulty < 0 || difficulty > 3) {
		return json({ error: "invalid_difficulty" }, 400);
	}
	if (!Number.isFinite(elapsedSeconds) || elapsedSeconds < MIN_ELAPSED_SECONDS || elapsedSeconds > MAX_ELAPSED_SECONDS) {
		return json({ error: "invalid_elapsed_seconds" }, 400);
	}
	if (!Number.isInteger(mistakeCount) || mistakeCount < 0 || mistakeCount > MAX_MISTAKES) {
		return json({ error: "invalid_mistake_count" }, 400);
	}

	const tokenValid = await verifyDailyToken(env, body.token, uid, puzzleDate, difficulty);
	if (!tokenValid) {
		return json({ error: "invalid_or_missing_token" }, 401);
	}

	const submittedAt = Math.floor(Date.now() / 1000);

	// nickname은 예전엔 제출할 때마다 무조건 덮어썼는데, 그러면 남의 uid만 알면
	// 그 사람보다 빠른 시간을 만들 필요도 없이 이름만 아무거나로 바꿔치기할 수
	// 있었다(닉네임 스푸핑). 이제 점수가 실제로 갱신될 때만 닉네임도 같이 갱신한다.
	await env.mosaic_leaderboard.prepare(
		`INSERT INTO scores (uid, nickname, puzzle_date, difficulty, elapsed_seconds, mistake_count, submitted_at)
		 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
		 ON CONFLICT(uid, puzzle_date, difficulty) DO UPDATE SET
		   nickname = CASE WHEN excluded.elapsed_seconds < scores.elapsed_seconds THEN excluded.nickname ELSE scores.nickname END,
		   elapsed_seconds = CASE WHEN excluded.elapsed_seconds < scores.elapsed_seconds THEN excluded.elapsed_seconds ELSE scores.elapsed_seconds END,
		   mistake_count = CASE WHEN excluded.elapsed_seconds < scores.elapsed_seconds THEN excluded.mistake_count ELSE scores.mistake_count END,
		   submitted_at = CASE WHEN excluded.elapsed_seconds < scores.elapsed_seconds THEN excluded.submitted_at ELSE scores.submitted_at END`
	)
		.bind(uid, nickname, puzzleDate, difficulty, elapsedSeconds, mistakeCount, submittedAt)
		.run();

	return json({ ok: true });
}

async function handleQuery(request, env) {
	const url = new URL(request.url);
	const date = url.searchParams.get("date") || todayUtc();
	const difficulty = Number(url.searchParams.get("difficulty"));
	const uid = url.searchParams.get("uid") || "";
	const limit = Math.min(Number(url.searchParams.get("limit")) || DEFAULT_LIMIT, MAX_LIMIT);

	if (!/^\d{8}$/.test(date)) {
		return json({ error: "invalid_date" }, 400);
	}
	if (!Number.isInteger(difficulty) || difficulty < 0 || difficulty > 3) {
		return json({ error: "invalid_difficulty" }, 400);
	}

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
	const difficulty = Number(body.difficulty);
	const reason = String(body.reason ?? "").trim().slice(0, MAX_REASON_LEN);

	if (reporterUid === "" || reporterUid.length > MAX_UID_LEN) {
		return json({ error: "invalid_reporter_uid" }, 400);
	}
	if (targetUid === "" || targetUid.length > MAX_UID_LEN) {
		return json({ error: "invalid_target_uid" }, 400);
	}
	if (!/^\d{8}$/.test(puzzleDate)) {
		return json({ error: "invalid_puzzle_date" }, 400);
	}
	if (!Number.isInteger(difficulty) || difficulty < 0 || difficulty > 3) {
		return json({ error: "invalid_difficulty" }, 400);
	}

	const targetRow = await env.mosaic_leaderboard
		.prepare("SELECT nickname FROM scores WHERE uid = ?1 AND puzzle_date = ?2 AND difficulty = ?3")
		.bind(targetUid, puzzleDate, difficulty)
		.first();
	const targetNickname = targetRow ? targetRow.nickname : "";

	await env.mosaic_leaderboard
		.prepare(
			`INSERT INTO reports (reporter_uid, target_uid, target_nickname, puzzle_date, difficulty, reason, created_at, status)
			 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, 'open')`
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
		if (url.pathname === "/daily-token" && request.method === "GET") {
			return handleDailyToken(request, env);
		}
		if (url.pathname === "/scores" && request.method === "POST") {
			return handleSubmit(request, env);
		}
		if (url.pathname === "/scores" && request.method === "GET") {
			return handleQuery(request, env);
		}
		if (url.pathname === "/report" && request.method === "POST") {
			return handleReport(request, env);
		}
		return json({ error: "not_found" }, 404);
	},
};
