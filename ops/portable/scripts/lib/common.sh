# shellcheck shell=bash
# StudyBridge portable 스크립트 공통 함수. 단독 실행하지 않는다(source 전용).

PORTABLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REPO_DIR="$(cd "$PORTABLE_DIR/../.." && pwd)"
ENV_FILE="${SB_ENV_FILE:-$PORTABLE_DIR/.env}"
STATE_DIR="$PORTABLE_DIR/state"
SB_ALLOWED_NAMESPACE="${SB_ALLOWED_NAMESPACE:-kimdohyen}"

log()  { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }
warn() { printf '[%s] WARN %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }
die()  { printf '[%s] ERROR %s\n' "$(date '+%H:%M:%S')" "$*" >&2; exit 1; }

load_env() {
  [ -f "$ENV_FILE" ] || die ".env 없음: $ENV_FILE (scripts/install.sh 가 생성하거나 .env.example 을 복사)"
  set -a
  # shellcheck disable=SC1090
  . "$ENV_FILE"
  set +a
  SB_MODE="${SB_MODE:-standalone}"
  SB_GPU="${SB_GPU:-0}"
  SB_LOCALDB="${SB_LOCALDB:-0}"
  SB_SECONDARY="${SB_SECONDARY:-0}"
  SB_MINIO="${SB_MINIO:-0}"
  SB_TLS="${SB_TLS:-0}"
}

env_get() { # env_get KEY [file] — .env 에서 값만 읽는다(source 하지 않음, CR 제거)
  local key="$1" file="${2:-$ENV_FILE}"
  [ -f "$file" ] || return 0
  sed -n "s/^${key}=//p" "$file" | tail -n 1 | tr -d '\r'
}

# 현재 운영 서버(EC2/ai07)에서 상태를 바꾸는 작업을 막는다. 읽기 전용 명령(백업 덤프·정적 검증)만 허용.
is_production_host() {
  [ -e /etc/systemd/system/studybridge-bridge-18000.service ] && return 0   # 운영 EC2
  [ -e /etc/systemd/system/studybridge-fastapi-reverse-ssh.service ] && return 0  # ai07
  # 추가 운영 호스트명은 SB_PRODUCTION_HOSTNAMES(공백 구분)로 지정
  local h; for h in ${SB_PRODUCTION_HOSTNAMES:-}; do [ "$(hostname 2>/dev/null)" = "$h" ] && return 0; done
  return 1
}
refuse_on_production() {
  if is_production_host && [ "${SB_ALLOW_ON_PRODUCTION_HOST:-}" != "I_UNDERSTAND" ]; then
    die "운영 서버(EC2/ai07)에서는 '$1' 을(를) 실행하지 않는다 — 별도 서버/개인 PC 에서 실행하라"
  fi
}

compose_files() {
  local f=(-f "$PORTABLE_DIR/compose.yaml")
  case "$SB_MODE" in
    remote)     f+=(-f "$PORTABLE_DIR/compose.remote.yaml") ;;
    standalone) f+=(-f "$PORTABLE_DIR/compose.standalone.yaml")
                [ "$SB_GPU" = 1 ] && f+=(-f "$PORTABLE_DIR/compose.gpu.yaml")
                [ "$SB_LOCALDB" = 1 ] && f+=(-f "$PORTABLE_DIR/compose.localdb.yaml")
                [ "${SB_MINIO:-0}" = 1 ] && f+=(-f "$PORTABLE_DIR/compose.minio.yaml")
                [ "${SB_HOST_AI:-0}" = 1 ] && f+=(-f "$PORTABLE_DIR/compose.host-ai.yaml") ;;
    *) die "SB_MODE 는 remote|standalone (현재: $SB_MODE)" ;;
  esac
  [ "${SB_TLS:-0}" = 1 ] && f+=(-f "$PORTABLE_DIR/compose.tls.yaml")
  if [ "${SB_OFFLINE:-0}" = 1 ]; then
    # 오프라인 오버레이는 표준 Portable 구성의 서비스만 정의한다(부분 서비스 생성 방지)
    [ "$SB_MODE" = standalone ] && [ "$SB_LOCALDB" = 1 ] && [ "${SB_MINIO:-0}" = 1 ] && [ "${SB_TLS:-0}" = 1 ] \
      || die "SB_OFFLINE=1 은 standalone + SB_LOCALDB=1 + SB_MINIO=1 + SB_TLS=1 구성에서만 지원"
    f+=(-f "$PORTABLE_DIR/compose.offline.yaml")
  fi
  [ "${SB_TEST:-0}" = 1 ] && f+=(-f "$PORTABLE_DIR/compose.test.yaml")
  printf '%s\n' "${f[@]}"
}

