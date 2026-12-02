#!/usr/bin/env bash
# StudyBridge Portable 헬스체크(읽기 전용) — 컨테이너 상태 + 서비스 간 연결 + 외부 진입점 + 모델 설치 여부.
#   scripts/healthcheck.sh      # 치명 실패가 있으면 종료 코드 1. 모델 미설치는 WARN(학습메이트 AI 답변만 불가)
# 추론·모델 적재를 하지 않는다(ollama list/show 만).
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
load_env
fail=0
ok()   { log "OK   $*"; }
bad()  { warn "FAIL $*"; fail=1; }
soft() { log "WARN $*"; }
cid()  { compose ps -q "$1" 2>/dev/null; }

log "컨테이너 상태"
compose ps -a --format 'table {{.Service}}\t{{.State}}\t{{.Health}}\t{{.Status}}'
while IFS=$'\t' read -r svc state health; do
  [ "$svc" = minio-init ] && { [ "$state" = exited ] && ok "minio-init 완료" || soft "minio-init 상태 $state"; continue; }
  if [ "$state" != running ]; then bad "$svc: $state"; elif [ -n "$health" ] && [ "$health" != healthy ]; then bad "$svc: $health"; fi
done < <(compose ps -a --format '{{.Service}}\t{{.State}}\t{{.Health}}')

s="$(cid spring)"
if [ -n "$s" ]; then
  for h in fastapi-primary ${FASTAPI_SECONDARY_BASE_URL:+fastapi-secondary}; do
    c="$(docker exec "$s" curl -s -o /dev/null -w '%{http_code}' "http://$h:8000/health" || true)"
    [ "$c" = 200 ] && ok "Spring → $h /health" || bad "Spring → $h /health = $c"
  done
  if [ "${SB_MINIO:-0}" = 1 ]; then
    c="$(docker exec "$s" curl -s -o /dev/null -w '%{http_code}' http://minio:9000/minio/health/live || true)"
    [ "$c" = 200 ] && ok "Spring → MinIO(live)" || bad "Spring → MinIO = $c"
  fi
fi
if [ "${SB_LOCALDB:-0}" = 1 ] && [ -n "$(cid postgres)" ]; then
  compose exec -T postgres psql -U "$DB_USER" -d "$DB_NAME" -Atc 'select 1' >/dev/null && ok "PostgreSQL 연결" || bad "PostgreSQL 연결"
fi
[ -n "$(cid redis)" ] && { [ "$(compose exec -T redis redis-cli ping | tr -d '\r')" = PONG ] && ok "Redis PING" || bad "Redis PING"; }

if [ "$SB_MODE" = standalone ]; then
  for pair in "ollama:${OLLAMA_MODEL:-qwen3:14b}" "ollama-vision:${VISION_MODEL:-qwen3-vl:4b-instruct}"; do
    svc="${pair%%:*}"; model="${pair#*:}"; c="$(cid "$svc")"; [ -n "$c" ] || continue
    if docker exec "$c" ollama show "$model" >/dev/null 2>&1; then ok "$svc 모델 설치됨: $model"
    else soft "$svc 모델 없음: $model — 학습메이트 AI 답변 불가. 복원: scripts/restore.sh models <백업> | --pull (MODEL_RESTORE.md)"; fi
  done
fi

code="$(curl -s -o /dev/null -w '%{http_code}' "http://${SB_HTTP_BIND:-127.0.0.1}:${SB_HTTP_PORT:-8088}/api/app/version" || true)"
[ "$code" != 000 ] && [ "$code" -lt 500 ] && ok "웹 → /api ($code)" || bad "웹 http://${SB_HTTP_BIND:-127.0.0.1}:${SB_HTTP_PORT:-8088}/api = $code"
if [ "${SB_TLS:-0}" = 1 ]; then
  url="https://${SB_PUBLIC_HOST}:${SB_HTTPS_PORT:-8443}"
  code="$("$(sb_python)" -I -c "import ssl,sys,urllib.request,urllib.error
ctx=ssl.create_default_context(cafile=sys.argv[2])
try: print(urllib.request.urlopen(sys.argv[1]+'/api/app/version',context=ctx,timeout=10).status)
except urllib.error.HTTPError as e: print(e.code)
except Exception as e: print('ERR', type(e).__name__)" "$url" "$( (command -v cygpath >/dev/null && cygpath -w "$PORTABLE_DIR/tls/ca.crt") || echo "$PORTABLE_DIR/tls/ca.crt")" 2>/dev/null || echo ERR)"
  case "$code" in 2*|3*|4*) ok "HTTPS 공개 주소 $url (TLS 검증, $code)";; *) bad "HTTPS $url = $code (방화벽·SB_HTTPS_BIND·인증서 SAN 확인)";; esac
fi
[ "$fail" = 0 ] && log "헬스체크 통과" || warn "헬스체크 실패 항목 있음 — RECOVERY.md 참고"
exit "$fail"
