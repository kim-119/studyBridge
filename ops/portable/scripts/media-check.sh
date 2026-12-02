#!/usr/bin/env bash
# 그룹 화상(OpenVidu + coturn) — Linux 서버 전용 사전 점검·기동·검증. 화상은 선택 기능이며 일반 서비스는 이것 없이 동작한다.
#   scripts/media-check.sh preflight   # 설정·포트 요구사항 점검(아무것도 바꾸지 않음)
#   scripts/media-check.sh up          # preflight 통과 시 --profile media 로 openvidu·coturn 기동 + 검증
#   scripts/media-check.sh verify      # 실행 중인 openvidu REST·coturn 리스너·Spring→OpenVidu 확인
# Windows Docker Desktop 미지원: coturn 은 network_mode: host 가 필요하고, Docker Desktop 의 host 네트워크는 WSL2 VM 내부라
#   UDP 3478·49160-49200 이 Windows 의 LAN 인터페이스에 열리지 않는다(외부 기기가 TURN 에 닿지 못함).
# 방화벽(스크립트는 바꾸지 않음, 관리자가 직접): TCP 443(또는 SB_HTTPS_PORT), UDP/TCP 3478(TURN), UDP 49160-49200(TURN 릴레이),
#   UDP 40000-57000(openvidu-dev Kurento 미디어 — 클라이언트가 직접 닿을 때).
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
load_env
ok=1
chk() { if eval "$2"; then log "OK   $1"; else warn "FAIL $1 — $3"; ok=0; fi; }
is_ip() { echo "$1" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; }

preflight() {
  chk "Linux 호스트(Windows/macOS Docker Desktop 미지원)" "[ \"\$(uname -s)\" = Linux ] && ! docker info 2>/dev/null | grep -q 'Docker Desktop'" "Linux 서버에서 실행"
  chk "TURN_PUBLIC_IP(공인/외부 접근 IP)" "is_ip \"${TURN_PUBLIC_IP:-}\"" ".env 에 설정 — 비어 있으면 coturn 이 --external-ip=/ 로 떠서 릴레이 주소가 없다"
  chk "TURN_PRIVATE_IP(서버 사설 IP)" "is_ip \"${TURN_PRIVATE_IP:-}\"" ".env 에 설정(ip -4 addr)"
  chk "TURN_PASSWORD(16자 이상)" "[ \${#TURN_PASSWORD} -ge 16 ]" "install 이 생성 — change-me 금지"
  chk "OPENVIDU_SECRET" "[ -n \"${OPENVIDU_SECRET:-}\" ] && [ \"${OPENVIDU_SECRET#change-me}\" = \"${OPENVIDU_SECRET:-}\" ]" "랜덤 값"
  chk "OPENVIDU_PUBLICURL(https://<도메인 또는 IP>:<포트>)" "echo \"${OPENVIDU_PUBLICURL:-}\" | grep -Eq '^https://[^/]+' && ! echo \"${OPENVIDU_PUBLICURL:-}\" | grep -q example.com" "브라우저·앱이 접근하는 공개 주소"
  for p in 3478 49160 49200; do chk "UDP $p 미사용" "! (command -v ss >/dev/null && ss -lun | awk '{print \$4}' | grep -Eq \"[:.]$p\$\")" "다른 TURN 서버가 사용 중"; done
  warn "클라이언트 TURN 설정: 웹·Android 모두 빌드 시 VITE_TURN_HOST(<호스트:포트>)·VITE_TURN_USERNAME·VITE_TURN_CREDENTIAL 이 셋 다 있을 때만 TURN 을 쓰고 없으면 STUN 만 쓴다. Portable frontend 이미지(-Build)에는 이 값이 전달되지 않으므로 화상에 TURN 이 필요하면 프론트·APK 를 이 변수로 다시 빌드해야 한다(AWS_DEPENDENCIES.md)"
  [ "$ok" = 1 ] || die "사전 점검 실패 — 일반 서비스에는 영향 없음(화상만 불가)"
}

verify() {
  local s; s="$(compose ps -q spring)"
  chk "openvidu 컨테이너 실행" "[ -n \"\$(compose --profile media ps -q openvidu)\" ]" "compose --profile media logs openvidu"
  chk "Spring → OpenVidu REST(/openvidu/api/config)" "docker exec $s sh -c 'curl -s -o /dev/null -w %{http_code} -u OPENVIDUAPP:\$OPENVIDU_SECRET http://openvidu:4443/openvidu/api/config' | grep -q 200" "OPENVIDU_SECRET 일치·openvidu 로그 확인"
  chk "coturn UDP 3478 리스너(host)" "ss -lun | awk '{print \$4}' | grep -Eq '[:.]3478\$'" "compose --profile media logs coturn"
  log "브라우저 2대(서로 다른 네트워크)로 그룹 화상 입장해 상대 영상이 보이면 최종 PASS — 자동 검증 불가(수동)"
  [ "$ok" = 1 ]
}

case "${1:-}" in
  preflight) preflight ;;
  up) preflight; SB_MEDIA=1 compose up -d --wait openvidu coturn; set_env_kv OPENVIDU_SCREEN_SHARE_ENFORCER_ENABLED true; compose up -d --wait spring; verify ;;
  verify) verify ;;
  *) sed -n '2,9p' "$0"; exit 2 ;;
esac
