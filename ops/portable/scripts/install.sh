#!/usr/bin/env bash
# StudyBridge portable 설치(Linux / macOS / WSL2). 운영 EC2·ai07 에서는 실행 거부.
#
#   scripts/install.sh --mode standalone [--gpu] [--localdb] [--secondary] [--media] [--build] [--pull-models]
#                      [--public-host IP|도메인] [--https-bind IP] [--offline IMAGES_DIR] [--aws-s3] [--no-tls]
#   표준 Portable(2027 인수인계): --mode standalone --localdb --public-host <서버IP> --offline <패키지>/images  (MinIO·HTTPS 기본 켬)
#   scripts/install.sh --mode remote                     # 기존 ai07 터널을 그대로 쓰는 호스트(as-is)
#
# 하는 일: 사전점검 → .env/.config 생성(없을 때만, 비밀은 랜덤 생성) → 이미지 load(오프라인)/pull/build → TLS 인증서 → start.sh(헬스체크)
# 재실행해도 기존 .env 비밀·DB·MinIO·모델 볼륨을 바꾸지 않는다(멱등).
# 하지 않는 일: docker login, 방화벽/systemd 변경, 기존 볼륨 삭제.
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"

MODE=standalone GPU=0 LOCALDB=0 SECONDARY=0 MEDIA=0 BUILD=0 PULL_MODELS=0 PUBLIC_HOST='' HTTPS_BIND='' OFFLINE_DIR='' AWS_S3=0 NO_TLS=0
while [ $# -gt 0 ]; do
  case "$1" in
    --mode) MODE="$2"; shift ;;
    --gpu) GPU=1 ;; --localdb) LOCALDB=1 ;; --secondary) SECONDARY=1 ;; --media) MEDIA=1 ;;
    --build) BUILD=1 ;; --pull-models) PULL_MODELS=1 ;;
    --public-host) PUBLIC_HOST="$2"; shift ;; --https-bind) HTTPS_BIND="$2"; shift ;;
    --offline) OFFLINE_DIR="$2"; shift ;; --aws-s3) AWS_S3=1 ;; --no-tls) NO_TLS=1 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) die "알 수 없는 옵션: $1" ;;
  esac
  shift
done
refuse_on_production "install"

require_cmd docker
docker compose version >/dev/null 2>&1 || die "Docker Compose v2 필요(docker compose)"
docker info >/dev/null 2>&1 || die "Docker 데몬에 연결할 수 없다"
log "docker $(docker version --format '{{.Server.Version}}'), compose $(docker compose version --short)"

if [ "$GPU" = 1 ]; then
  docker info --format '{{json .Runtimes}}' | grep -q nvidia \
    || warn "nvidia 런타임이 보이지 않는다 — Linux 는 NVIDIA Container Toolkit 설치 후 'nvidia-ctk runtime configure --runtime=docker' 필요(Windows Docker Desktop 은 WSL2 GPU 지원으로 대체)"
fi

rand_hex() { od -An -N"$1" -tx1 /dev/urandom | tr -d ' \n'; }
if [ ! -f "$ENV_FILE" ]; then
  log ".env 생성(.env.example 기반, 비밀은 랜덤)"
  umask 077
  cp "$PORTABLE_DIR/.env.example" "$ENV_FILE"
  dbpw="$(rand_hex 16)"
  sed -i.tmp -E \
    -e "s|^JWT_SECRET=.*|JWT_SECRET=$(rand_hex 48)|" \
    -e "s|^AI_SERVER_API_KEY=.*|AI_SERVER_API_KEY=$(rand_hex 32)|" \
    -e "s|^DB_PASSWORD=.*|DB_PASSWORD=${dbpw}|" \
    -e "s|^AI_DATABASE_URL=.*|AI_DATABASE_URL=postgresql://capstone:${dbpw}@postgres:5432/postgres|" \
    -e "s|^OPENVIDU_SECRET=.*|OPENVIDU_SECRET=$(rand_hex 16)|" \
    -e "s|^TURN_PASSWORD=.*|TURN_PASSWORD=$(rand_hex 16)|" "$ENV_FILE"
  rm -f "$ENV_FILE.tmp"
  warn "OPENAI_API_KEY / TAVILY_API_KEY / AWS_* / SMTP_* 는 비어 있다 — 해당 기능은 설정 전까지 동작하지 않는다(README §외부 의존성)"
fi
[ -f "$PORTABLE_DIR/config/fastapi.env" ] || cp "$PORTABLE_DIR/config/fastapi.env.example" "$PORTABLE_DIR/config/fastapi.env"

set_env_kv SB_MODE "$MODE"; set_env_kv SB_GPU "$GPU"; set_env_kv SB_LOCALDB "$LOCALDB"
set_env_kv SB_SECONDARY "$SECONDARY"; set_env_kv SB_MEDIA "$MEDIA"
if [ "$SECONDARY" = 1 ]; then set_env_kv FASTAPI_SECONDARY_BASE_URL "http://fastapi-secondary:8000"; fi
[ "$AWS_S3" = 1 ] && set_env_kv SB_MINIO 0
[ "$NO_TLS" = 1 ] && set_env_kv SB_TLS 0
[ -n "$PUBLIC_HOST" ] && set_env_kv SB_PUBLIC_HOST "$PUBLIC_HOST"
[ -n "$HTTPS_BIND" ] && set_env_kv SB_HTTPS_BIND "$HTTPS_BIND"
[ -n "$OFFLINE_DIR" ] && set_env_kv SB_OFFLINE 1
# 소스 빌드(--build) 이미지는 로컬 전용 네임스페이스로 태그한다 — 레지스트리 태그(kimdohyen/*:<운영 SHA>)를 덮어쓰지 않게(local-main 회귀 테스트)
if [ "$BUILD" = 1 ] && [ "$(env_get SB_REGISTRY_NAMESPACE)" = kimdohyen ]; then
  ns="${SB_LOCAL_BUILD_NAMESPACE:-studybridge-local}"
  set_env_kv SB_REGISTRY_NAMESPACE "$ns"
  for k in SB_BACKEND_TAG SB_FRONTEND_TAG SB_FASTAPI_TAG; do set_env_kv "$k" local; done
  log "소스 빌드 이미지 태그: $ns/studybridge-{backend,frontend,fastapi}:local"
