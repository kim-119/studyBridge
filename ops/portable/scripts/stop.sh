#!/usr/bin/env bash
# StudyBridge Portable 중지 — 데이터 볼륨(DB·MinIO 파일·모델·Redis)은 절대 지우지 않는다.
#   scripts/stop.sh           # 컨테이너 정지(다음 start 가 빠르다)
#   scripts/stop.sh --down    # 컨테이너·네트워크 제거(볼륨 유지). 이미지 교체·설정 변경 후 재생성할 때
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
load_env
case "${1:-}" in
  "") compose stop ;;
  --down) compose down --remove-orphans ;;
  *) sed -n '2,4p' "$0"; exit 2 ;;
esac
log "볼륨 유지: $(docker volume ls -q --filter "name=${COMPOSE_PROJECT_NAME:-studybridge-portable}_" | tr '\n' ' ')"
