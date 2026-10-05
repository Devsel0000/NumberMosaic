#!/usr/bin/env bash
# Play 업로드용 서명 AAB를 만든다(Git Bash). 결과: 저장소 루트의 dailymosaic.aab(.gitignore 대상).
#
# ⚠️ godot-check.sh와 같은 이유로 임시 복사본에서 내보낸다 — 저장소에 대고 Godot을 돌리면
# project.godot·.godot/ 캐시가 바뀐다.
#
# 서명 키는 환경 변수로만 받는다(export_presets.cfg에 비밀번호를 넣지 말 것 — .gitignore 주석):
#   GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD
# 비어 있으면 C:/Users/<사용자>/keystores/dailymosaic-upload-PASSWORD.txt에서 읽는다.
#
# ⚠️ Play에 다시 올릴 땐 export_presets.cfg의 version/code를 **두 프리셋 모두** 1 올릴 것.
#    같은 version/code로는 업로드가 거절된다.
#
# 사용법:  bash tools/export-aab.sh            (GODOT=경로 로 Godot 지정 가능)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -z "${GODOT:-}" ]; then
	GODOT="$(ls "$LOCALAPPDATA"/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_*/Godot_v*_console.exe 2>/dev/null | sort | tail -1 || true)"
fi
[ -x "${GODOT:-}" ] || { echo "Godot 콘솔 실행 파일을 찾지 못했다. GODOT=경로 로 지정할 것." >&2; exit 2; }

KEYFILE="${USERPROFILE:-$HOME}/keystores/dailymosaic-upload-PASSWORD.txt"
if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ] && [ -f "$KEYFILE" ]; then
	export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(sed -n 's/^keystore: //p' "$KEYFILE" | tr -d '\r')"
	export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$(sed -n 's/^alias: //p' "$KEYFILE" | tr -d '\r')"
	export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(sed -n 's/^password: //p' "$KEYFILE" | tr -d '\r')"
fi
[ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ] || { echo "릴리스 키스토어 정보가 없다(위 주석 참고)." >&2; exit 2; }

WORK="${TMPDIR:-${TEMP:-/tmp}}/mosaic-export"
rm -rf "$WORK"
mkdir -p "$WORK"
# android/build(Gradle 템플릿)는 필요하다. 빌드 산출물·백엔드·도구는 뺀다.
(cd "$ROOT" && tar --exclude=./.git --exclude=./backend --exclude=./tools --exclude='./*.apk' --exclude='./*.aab' \
	--exclude='./*.idsig' --exclude=./android/build/build --exclude=./android/.gradle --exclude=./assets/themes/_source \
	--exclude=./assets/sounds/raw -cf - .) | (cd "$WORK" && tar -xf -)

echo "== Godot: $("$GODOT" --version 2>/dev/null | tail -1)"
echo "== import"
"$GODOT" --headless --path "$WORK" --import >/dev/null 2>&1 || true
echo "== export (Android AAB) — Gradle 빌드라 몇 분 걸린다(로그: $WORK/export.log)"
# Gradle 데몬을 띄우지 않는다. 데몬이 남으면 Godot이 내보내기를 끝내고도 종료하지 않아 스크립트가
# 영원히 기다렸다(2026-10-06 첫 빌드 — AAB는 2분 만에 나왔는데 15분 넘게 안 끝났다).
# 출력은 파이프가 아니라 파일로 받는다 — 파이프를 데몬이 물고 있으면 같은 이유로 안 끝난다.
GRADLE_OPTS="${GRADLE_OPTS:-} -Dorg.gradle.daemon=false" 	"$GODOT" --headless --path "$WORK" --export-release "Android AAB" "$WORK/dailymosaic.aab" >"$WORK/export.log" 2>&1 || true
grep -E "ERROR|FAILED|BUILD" "$WORK/export.log" | tail -15 || true

[ -s "$WORK/dailymosaic.aab" ] || { echo "== FAILED: AAB가 만들어지지 않았다" >&2; exit 1; }
cp "$WORK/dailymosaic.aab" "$ROOT/dailymosaic.aab"
echo "== OK: $ROOT/dailymosaic.aab ($(du -h "$ROOT/dailymosaic.aab" | cut -f1))"
