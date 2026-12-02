#!/usr/bin/env bash
# StudyBridge Portable 시작(멱등) — 사전 점검 → (필요 시) TLS 인증서 → up --wait → 헬스체크 → 접속 주소 출력.
#   scripts/start.sh            # .env 구성 그대로 시작
#   SB_OFFLINE=1 scripts/start.sh   # 외부 레지스트리 없이(scripts/images.sh load 로 복원한 이미지만, pull 금지)
# 데이터는 named volume 에 남는다. 재실행해도 DB·파일·모델 볼륨을 초기화하지 않는다.
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
load_env
refuse_on_production "start"

ok=1
check() { if eval "$2"; then log "OK   $1"; else warn "FAIL $1 — $3"; ok=0; fi; }
port_in_use() { # port_in_use <port> — 다른 프로세스가 LISTEN 중인지(이 프로젝트 컨테이너가 쓰는 경우 제외)
  local p="$1"
  if docker ps --filter "label=com.docker.compose.project=${COMPOSE_PROJECT_NAME:-studybridge-portable}" --format '{{.Ports}}' | grep -q ":$p->"; then return 1; fi
  if command -v ss >/dev/null 2>&1; then ss -ltnH 2>/dev/null | awk '{print $4}' | grep -qE "[:.]$p\$"
  else netstat -an 2>/dev/null | grep -iE 'listen' | awk '{print $2}' | grep -qE "[:.]$p\$"; fi
}

check "Docker 데몬" "docker info >/dev/null 2>&1" "Docker Desktop/Engine 실행"
check "Docker Compose v2" "docker compose version >/dev/null 2>&1" "Compose v2 설치"
for k in JWT_SECRET AI_SERVER_API_KEY DB_PASSWORD; do
  v="$(env_get "$k")"; check ".env $k" "[ -n \"$v\" ] && [ \"${v#change-me}\" = \"$v\" ]" "비어 있거나 change-me — install 이 생성"
done
if [ "${SB_MINIO:-0}" = 1 ]; then
  for k in MINIO_ROOT_USER MINIO_ROOT_PASSWORD AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY SB_PUBLIC_HOST; do
    check ".env $k" "[ -n \"$(env_get "$k")\" ]" "MinIO 모드 필수 값"
  done
fi
check "포트 ${SB_HTTP_PORT:-8088}(웹, ${SB_HTTP_BIND:-127.0.0.1})" "! port_in_use ${SB_HTTP_PORT:-8088}" "다른 프로그램이 사용 중 — .env SB_HTTP_PORT 변경"
if [ "${SB_TLS:-0}" = 1 ]; then
  check "포트 ${SB_HTTPS_PORT:-8443}(HTTPS, ${SB_HTTPS_BIND:-127.0.0.1})" "! port_in_use ${SB_HTTPS_PORT:-8443}" "다른 프로그램이 사용 중 — .env SB_HTTPS_PORT 변경"
  [ -s "$PORTABLE_DIR/tls/server.crt" ] || "$PORTABLE_DIR/scripts/tls-init.sh"
  check "TLS 인증서(SAN 에 SB_PUBLIC_HOST)" "\"$PORTABLE_DIR/scripts/tls-init.sh\" >/dev/null 2>&1" "scripts/tls-init.sh 출력 확인"
fi
if [ "${SB_OFFLINE:-0}" = 1 ]; then
  missing="$(compose config --images | while read -r i; do docker image inspect "$i" >/dev/null 2>&1 || echo "$i"; done)"
  check "오프라인 이미지 전부 로컬에 있음" "[ -z \"$missing\" ]" "scripts/images.sh load 먼저 — 없는 이미지: $(echo "$missing" | tr '\n' ' ')"
fi
avail_gb="$(df -Pk "$PORTABLE_DIR" | awk 'NR==2{print int($4/1024/1024)}')"
check "디스크 여유 ≥ 20GB(현재 ${avail_gb}GB)" "[ \"$avail_gb\" -ge 20 ]" "모델(~13GB)·이미지(~9GB)·데이터 공간 확보"
[ "$ok" = 1 ] || die "사전 점검 실패 — 위 FAIL 항목 해결 후 다시 실행(데이터는 변경하지 않았다)"

log "컨테이너 시작(up -d --wait)"
compose up -d --wait --wait-timeout "${SB_WAIT_TIMEOUT:-900}" || { warn "일부 서비스가 healthy 가 아니다"; "$PORTABLE_DIR/scripts/healthcheck.sh" || true; exit 1; }
"$PORTABLE_DIR/scripts/healthcheck.sh" || warn "헬스체크 경고 — 위 내용 확인"
log "웹(이 PC): http://${SB_HTTP_BIND:-127.0.0.1}:${SB_HTTP_PORT:-8088}/"
if [ "${SB_TLS:-0}" = 1 ]; then
  log "웹·Android 공용 HTTPS: https://${SB_PUBLIC_HOST}:${SB_HTTPS_PORT:-8443}/  (Android APK: android/build-apk.sh --profile portable)"
fi
