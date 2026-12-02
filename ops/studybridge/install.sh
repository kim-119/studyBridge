#!/usr/bin/env bash
# StudyBridge 통합 배포 — 설치(Linux 서버 / macOS / Git Bash). 여러 번 실행해도 안전하다(멱등).
#   ./install.sh                          오프라인: images/*.tar 적재 → .env·인증서 → 전체 기동
#   ./install.sh --online                 온라인: digest 고정 pull
#   ./install.sh --public-host 192.168.0.10 [--https-bind 0.0.0.0] [--no-start]
# 지우지 않는 것: 기존 데이터 볼륨·다른 Compose 프로젝트·다른 컨테이너
. "$(dirname "$0")/scripts/lib/common.sh"
online=""; pub=""; bind=""; nostart=""
while [ $# -gt 0 ]; do
  case "$1" in
    --online) online=1; shift ;; --public-host) pub="$2"; shift 2 ;; --https-bind) bind="$2"; shift 2 ;;
    --no-start) nostart=1; shift ;; -h|--help) sed -n '2,6p' "$0"; exit 0 ;; *) die "알 수 없는 인자: $1" ;;
  esac
done
log "설치 위치: $SB_ROOT"
check_docker
if [ ! -f "$SB_ENV" ]; then tr -d '\r' < "$SB_ROOT/.env.example" > "$SB_ENV"; chmod 600 "$SB_ENV"; log ".env 생성(.env.example 복사)"; fi
made=()
gen() { [ -n "$(env_get "$1")" ] || { env_set "$1" "$2"; made+=("$1"); }; }
gen DB_ADMIN_PASSWORD "$(rand_hex 24)"; gen DB_APP_PASSWORD "$(rand_hex 24)"
gen JWT_SECRET "$(rand_hex 48)"; gen AI_SERVER_API_KEY "$(rand_hex 32)"; gen AI_ADAPTIVE_PLANNER_PROPOSAL_SECRET "$(rand_hex 32)"
gen MINIO_ROOT_USER "sbroot$(rand_hex 4)"; gen MINIO_ROOT_PASSWORD "$(rand_hex 24)"
gen S3_ACCESS_KEY "sbapp$(rand_hex 6)"; gen S3_SECRET_KEY "$(rand_hex 24)"
gen ADMIN_INITIAL_PASSWORD "$(rand_hex 12)"; gen OPENVIDU_SECRET "$(rand_hex 16)"; gen TURN_PASSWORD "$(rand_hex 16)"
[ ${#made[@]} -eq 0 ] || log "비밀값 새로 생성: ${made[*]} (값은 .env 에만 저장, 화면 출력 안 함)"
if [ -n "$pub" ]; then env_set SB_PUBLIC_HOST "$pub"
elif [ -z "$(env_get SB_PUBLIC_HOST)" ]; then ip="$(lan_ipv4)"; env_set SB_PUBLIC_HOST "$ip"; log "서버 주소 자동 선택: $ip (바꾸려면 --public-host)"; fi
if [ -n "$bind" ]; then env_set SB_HTTPS_BIND "$bind"
elif [ -z "$(env_get SB_HTTPS_BIND)" ]; then
  h="$(env_get SB_PUBLIC_HOST)"; if [[ "$h" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then env_set SB_HTTPS_BIND "$h"; else env_set SB_HTTPS_BIND 0.0.0.0; fi
fi
[ -f "$SB_ROOT/config/fastapi.env" ] || { cp "$SB_ROOT/config/fastapi.env.example" "$SB_ROOT/config/fastapi.env"; log "config/fastapi.env 생성(운영 튜닝 값, 비밀 없음)"; }
prepare_images "$online"
prepare_tls
[ -z "$nostart" ] || { log "준비 완료(--no-start). 기동: ./start.sh"; exit 0; }
sb_compose up -d --remove-orphans
rc=0; wait_healthy "${SB_CORE_SERVICES[@]}" || rc=1
code="$(docker inspect "$(docker compose -p "$SB_PROJECT" ps -a -q minio-init)" --format '{{.State.ExitCode}}' 2>/dev/null || echo '?')"
[ "$code" = 0 ] || { warn "minio-init 종료코드 $code — docker compose -p studybridge logs minio-init"; rc=1; }
summary
[ $rc = 0 ] || die "일부 서비스가 healthy 가 아니다 — ./verify.sh 와 docker compose -p studybridge logs <서비스>"
log "설치 완료. 점검: ./verify.sh"
