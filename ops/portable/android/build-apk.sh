#!/usr/bin/env bash
# StudyBridge Android APK 빌드 — 프로파일(production|portable|development)별 API 주소·서버 CA 신뢰.
#   ops/portable/android/build-apk.sh --source <Android 소스 체크아웃> [--profile portable] [--api-base-url URL] [--ca PEM] [--hosts h1,h2]
#   --source : kim-119/studyBridge 의 feature/android-portable(= main + portable 빌드 타입) 체크아웃 경로
# 순서: (필요 시) npm ci → 모바일 번들(VITE_API_BASE_URL — 기존 환경변수 체계) → 번들 가드 → cap sync android
#       → Gradle(assemblePortable | assembleDebug) → dist/android 로 복사 + SHA-256 + build-info.json
# 운영 릴리스 서명·key.properties 는 건드리지 않는다(Portable/Development = 디버그 서명).
set -euo pipefail
. "$(dirname "$0")/../scripts/lib/common.sh"

profile=portable; src=""; api_override=""; ca_override=""; hosts_override=""; skip_install=0
while [ $# -gt 0 ]; do
  case "$1" in
    --source) src="$2"; shift 2 ;;
    --profile) profile="$2"; shift 2 ;;
    --api-base-url) api_override="$2"; shift 2 ;;
    --ca) ca_override="$2"; shift 2 ;;
    --hosts) hosts_override="$2"; shift 2 ;;
    --skip-install) skip_install=1; shift ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) die "알 수 없는 인자: $1" ;;
  esac
done
[ -n "$src" ] || die "--source <Android 소스 경로> 필요"
src="$(cd "$src" && pwd)"
prof_file="$PORTABLE_DIR/android/profiles/$profile.env"
[ -f "$prof_file" ] || die "프로파일 없음: $profile (production|portable|development)"

# .env(SB_PUBLIC_HOST·SB_HTTPS_PORT) → 프로파일 순으로 읽는다(프로파일 값이 ${...} 로 .env 를 참조)
if [ -f "$ENV_FILE" ]; then
  SB_PUBLIC_HOST="$(env_get SB_PUBLIC_HOST)"; SB_HTTPS_PORT="$(env_get SB_HTTPS_PORT)"
fi
SB_PUBLIC_HOST="${SB_PUBLIC_HOST:-}"; SB_HTTPS_PORT="${SB_HTTPS_PORT:-8443}"
# shellcheck disable=SC1090
. "$prof_file"
API="${api_override:-$SB_ANDROID_API_BASE_URL}"
CA="${ca_override:-$SB_ANDROID_CA_CERT}"
HOSTS="${hosts_override:-$SB_ANDROID_TRUST_HOSTS}"
TASK="$SB_ANDROID_GRADLE_TASK"; APK_REL="$SB_ANDROID_APK"

case "$API" in https://?*) ;; *) die "API 주소는 https:// 여야 한다(현재: '$API') — Android WebView 오리진이 https://localhost 라 평문/상대경로는 막힌다" ;; esac
case "$API" in *://:*|*://) die "API 주소에 호스트가 없다 — .env 의 SB_PUBLIC_HOST 확인" ;; esac
if [ "$profile" != production ]; then
  grep -q "assemblePortable\|portable {" "$src/android/app/build.gradle" || die "소스에 portable 빌드 타입이 없다(feature/android-portable 브랜치인지 확인)"
  if [ -n "$CA" ]; then [ -f "$CA" ] || die "CA 인증서 없음: $CA (scripts/tls-init.sh 먼저)"; fi
fi

# ── 도구 점검 ──
require_cmd node; require_cmd npm; require_cmd java
node_major="$(node -p 'process.versions.node.split(".")[0]')"; [ "$node_major" -ge 22 ] || die "Node 22 이상 필요(Capacitor CLI 8) — 현재 $(node --version)"
java -version 2>&1 | head -1 | grep -qE '"(2[1-9]|[3-9][0-9])' || die "JDK 21 이상 필요 — $(java -version 2>&1 | head -1)"
if [ -z "${ANDROID_HOME:-}" ]; then
  for d in "${LOCALAPPDATA:-}/Android/Sdk" "$HOME/Android/Sdk" "$HOME/Library/Android/sdk"; do [ -d "$d" ] && { export ANDROID_HOME="$d"; break; }; done
fi
[ -n "${ANDROID_HOME:-}" ] && [ -d "$ANDROID_HOME/platforms" ] || die "Android SDK 없음 — ANDROID_HOME 지정(Android Studio SDK Manager: platform 36, build-tools)"
if command -v cygpath >/dev/null 2>&1; then export ANDROID_HOME="$(cygpath -w "$ANDROID_HOME")"; fi

log "프로파일=$profile API=$API task=$TASK trustHosts=${HOSTS:-<시스템 CA 만>} CA=${CA:-<없음>}"
cd "$src"
if [ "$skip_install" = 0 ]; then
  [ -d node_modules ] || npm ci --no-audit --no-fund
  [ -d frontend/node_modules ] || npm --prefix frontend ci --no-audit --no-fund
