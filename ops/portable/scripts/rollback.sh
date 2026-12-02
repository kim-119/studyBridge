#!/usr/bin/env bash
# 이미지 태그 롤백 — 볼륨/데이터는 건드리지 않는다(down -v 없음).
#   scripts/rollback.sh <service: backend|frontend|fastapi> <이전 태그>
#   scripts/rollback.sh --list            # .env 백업들과 push 기록에서 이전 태그 목록
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
load_env
refuse_on_production "rollback"

if [ "${1:-}" = --list ]; then
  ls -1t "$ENV_FILE".bak.* 2>/dev/null | head -10 | while read -r f; do
    printf '%s  %s\n' "$f" "$(grep -E '^SB_(BACKEND|FRONTEND|FASTAPI)_TAG=' "$f" | tr '\n' ' ')"
  done
  [ -f "$STATE_DIR/pushed.tsv" ] && cut -f1-3 "$STATE_DIR/pushed.tsv" | tail -20
  exit 0
fi

svc="${1:?backend|frontend|fastapi}"; tag="${2:?이전 태그}"
case "$svc" in
  backend) key=SB_BACKEND_TAG; csvc=spring ;;
  frontend) key=SB_FRONTEND_TAG; csvc=frontend ;;
  fastapi) key=SB_FASTAPI_TAG; csvc="fastapi-primary $( [ "$SB_SECONDARY" = 1 ] && echo fastapi-secondary )" ;;
  *) die "서비스: backend|frontend|fastapi" ;;
esac
ref="$(image_ref "$svc" "$tag")"
docker image inspect "$ref" >/dev/null 2>&1 || docker pull "$ref" || die "이미지 없음: $ref"
prev="$(grep -E "^${key}=" "$ENV_FILE" | cut -d= -f2-)"
set_env_kv "$key" "$tag"
load_env
log "$svc: $prev → $tag"
# shellcheck disable=SC2086
compose up -d --no-deps $csvc
"$(dirname "$0")/verify.sh" health || { warn "health 실패 — 되돌리려면: scripts/rollback.sh $svc $prev"; exit 1; }
