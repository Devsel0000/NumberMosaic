#!/usr/bin/env bash
# 서버(Cloudflare Workers) 코드 검사: 문법 검사 + 보관 기간 정리 cron 테스트 + 클라이언트/서버 가격 일치.
# 실제 D1이나 배포된 서버는 건드리지 않는다(가짜 DB로 호출).
#
# 사용법:  bash tools/backend-check.sh     (Node 18 이상 필요)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if ! command -v node >/dev/null; then
	echo "node를 찾지 못했다. Node 18 이상을 설치할 것." >&2
	exit 2
fi

WORK="${TMPDIR:-${TEMP:-/tmp}}/mosaic-backend-check"
rm -rf "$WORK"
mkdir -p "$WORK"
# 워커 코드는 ES 모듈(export default)인데 package.json에 "type": "module"이 없어서,
# .js 그대로는 node가 CommonJS로 읽는다. 복사본을 .mjs로 둔다.
cp "$ROOT/backend/leaderboard/src/index.js" "$WORK/leaderboard.mjs"
cp "$ROOT/backend/shop/src/index.js" "$WORK/shop.mjs"
cp "$ROOT/tools/backend_check/cron_test.mjs" "$WORK/"
cp "$ROOT/tools/backend_check/price_parity_test.mjs" "$WORK/"
cp "$ROOT/scripts/ui/customize_presets.gd" "$ROOT/scripts/ui/shop.gd" "$ROOT/scripts/ui/daily.gd" "$WORK/"

status=0
echo "== syntax"
for w in leaderboard shop; do
	if node --check "$WORK/$w.mjs"; then echo "$w: OK"; else status=1; fi
done
echo "== cron retention test"
(cd "$WORK" && node cron_test.mjs) || status=1
echo "== price parity (client vs server)"
(cd "$WORK" && node price_parity_test.mjs) || status=1

[ $status -eq 0 ] && echo "== ALL OK" || echo "== FAILED"
exit $status
