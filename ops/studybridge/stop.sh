#!/usr/bin/env bash
# StudyBridge 중지. 데이터(DB·파일·캐시 볼륨)는 절대 지우지 않는다.
#   ./stop.sh            컨테이너 중지(./start.sh 로 재개)
#   ./stop.sh --remove   컨테이너·네트워크 제거(볼륨 유지 — start 하면 데이터 그대로 새 컨테이너 생성)
. "$(dirname "$0")/scripts/lib/common.sh"
check_docker
if [ "${1:-}" = --remove ]; then sb_compose --profile media down --remove-orphans; log "컨테이너 제거 완료(데이터 볼륨 유지)"
else sb_compose --profile media stop; log "중지 완료(데이터 볼륨 유지)"; fi