compose() {
  local args=() line
  while IFS= read -r line; do args+=("$line"); done < <(compose_files)
  [ "$SB_SECONDARY" = 1 ] && [ "$SB_MODE" = standalone ] && args+=(--profile secondary)
  [ "${SB_MEDIA:-0}" = 1 ] && args+=(--profile media)
  [ "${SB_TEST:-0}" = 1 ] && args+=(--profile test)
  docker compose --project-directory "$PORTABLE_DIR" --env-file "$ENV_FILE" "${args[@]}" "$@"
}

require_cmd() { command -v "$1" >/dev/null 2>&1 || die "필요 명령 없음: $1"; }

# 오프라인 패키지로 설치한 PC 에는 같은 이미지가 studybridge-offline/* 태그로만 있다(digest 참조는 다른 저장소 이름으로 해석되지 않음)
# → 그 태그가 로컬에 있으면 우선 사용: 인터넷·Docker Hub(개발자 개인 저장소 포함) 없이 동작
local_image_or() { docker image inspect "$1" >/dev/null 2>&1 && printf '%s' "$1" || printf '%s' "$2"; }
# docker -v 에 넘길 호스트 경로. Windows(Git Bash)는 MSYS_NO_PATHCONV=1 과 함께 써야 컨테이너 쪽 경로(/dst 등)가 바뀌지 않는다
host_path() {
  local p="$1"
  if [ -d "$p" ]; then p="$(cd "$p" && pwd)"; elif [ -e "$p" ]; then p="$(cd "$(dirname "$p")" && pwd)/$(basename "$p")"; fi
  if command -v cygpath >/dev/null 2>&1; then cygpath -w "$p"; else printf '%s' "$p"; fi
}

image_ref() { # image_ref backend|frontend|fastapi [tag]
  local name="$1" tag="${2:-}"
  if [ -z "$tag" ]; then
    case "$name" in
      backend) tag="$SB_BACKEND_TAG" ;; frontend) tag="$SB_FRONTEND_TAG" ;; fastapi) tag="$SB_FASTAPI_TAG" ;;
    esac
  fi
  printf '%s/studybridge-%s:%s' "${SB_REGISTRY_NAMESPACE:?}" "$name" "$tag"
}

assert_namespace() {
  [ "${SB_REGISTRY_NAMESPACE:-}" = "$SB_ALLOWED_NAMESPACE" ] \
    || die "레지스트리 네임스페이스는 '$SB_ALLOWED_NAMESPACE' 만 허용(현재: ${SB_REGISTRY_NAMESPACE:-<unset>})"
}

set_env_kv() { # .env 의 KEY=VALUE 를 교체/추가(백업 남김)
  local key="$1" val="$2"
  cp -p "$ENV_FILE" "$ENV_FILE.bak.$(date +%Y%m%d%H%M%S)"
  if grep -qE "^${key}=" "$ENV_FILE"; then
    sed -i.tmp -E "s|^${key}=.*|${key}=${val}|" "$ENV_FILE" && rm -f "$ENV_FILE.tmp"
  else
    printf '%s=%s\n' "$key" "$val" >> "$ENV_FILE"
  fi
}

sb_python() { # Linux=python3, Windows=python(Microsoft Store python3 스텁 회피)
  local p; for p in python3 python; do command -v "$p" >/dev/null 2>&1 && "$p" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' 2>/dev/null && { echo "$p"; return; }; done
  die "Python 3.8+ 필요"
}
