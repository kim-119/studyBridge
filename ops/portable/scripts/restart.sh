#!/usr/bin/env bash
# StudyBridge Portable 재시작 — stop(볼륨 유지) → start(사전 점검·헬스체크). 데이터는 초기화하지 않는다.
#   scripts/restart.sh            # 컨테이너 정지 후 다시 시작
#   scripts/restart.sh --recreate # 컨테이너·네트워크를 다시 만든다(이미지·설정 변경 반영). 볼륨 유지
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
case "${1:-}" in
  "") "$PORTABLE_DIR/scripts/stop.sh" ;;
  --recreate) "$PORTABLE_DIR/scripts/stop.sh" --down ;;
  *) sed -n '2,4p' "$0"; exit 2 ;;
esac
exec "$PORTABLE_DIR/scripts/start.sh"