fi

# ── 1) 모바일 웹 번들(기존 VITE_API_BASE_URL 체계) ──
VITE_API_BASE_URL="$API" npm run build:mobile
bundle_hits="$(grep -l -F "$API" frontend/dist-mobile/assets/*.js | wc -l)"
[ "$bundle_hits" -ge 1 ] || die "번들에 API 주소($API)가 들어가지 않았다"
if [ "$profile" != production ] && grep -q -F '"https://studybridge.co.kr"' frontend/dist-mobile/assets/*.js; then
  die "Portable 번들에 운영 API 기본값(https://studybridge.co.kr)이 남아 있다"
fi
# 저장소의 기존 CI 번들 가드(앱 엔트리에 절대 API URL 포함·대형 라이브러리 지연 로드)를 같은 URL 로 재사용
if [ -f .github/scripts/mobile-bundle-guard.sh ]; then
  MOBILE_API_BASE_URL="$API" bash .github/scripts/mobile-bundle-guard.sh
fi

# ── 2) Capacitor 동기화 ──
npx cap sync android

# ── 3) Gradle ──
cd android
gradle_args=(--no-daemon "$TASK")
if [ "$profile" != production ]; then
  gradle_args+=("-PstudybridgePortableHost=$HOSTS")
  if [ -n "$CA" ]; then
    ca_path="$CA"; command -v cygpath >/dev/null 2>&1 && ca_path="$(cygpath -w "$CA")"
    gradle_args+=("-PstudybridgePortableCaCert=$ca_path")
  fi
fi
# 소스 트리는 수정하지 않는다(gradlew 줄바꿈 변경 금지): Windows 는 gradlew.bat, 그 외는 gradlew
if command -v cygpath >/dev/null 2>&1; then
  # Git Bash 경로 변환이 //c → /c 로 바꿔야 cmd 가 명령을 실행한다(MSYS_NO_PATHCONV 를 켜면 cmd 가 대화형으로 빠져 아무것도 빌드하지 않는다)
  # 절대 경로로 호출(NoDefaultCurrentDirectoryInExePath 환경에서는 cmd 가 현재 폴더의 .bat 을 찾지 않는다)
  cmd //c "$(cygpath -w "$PWD")\gradlew.bat" "${gradle_args[@]}" || die "Gradle 빌드 실패(gradlew.bat)"
else
  sh ./gradlew "${gradle_args[@]}" || die "Gradle 빌드 실패"
fi
[ -f "$APK_REL" ] || die "APK 가 없다: $APK_REL"
# 오래된 산출물을 새 빌드로 착각하지 않도록 APK 내용(웹 번들의 API 주소, NSC 신뢰 호스트)을 직접 확인한다(Gradle up-to-date 는 정상)
unzip -p "$APK_REL" 'assets/public/assets/app-*.js' | grep -c -F "$API" >/dev/null || die "APK 웹 번들에 API 주소($API)가 없다"
if [ "$profile" != production ] && [ -n "$CA" ]; then
  first_host="${HOSTS%%,*}"
  unzip -p "$APK_REL" res/xml/network_security_config.xml | grep -a -c -F "$first_host" >/dev/null || die "APK NSC 에 신뢰 호스트($first_host)가 없다"
fi

# ── 4) 산출물 정리 ──
out="$PORTABLE_DIR/dist/android"; mkdir -p "$out"
commit="$(git -C "$src" rev-parse --short HEAD 2>/dev/null || echo unknown)"
dirty="$(git -C "$src" status --porcelain -- . ':!android/app/capacitor.build.gradle' ':!android/capacitor.settings.gradle' 2>/dev/null | wc -l | tr -d ' ')"  # cap sync 가 다시 쓰는 생성 파일(줄바꿈만 다름) 제외
name="StudyBridge-${profile}-${commit}$([ "$dirty" != 0 ] && echo "-dirty" || true).apk"
cp "$APK_REL" "$out/$name"
sha="$(sha256sum "$out/$name" | cut -d' ' -f1)"
ca_fp=""; [ -n "$CA" ] && [ -f "$CA" ] && ca_fp="$(openssl x509 -in "$CA" -noout -fingerprint -sha256 2>/dev/null | cut -d= -f2 || true)"
cat > "$out/${name%.apk}.build-info.json" <<JSON
{
  "profile": "$profile",
  "apk": "$name",
  "sha256": "$sha",
  "apiBaseUrl": "$API",
  "trustHosts": "$HOSTS",
  "caSha256Fingerprint": "$ca_fp",
  "gradleTask": "$TASK",
  "sourceCommit": "$commit",
  "sourceDirtyFiles": $dirty,
  "builtAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "signing": "$([ "$profile" = production ] && echo debug || echo debug-portable)"
}
JSON
printf '%s  %s\n' "$sha" "$name" >> "$out/SHA256SUMS"
log "APK: $out/$name"
log "SHA-256: $sha"
log "설치: adb install -r \"$out/$name\"  (applicationId $([ "$profile" = production ] && echo kr.co.studybridge.app || echo kr.co.studybridge.app.portable))"
