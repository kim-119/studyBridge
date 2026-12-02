#!/usr/bin/env bash
# HTTPS 인증서 준비(멱등) — .env 의 SB_PUBLIC_HOST 로 사설 CA·서버 인증서를 ./tls 에 만든다.
#   scripts/tls-init.sh            # 없으면 생성, 있으면 SAN/만료 점검 후 필요할 때만 서버 인증서 재발급
#   SB_TLS_FORCE_SERVER=1 scripts/tls-init.sh   # 서버 인증서 강제 재발급(CA 는 유지)
# openssl 은 호스트에 없어도 된다 — 패키지에 포함된 백엔드 이미지의 openssl 을 쓴다(오프라인 동작).
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
ENV_FILE="$PORTABLE_DIR/.env"
[ -f "$ENV_FILE" ] || die ".env 가 없다(scripts/install.sh 먼저)"
host="$(env_get SB_PUBLIC_HOST "$ENV_FILE")"; [ -n "$host" ] || die ".env 의 SB_PUBLIC_HOST 가 비어 있다(웹·Android 가 접속할 서버 IP/도메인)"
img="$(env_get SB_REGISTRY_NAMESPACE "$ENV_FILE")/studybridge-backend:$(env_get SB_BACKEND_TAG "$ENV_FILE")"
docker image inspect "$img" >/dev/null 2>&1 || die "openssl 실행용 이미지 $img 가 없다(scripts/images.sh load 먼저)"
mkdir -p "$PORTABLE_DIR/tls"
tls_dir="$PORTABLE_DIR/tls"; script_dir="$PORTABLE_DIR/scripts/tls"
if command -v cygpath >/dev/null 2>&1; then tls_dir="$(cygpath -w "$tls_dir")"; script_dir="$(cygpath -w "$script_dir")"; export MSYS_NO_PATHCONV=1; fi
user_args=(); [ "$(uname -s)" = Linux ] && user_args=(--user "$(id -u):$(id -g)")
docker run --rm "${user_args[@]}" --network none --entrypoint sh \
  -e SB_PUBLIC_HOST="$host" -e SB_TLS_EXTRA_SANS="$(env_get SB_TLS_EXTRA_SANS "$ENV_FILE")" -e SB_TLS_FORCE_SERVER="${SB_TLS_FORCE_SERVER:-0}" \
  -v "$tls_dir:/tls" -v "$script_dir:/sb:ro" "$img" /sb/gen-certs.sh
log "Android 앱·브라우저가 신뢰할 CA: $PORTABLE_DIR/tls/ca.crt (개인키 ca.key/server.key 는 배포 금지)"
