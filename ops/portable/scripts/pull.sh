#!/usr/bin/env bash
# 새 서버에서 이미지 pull + digest 고정 검증.
#   scripts/pull.sh                         # .env 의 SB_*_TAG 로 pull
#   scripts/pull.sh --expect state/pushed.tsv  # push 기록의 digest 와 일치하는지 확인(불일치 시 실패)
# private 저장소이므로 사전에 (격리 DOCKER_CONFIG 로) docker login 이 되어 있어야 한다 — 이 스크립트는 로그인하지 않는다.
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
load_env
assert_namespace

EXPECT=""
[ "${1:-}" = --expect ] && EXPECT="${2:?push 기록 파일}"

compose pull
for n in backend frontend $( [ "$SB_MODE" = standalone ] && echo fastapi ); do
  ref="$(image_ref "$n")"
  got="$(docker image inspect "$ref" --format '{{range .RepoDigests}}{{println .}}{{end}}' | grep "/studybridge-$n@" | head -1)"
  log "$ref → ${got:-<digest 없음>}"
  if [ -n "$EXPECT" ]; then
    want="$(awk -F'\t' -v r="$ref" '$3==r{d=$4} END{print d}' "$EXPECT")"
    [ -n "$want" ] || die "$ref: 기록에 없음"
    [ "$got" = "$want" ] || die "$ref: digest 불일치 (got=$got want=$want)"
  fi
done
log "pull 완료. 기동: docker compose ... up -d (또는 scripts/install.sh --mode $SB_MODE)"
