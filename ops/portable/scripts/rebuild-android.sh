#!/usr/bin/env bash
# 현재 서버 주소(.env SB_PUBLIC_HOST·SB_HTTPS_PORT)와 사설 CA(tls/ca.crt)로 Android Portable APK 를 다시 만든다.
#   scripts/rebuild-android.sh [--source <Android 소스 경로>] [--profile portable|development|production]
# Android 소스 경로는 --source → .env SB_ANDROID_SOURCE → 패키지의 ../../android-source 순서로 찾는다.
# 필요: Node 22+, JDK 21, Android SDK(platform 36), (Windows) Git Bash. 결과: dist/android/*.apk + build-info.json + SHA256SUMS
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
src=""; profile=portable
while [ $# -gt 0 ]; do
  case "$1" in --source) src="$2"; shift 2 ;; --profile) profile="$2"; shift 2 ;; -h|--help) sed -n '2,6p' "$0"; exit 0 ;; *) die "알 수 없는 인자: $1" ;; esac
done
[ -n "$src" ] || src="$(env_get SB_ANDROID_SOURCE)"
[ -n "$src" ] || src="$PORTABLE_DIR/../../../android-source"   # 패키지 구조: <패키지>/studybridge/ops/portable → <패키지>/android-source
[ -f "$src/capacitor.config.json" ] || die "Android 소스를 찾지 못했다($src). --source <경로> 로 지정하거나 .env 에 SB_ANDROID_SOURCE=<경로>. 소스는 패키지 source/ 의 git bundle 에서 꺼낸다(INSTALL 참고)"
host="$(env_get SB_PUBLIC_HOST)"
[ -n "$host" ] || die ".env 의 SB_PUBLIC_HOST 가 비어 있다 — scripts/server-host.sh set auto 먼저"
[ -f "$PORTABLE_DIR/tls/ca.crt" ] || [ "$profile" = production ] || die "tls/ca.crt 가 없다 — scripts/tls-init.sh 먼저"
log "APK 빌드: 프로파일=$profile, 서버=https://$host:$(env_get SB_HTTPS_PORT)"
"$PORTABLE_DIR/android/build-apk.sh" --source "$src" --profile "$profile"
log "설치: USB 디버깅 기기/에뮬레이터 → adb install -r <위 APK>. 기기에서 'StudyBridge Portable' 실행."