fi
# MinIO 비밀(비어 있을 때만 생성 — 재실행해도 기존 값 유지)
if [ "$(env_get SB_MINIO)" = 1 ]; then
  [ "$MODE" = standalone ] || die "MinIO 는 standalone 모드에서만(remote 는 --aws-s3)"
  [ -n "$(env_get MINIO_ROOT_USER)" ] || set_env_kv MINIO_ROOT_USER "sbroot-$(rand_hex 4)"
  [ -n "$(env_get MINIO_ROOT_PASSWORD)" ] || set_env_kv MINIO_ROOT_PASSWORD "$(rand_hex 24)"
  [ -n "$(env_get AWS_ACCESS_KEY_ID)" ] || set_env_kv AWS_ACCESS_KEY_ID "sbapp$(rand_hex 8)"
  [ -n "$(env_get AWS_SECRET_ACCESS_KEY)" ] || set_env_kv AWS_SECRET_ACCESS_KEY "$(rand_hex 24)"
  [ -n "$(env_get AWS_S3_BUCKET)" ] || set_env_kv AWS_S3_BUCKET studybridge-materials
fi
# 관리자 최초 비밀번호(비어 있을 때만 생성 — .env 에서 확인, 로그에는 출력하지 않는다)
[ -n "$(env_get ADMIN_INITIAL_PASSWORD)" ] || { set_env_kv ADMIN_INITIAL_PASSWORD "$(rand_hex 12)"; log "관리자 최초 비밀번호를 생성했다(.env ADMIN_INITIAL_PASSWORD, 계정 ADMIN_EMAIL)"; }
if [ "$(env_get SB_TLS)" = 1 ] && [ -z "$(env_get SB_PUBLIC_HOST)" ]; then
  die "--public-host <서버 IP 또는 도메인> 필요(웹·Android·파일 URL 공통 주소). IP 확인: Linux 'ip -4 addr', Windows 'ipconfig'"
fi
load_env

if grep -qE '^(JWT_SECRET|AI_SERVER_API_KEY|DB_PASSWORD)=change-me' "$ENV_FILE"; then
  die ".env 에 change-me 값이 남아 있다 — 실제 값으로 바꿔라"
fi
if [ "$MODE" = standalone ] && [ "$LOCALDB" = 0 ] && [ "${DB_HOST:-}" = postgres ]; then
  die "RDS 모드인데 DB_HOST=postgres — RDS 엔드포인트를 넣거나 --localdb 를 써라"
fi

if [ -n "$OFFLINE_DIR" ]; then
  log "오프라인 이미지 복원(외부 레지스트리 사용 안 함): $OFFLINE_DIR"
  "$(dirname "$0")/images.sh" load "$OFFLINE_DIR"
elif [ "$BUILD" = 1 ]; then
  log "이미지 빌드(BuildKit). 운영 서버가 아닌 빌드 머신에서만."
  DOCKER_BUILDKIT=1 compose build --build-arg SB_GIT_SHA="$(git -C "$REPO_DIR" rev-parse --short HEAD)"
else
  log "이미지 pull: $(image_ref backend) $(image_ref frontend) $( [ "$MODE" = standalone ] && image_ref fastapi )"
  compose pull --ignore-buildable 2>/dev/null || compose pull     || die "pull 실패 — private 저장소면 로그인, 레지스트리가 없으면 --offline <패키지>/images"
fi
[ "$(env_get SB_TLS)" = 1 ] && "$(dirname "$0")/tls-init.sh"

"$(dirname "$0")/start.sh" || die "시작 실패(사전 점검 FAIL 또는 unhealthy 서비스) — 위 내용을 해결하고 install 을 다시 실행(멱등, 데이터 유지). 진단: scripts/diagnose.sh, RECOVERY.md"

if [ "$MODE" = standalone ] && [ "$PULL_MODELS" = 1 ]; then
  log "공식 Ollama 레지스트리에서 모델 pull(MODEL_MANIFEST.json digest 로 검증)"
  compose exec -T ollama ollama pull "${OLLAMA_MODEL:-qwen3:14b}"
  compose exec -T ollama-vision ollama pull "${VISION_MODEL:-qwen3-vl:4b-instruct}"
fi
"$(dirname "$0")/verify.sh" models || warn "모델 미설치/미검증 — MODEL_RESTORE.md(오프라인: restore.sh models <백업>, 온라인: --pull-models)"
log "다음(기존 데이터가 있으면): scripts/restore.sh db <덤프> → scripts/restore.sh storage <백업> 또는 scripts/minio/migrate-from-s3.sh → scripts/minio/check-db-keys.sh"
