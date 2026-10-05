// 두 워커의 scheduled()(보관 기간 정리)를 가짜 D1로 실제 호출해 SQL과 날짜 기준을 확인한다.
// tools/backend-check.sh가 src/index.js를 임시 폴더에 .mjs로 복사한 뒤 이 파일을 돌린다.
// ⚠️ 돈이 걸린 표(purchases·pix_spends 등)를 지우는지도 여기서 막는다 — 기준을 바꾸면 이 파일도 같이 고칠 것.
import lb from "./leaderboard.mjs";
import shop from "./shop.mjs";

function fakeDb(log) {
	return {
		prepare(sql) {
			return { sql, bind(...args) { return { sql, args }; } };
		},
		async batch(stmts) {
			for (const s of stmts) log.push(s);
			return stmts.map(() => ({ meta: { changes: 1 } }));
		},
	};
}
function ctx() {
	const jobs = [];
	return { waitUntil: (p) => jobs.push(p), done: () => Promise.all(jobs) };
}
const fmt = (days) => {
	const d = new Date(Date.now() - days * 86400000);
	return `${d.getUTCFullYear()}${String(d.getUTCMonth() + 1).padStart(2, "0")}${String(d.getUTCDate()).padStart(2, "0")}`;
};
const now = Math.floor(Date.now() / 1000);

const lbLog = [];
const c1 = ctx();
await lb.scheduled({}, { mosaic_leaderboard: fakeDb(lbLog) }, c1);
await c1.done();
const shopLog = [];
const c2 = ctx();
await shop.scheduled({}, { mosaic_shop: fakeDb(shopLog) }, c2);
await c2.done();

let fail = 0;
const ok = (cond, name) => { if (!cond) fail++; console.log((cond ? "PASS " : "FAIL ") + name); };
const find = (log, frag) => log.find((s) => s.sql.includes(frag));

ok(find(lbLog, "DELETE FROM scores")?.args[0] === fmt(8), `scores cutoff = ${fmt(8)} (8 days ago, UTC)`);
ok(Math.abs(find(lbLog, "used_daily_tokens")?.args[0] - (now - 48 * 3600)) <= 2, "used_daily_tokens cutoff = 48h");
const rep = find(lbLog, "FROM reports");
ok(rep && rep.sql.includes("status = 'resolved'") && Math.abs(rep.args[0] - (now - 30 * 86400)) <= 2, "only resolved reports, 30 days");
ok(!lbLog.some((s) => /nickname_locks|linked_devices|player_stats/.test(s.sql)), "leaderboard never touches nickname_locks/linked_devices");

ok(Math.abs(find(shopLog, "used_reward_tokens")?.args[0] - (now - 48 * 3600)) <= 2, "used_reward_tokens cutoff = 48h");
ok(find(shopLog, "daily_rewards")?.args[0] === fmt(3), `daily_rewards cutoff = ${fmt(3)}`);
ok(find(shopLog, "daily_rewards")?.sql.includes("reward_type = 'normal_mode'"), "daily_rewards: normal_mode rows after 3 days");
{
	const d = new Date();
	const prevStart = (() => { const p = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() - 1, 1)); return `${p.getUTCFullYear()}${String(p.getUTCMonth() + 1).padStart(2, "0")}01`; })();
	ok(find(shopLog, "reward_type = 'daily_challenge'")?.args[0] === prevStart, `daily_challenge rows kept from ${prevStart} (last month)`);
}
ok(find(shopLog, "ad_rewards")?.args[0] === fmt(3), `ad_rewards cutoff = ${fmt(3)}`);
ok(!shopLog.some((s) => /purchases|pix_spends|pix_balances|owned_items|ad_removal|linked_devices|registered_uids|monthly_milestones|daily_streaks/.test(s.sql)), "shop never deletes money records");
ok(typeof lb.fetch === "function" && typeof shop.fetch === "function", "fetch handlers still exported");
// 연속 데일리(daily_streaks) 갱신 규칙.
{
	const { nextStreak, countBack, previousMonthStartUtc } = await import("./shop.mjs");
	ok(JSON.stringify(nextStreak(null, "20261005")) === '{"last_date":"20261005","streak":1}', "streak: first daily -> 1");
	ok(nextStreak({ last_date: "20260930", streak: 4 }, "20261001").streak === 5, "streak: next day (across month) -> +1");
	ok(nextStreak({ last_date: "20261003", streak: 4 }, "20261003").streak === 4, "streak: same day -> unchanged");
	ok(nextStreak({ last_date: "20261001", streak: 4 }, "20261003").streak === 1, "streak: missed a day -> 1");
	ok(nextStreak({ last_date: "20261003", streak: 1 }, "20261002") === null, "streak: out-of-order claim -> recount");
	ok(countBack(new Set(["20261001", "20261002", "20261003"]), "20261003") === 3, "streak: recount from rows");
	ok(previousMonthStartUtc(Date.UTC(2026, 0, 15)) === "20251201", "previous month start across year");
	ok(previousMonthStartUtc(Date.UTC(2026, 9, 1)) === "20260901", "previous month start on the 1st");
}
// 월간 보너스: 기준을 넘긴 만큼만, 한 번씩만 준다(PK 충돌 = 이미 받음).
{
	const { grantMonthlyMilestones } = await import("./shop.mjs");
	const granted = new Set();
	let credited = 0;
	let monthCount = 0;
	const db = {
		prepare(sql) {
			const st = { sql, args: [], bind(...a) { st.args = a; return st; }, async first() { return { cnt: monthCount }; } };
			return st;
		},
		async batch(stmts) {
			const key = stmts[0].args.slice(0, 3).join(":");
			if (granted.has(key)) throw new Error("UNIQUE constraint failed");
			granted.add(key);
			credited += stmts[1].args[1];
		},
	};
	const env = { mosaic_shop: db };
	monthCount = 6;
	ok((await grantMonthlyMilestones(env, "u", "20261006")).bonus === 0, "milestone: 6 plays -> no bonus");
	monthCount = 8; // 두 날짜가 동시에 들어와 7을 건너뛰어도
	ok((await grantMonthlyMilestones(env, "u", "20261008")).bonus === 50, "milestone: 8 plays -> 7-play bonus still paid");
	ok((await grantMonthlyMilestones(env, "u", "20261009")).bonus === 0, "milestone: no double grant");
	monthCount = 28;
	ok((await grantMonthlyMilestones(env, "u", "20261028")).bonus === 50 + 100 + 200, "milestone: 28 plays -> remaining three");
	ok(credited === 400 && granted.has("u:202610:7"), "milestone: month key is YYYYMM, total 400");
}
// 서비스 계정 키: JSON에서 복사한 그대로("\n" 글자, 앞뒤 따옴표)여도, 실제 줄바꿈이어도 읽혀야 한다.
{
	const { importPrivateKey } = await import("./shop.mjs");
	const { generateKeyPairSync } = await import("node:crypto");
	const pem = generateKeyPairSync("rsa", { modulusLength: 2048 }).privateKey.export({ type: "pkcs8", format: "pem" });
	const escaped = pem.replace(/\n/g, "\\n");
	for (const [name, v] of [["real newlines", pem], ["literal \\n (copied from JSON)", escaped], ["with quotes", `"${escaped}"`]]) {
		let good = false;
		try { good = !!(await importPrivateKey(v)); } catch (_e) {}
		ok(good, `service account key parses: ${name}`);
	}
}
console.log(`CRON TESTS — failures: ${fail}`);
process.exit(fail ? 1 : 0);
