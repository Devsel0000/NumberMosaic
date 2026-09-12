#!/usr/bin/env bash
# Godot 헤드리스로 스크립트 컴파일 검사 + 퍼즐 테스트를 돌린다.
#
# ⚠️ 저장소에서 직접 돌리지 않고 임시 복사본에서 돌린다. 이 프로젝트는 Godot 4.6.1인데
# 다른 버전(예: 4.7)으로 열면 project.godot의 config/features가 그 버전으로 다시
# 써진다. 복사본이면 저장소는 한 글자도 안 바뀐다.
#
# 사용법:  bash tools/godot-check.sh            (Git Bash)
#          GODOT=/path/to/Godot_console.exe bash tools/godot-check.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -z "${GODOT:-}" ]; then
	GODOT="$(ls "$LOCALAPPDATA"/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_*/Godot_v*_console.exe 2>/dev/null | sort | tail -1 || true)"
fi
if [ -z "${GODOT:-}" ] || [ ! -x "$GODOT" ]; then
	echo "Godot 콘솔 실행 파일을 찾지 못했다. GODOT=경로 로 지정할 것." >&2
	exit 2
fi

WORK="${TMPDIR:-${TEMP:-/tmp}}/mosaic-godot-check"
rm -rf "$WORK"
mkdir -p "$WORK"
# .godot(임포트 캐시)는 같이 복사해야 첫 임포트가 빠르다. android/·backend/·APK는 필요 없다.
(cd "$ROOT" && tar --exclude=./.git --exclude=./android --exclude=./backend --exclude='./*.apk' --exclude='./*.idsig' --exclude=./tools -cf - .) | (cd "$WORK" && tar -xf -)
mkdir -p "$WORK/_check"
cp "$ROOT"/tools/godot_check/* "$WORK/_check/"

echo "== Godot: $("$GODOT" --version 2>/dev/null | tail -1)"
echo "== import"
"$GODOT" --headless --path "$WORK" --import >/dev/null 2>&1 || true

status=0
run() {
	# $1 = 제목, 나머지 = godot 인자. 요약 줄("failures: 0")이 없으면 실패로 본다 —
	# 스크립트가 컴파일조차 안 되면 요약 줄 자체가 안 찍히기 때문.
	local title="$1"; shift
	echo "== $title"
	local out
	out="$("$GODOT" --headless --path "$WORK" "$@" 2>&1 || true)"
	echo "$out" | grep -E "^PASS|^FAIL|^INFO|^CHECKED|^TESTS|Parse Error|Compile Error|SCRIPT ERROR" || true
	echo "$out" | grep -qE "failures: 0$" || status=1
}
run "compile all scripts" -s res://_check/check_all.gd
run "puzzle tests" -s res://_check/puzzle_tests.gd
run "generation thread test" res://_check/generation_thread_test.tscn

[ $status -eq 0 ] && echo "== ALL OK" || echo "== FAILED"
exit $status
