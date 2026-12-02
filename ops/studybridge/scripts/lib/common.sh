#!/usr/bin/env bash
# StudyBridge 통합 배포 — bash 공통 함수(install/start/stop/verify.sh 가 source). 필요: bash, Docker Engine + compose v2.
set -euo pipefail
SB_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SB_ENV="$SB_ROOT/.env"
SB_PROJECT="${SB_COMPOSE_PROJECT:-studybridge}"   # studybridge 고정(검증용 별도 설치만 바꾼다)
log() { printf '\033[36m[studybridge]\033[0m %s\n' "$*"; }
warn() { printf '\033[33m[studybridge]\033[0m %s\n' "$*"; }
die() { printf '\033[31m[studybridge] ERROR\033[0m %s\n' "$*" >&2; exit 1; }

env_get() { [ -f "$SB_ENV" ] || { echo ""; return; }; local v; v="$(grep -E "^$1=" "$SB_ENV" | tail -1 | cut -d= -f2-)" || true; printf '%s' "$v"; }
env_set() {  # KEY VALUE — 줄 단위로 값만 교체(주석·순서 유지), 없으면 추가
  local k="$1" v="$2" tmp; tmp="$(mktemp)"
  if grep -qE "^$k=" "$SB_ENV"; then awk -v k="$k" -v v="$v" 'BEGIN{FS=OFS="="} $1==k{print k"="v; next} {print}' "$SB_ENV" > "$tmp"
  else cat "$SB_ENV" > "$tmp"; printf '%s=%s\n' "$k" "$v" >> "$tmp"; fi
  cat "$tmp" > "$SB_ENV"; rm -f "$tmp"
}
rand_hex() { od -An -N"$1" -tx1 /dev/urandom | tr -d ' \n'; }
sb_compose() { docker compose --project-directory "$SB_ROOT" -f "$SB_ROOT/compose.yaml" --env-file "$SB_ENV" -p "$SB_PROJECT" "$@"; }
# Git Bash(Windows)에서 docker 에 넘기는 경로는 Windows 형식으로
host_path() { if command -v cygpath >/dev/null 2>&1; then cygpath -w "$1"; else printf '%s' "$1"; fi; }
[ -n "${MSYSTEM:-}" ] && export MSYS_NO_PATHCONV=1
# Linux 에서 컨테이너가 만든 파일이 root 소유가 되지 않게
user_args() { if [ "$(uname -s)" = Linux ]; then printf -- '--user\n%s\n' "$(id -u):$(id -g)"; fi; }

check_docker() {
  command -v docker >/dev/null 2>&1 || die "docker 명령이 없다 — Docker Engine(또는 Docker Desktop) 설치"
  [ "$(docker info --format '{{.OSType}}' 2>/dev/null)" = linux ] || die "Docker 엔진에 연결할 수 없거나 Linux 컨테이너가 아니다"
  docker compose version >/dev/null 2>&1 || die "docker compose v2 플러그인이 필요하다"
}

image_id() { docker image inspect "$1" --format '{{.Id}}' 2>/dev/null || true; }
lock_rows() { grep -vE '^\s*(#|$)' "$SB_ROOT/images/images.lock.tsv"; }

prepare_images() {  # [online]
  local online="${1:-}" key ref src id tar tag
  while IFS=$'\t' read -r key ref src id tar tag; do
    if [ "$(image_id "$ref")" = "$id" ]; then log "이미지 OK  $key $ref"; env_set "SB_IMG_$key" "$ref"; continue; fi
    held=""; [ "$src" = "-" ] && held=1   # 레지스트리 게시 보류 이미지 — 오프라인 tar 로만
    [ -z "$held" ] || [ -f "$SB_ROOT/images/$tar" ] || die "$ref 는 레지스트리 게시 보류 이미지다 — 오프라인 패키지의 images/$tar 가 필요하다"
    if { [ -z "$online" ] || [ -n "$held" ]; } && [ -f "$SB_ROOT/images/$tar" ]; then
      log "이미지 적재(오프라인) $tar"; docker load -q -i "$(host_path "$SB_ROOT/images/$tar")" >/dev/null; docker tag "$tag" "$ref"
    else
      log "이미지 받기(온라인) $src"
      docker pull -q "$src" >/dev/null || die "pull 실패: $src — 인터넷 확인, Private 저장소(kimdohyen/studybridge)는 먼저 docker login -u kimdohyen, 또는 오프라인 설치(--online 없이)"
      docker tag "$src" "$ref"
    fi
    [ "$(image_id "$ref")" = "$id" ] || die "이미지 ID 불일치 $ref: 기대 $id / 실제 $(image_id "$ref")"
    log "이미지 OK  $key $ref (${id:0:19}…)"; env_set "SB_IMG_$key" "$ref"
  done < <(lock_rows)
}

lan_ipv4() {
  local ip=""
  if command -v ip >/dev/null 2>&1; then ip="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}')"; fi
  [ -n "$ip" ] || ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
  printf '%s' "${ip:-127.0.0.1}"
}

prepare_tls() {
  mkdir -p "$SB_ROOT/tls"
  local ua=(); mapfile -t ua < <(user_args)
  docker run --rm "${ua[@]}" --network none --entrypoint sh \
    -e "SB_PUBLIC_HOST=$(env_get SB_PUBLIC_HOST)" -e "SB_TLS_EXTRA_SANS=$(env_get SB_TLS_EXTRA_SANS)" \
    -v "$(host_path "$SB_ROOT/tls"):/tls" -v "$(host_path "$SB_ROOT/scripts/tls"):/sb:ro" "$(env_get SB_IMG_SPRING)" /sb/gen-certs.sh \
    || die "TLS 인증서 생성 실패"
  cp "$SB_ROOT/tls/ca.crt" "$SB_ROOT/app/release/studybridge-ca.crt"
}

wait_healthy() {  # 서비스들... (최대 420초)
  local deadline=$(( $(date +%s) + 420 )) s cid st rc=0
  for s in "$@"; do
    while :; do
      cid="$(docker compose -p "$SB_PROJECT" ps -q "$s" 2>/dev/null | head -1)"
      st="$( [ -n "$cid" ] && docker inspect "$cid" --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' || echo missing)"
      [ "$st" = healthy ] && { log "$s : healthy"; break; }
      [ "$(date +%s)" -gt "$deadline" ] && { warn "$s : $st (대기 시간 초과)"; rc=1; break; }
      sleep 5
    done
  done
  return $rc
}

summary() {
  local h="https://$(env_get SB_PUBLIC_HOST):$(env_get SB_HTTPS_PORT)"
  log "웹(HTTPS)      : $h   (사설 CA: tls/ca.crt)"
  log "웹(이 PC, HTTP): http://$(env_get SB_HTTP_BIND):$(env_get SB_HTTP_PORT)"
  log "Android APK    : $h/downloads/android/  (또는 http://$(env_get SB_APP_BIND):$(env_get SB_APP_PORT)/)"
  log "관리자 계정    : $(env_get ADMIN_EMAIL) / 비밀번호는 .env 의 ADMIN_INITIAL_PASSWORD (첫 로그인 후 변경)"
  if [ -n "$(env_get AI_TEXT_BASE_URL)" ]; then log "외부 AI 서버   : $(env_get AI_TEXT_BASE_URL) (모델 $(env_get AI_TEXT_MODEL))"
  else warn "외부 AI 서버   : 미설정 → AI 답변·요약·퀴즈 생성·비전 기능 사용 불가(그 밖의 기능은 정상)"; fi
}
SB_CORE_SERVICES=(database redis minio fastapi spring frontend app tls-proxy)
