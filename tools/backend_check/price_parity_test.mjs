// 클라이언트 표시 가격(GDScript)과 서버 가격표(index.js)가 어긋나면 실패한다.
// CLAUDE.md: "가격을 바꾸면 양쪽을 반드시 같이 고친다" — 사람 기억 대신 여기서 막는다.
// backend-check.sh가 두 소스를 임시 폴더에 복사한 뒤 돌린다.
import { readFileSync } from "node:fs";

const shopSrc = readFileSync("shop.mjs", "utf8");
const presets = readFileSync("customize_presets.gd", "utf8");
const shopUi = readFileSync("shop.gd", "utf8");
const dailyUi = readFileSync("daily.gd", "utf8");

let fail = 0;
const ok = (cond, name) => { if (!cond) fail++; console.log((cond ? "PASS " : "FAIL ") + name); };

const table = (src, name) => {
	const start = src.indexOf(`const ${name} = {`);
	const end = src.indexOf("};", start);
	if (start < 0 || end < 0) throw new Error(`${name} 표를 못 찾음`);
	const out = {};
	for (const [, k, v] of src.slice(start, end).matchAll(/^\s*([a-z0-9_]+):\s*(\d+)/gm)) out[k] = Number(v);
	return out;
};
// 프리셋 줄: {"id": "x", ... "price": N
const clientPrices = {};
for (const [, id, price] of presets.matchAll(/"id":\s*"([a-z0-9_]+)"[^\n]*?"price":\s*(\d+)/g)) clientPrices[id] = Number(price);

const server = { ...table(shopSrc, "PIX_ITEM_PRICES"), ...table(shopSrc, "HINT_PRICES") };
for (const [id, price] of Object.entries(server)) {
	ok(clientPrices[id] === price, `price ${id}: server ${price} == client ${clientPrices[id]}`);
}
for (const id of Object.keys(clientPrices)) ok(id in server, `client item ${id} has a server price`);

// 픽 충전 상품: "400 픽" 표시량 == 서버 지급량
const amounts = table(shopSrc, "PIX_AMOUNTS");
for (const [, amt, sku] of shopUi.matchAll(/"amount":\s*"([\d,]+) 픽"[^\n]*?"sku":\s*"([a-z0-9_]+)"/g)) {
	ok(amounts[sku] === Number(amt.replace(/,/g, "")), `pix pack ${sku}: shown ${amt} == server ${amounts[sku]}`);
}
// 월간 데일리 보너스: 데일리 화면 표시액 == 서버 지급액
const serverMilestones = table(shopSrc, "MONTHLY_MILESTONE_PIX");
const clientMilestones = {};
{
	const start = dailyUi.indexOf("const MONTHLY_MILESTONE_PIX := {");
	const end = dailyUi.indexOf("}", start);
	for (const [, k, v] of dailyUi.slice(start, end).matchAll(/^\s*(\d+):\s*(\d+)/gm)) clientMilestones[k] = Number(v);
}
ok(Object.keys(serverMilestones).length > 0, "server has MONTHLY_MILESTONE_PIX");
ok(JSON.stringify(serverMilestones) === JSON.stringify(clientMilestones), `monthly milestones: server ${JSON.stringify(serverMilestones)} == client ${JSON.stringify(clientMilestones)}`);
// 광고 제거 기간: 상점 문구("N일간 전면광고가 뜨지 않아요") == 서버 연장 일수
{
	const server = Number((shopSrc.match(/const AD_REMOVAL_DAYS = (\d+);/) || [])[1]);
	const client = Number((shopUi.match(/const AD_REMOVAL_DAYS := (\d+)/) || [])[1]);
	ok(server > 0 && server === client, `ad removal days: server ${server} == client ${client}`);
}
console.log(`PRICE PARITY — failures: ${fail}`);
process.exit(fail ? 1 : 0);
