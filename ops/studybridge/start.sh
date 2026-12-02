#!/usr/bin/env bash
# StudyBridge 시작(설치 후).   ./start.sh [--media]   (--media: 그룹스터디 화상 openvidu·coturn, Linux + 공인 IP 서버 전용)
. "$(dirname "$0")/scripts/lib/common.sh"
check_docker
[ -f "$SB_ENV" ] || die ".env 가 없다 — 먼저 ./install.sh"
[ -f "$SB_ROOT/tls/server.crt" ] || die "tls/server.crt 가 없다 — 먼저 ./install.sh"
while IFS=$'\t' read -r key ref src id tar tag; do [ "$(image_id "$ref")" = "$id" ] || die "이미지 없음/불일치: $ref — ./install.sh 로 준비"; done < <(lock_rows)
prof=(); [ "${1:-}" = --media ] && prof=(--profile media)
sb_compose "${prof[@]}" up -d
rc=0; wait_healthy "${SB_CORE_SERVICES[@]}" || rc=1
summary
exit $rc
