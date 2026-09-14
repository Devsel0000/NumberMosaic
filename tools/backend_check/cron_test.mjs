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
ok(find(shopLog, "ad_rewards")?.args[0] === fmt(3), `ad_rewards cutoff = ${fmt(3)}`);
ok(!shopLog.some((s) => /purchases|pix_spends|pix_balances|owned_items|ad_removal|linked_devices|registered_uids/.test(s.sql)), "shop never deletes money records");
ok(typeof lb.fetch === "function" && typeof shop.fetch === "function", "fetch handlers still exported");
console.log(`CRON TESTS — failures: ${fail}`);
process.exit(fail ? 1 : 0);
