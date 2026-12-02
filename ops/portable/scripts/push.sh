#!/usr/bin/env bash
# 개인 Docker Hub(kimdohyen) 로 이미지 push — Phase 7, 사용자 승인 후에만.
#   SB_PUSH_APPROVED=yes DOCKER_CONFIG=$HOME/.docker-sb-personal \
#   SB_HUB_USERNAME=kimdohyen SB_HUB_TOKEN=<PAT, read 권한이면 충분> \
#   scripts/push.sh [--tag <sha>] [backend frontend fastapi] [--promote-latest]
#
# 안전장치
#   * SB_PUSH_APPROVED=yes 없으면 아무것도 하지 않는다.
#   * 네임스페이스는 kimdohyen 만(SB_ALLOWED_NAMESPACE). 다른 계정 저장소에는 push 불가.
#   * DOCKER_CONFIG 가 기본(~/.docker) 이면 거부 — 공용 서버의 기존 인증 설정을 건드리지 않도록 격리 디렉터리 필수.
#     로그인은 이 스크립트가 하지 않는다. 사용자가 격리 DOCKER_CONFIG 로 직접 `docker login` 한다.
#   * 대상 저장소가 Docker Hub 에 '이미 존재하고 private' 인지 API 로 확인(없으면 push 가 public 자동생성할 수 있어 거부).
#   * push 전 verify.sh image-scan 통과 필수, 이미지 라벨 revision == 태그(SHA) 확인.
#   * latest 는 --promote-latest + SB_PROMOTE_APPROVED=yes 일 때만, 이미 push 된 SHA 태그를 가리키게 한다.
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
load_env

[ "${SB_PUSH_APPROVED:-}" = yes ] || die "SB_PUSH_APPROVED=yes 가 없어 중단(외부 업로드는 사용자 승인 필수)"
refuse_on_production "push"
assert_namespace

TAG="" PROMOTE=0 NAMES=()
while [ $# -gt 0 ]; do
  case "$1" in
    --tag) TAG="$2"; shift ;;
    --promote-latest) PROMOTE=1 ;;
    backend|frontend|fastapi) NAMES+=("$1") ;;
    *) die "알 수 없는 인자: $1" ;;
  esac
  shift
done
[ ${#NAMES[@]} -gt 0 ] || NAMES=(backend frontend fastapi)

: "${DOCKER_CONFIG:?격리된 DOCKER_CONFIG 디렉터리를 지정하라(예: \$HOME/.docker-sb-personal)}"
[ "$(cd "$DOCKER_CONFIG" && pwd)" != "$(cd "$HOME/.docker" 2>/dev/null && pwd || echo /nonexistent)" ] \
  || die "DOCKER_CONFIG 가 기본 ~/.docker 이다 — 공용 인증과 분리된 디렉터리를 써라"
grep -q 'index.docker.io' "$DOCKER_CONFIG/config.json" 2>/dev/null \
  || die "$DOCKER_CONFIG 에 Docker Hub 인증 정보가 없다 — 이 DOCKER_CONFIG 로 사용자가 직접 Docker Hub 에 로그인한 뒤 다시 실행"

hub_token() {
  require_cmd curl; require_cmd python3
  : "${SB_HUB_USERNAME:?SB_HUB_USERNAME 필요}"; : "${SB_HUB_TOKEN:?SB_HUB_TOKEN(PAT) 필요}"
  [ "$SB_HUB_USERNAME" = "$SB_ALLOWED_NAMESPACE" ] || die "SB_HUB_USERNAME 이 $SB_ALLOWED_NAMESPACE 가 아니다(소유권 불일치)"
  python3 - <<'PY'
import json, os, urllib.request
req = urllib.request.Request("https://hub.docker.com/v2/users/login",
    data=json.dumps({"username": os.environ["SB_HUB_USERNAME"], "password": os.environ["SB_HUB_TOKEN"]}).encode(),
    headers={"Content-Type": "application/json"}, method="POST")
print(json.load(urllib.request.urlopen(req, timeout=15))["token"])
PY
}

assert_private_repo() { # $1=repo name, $2=jwt
  python3 - "$SB_REGISTRY_NAMESPACE" "$1" "$2" <<'PY'
import json, sys, urllib.request, urllib.error
ns, repo, tok = sys.argv[1:4]
req = urllib.request.Request(f"https://hub.docker.com/v2/repositories/{ns}/{repo}/", headers={"Authorization": f"Bearer {tok}"})
try:
    d = json.load(urllib.request.urlopen(req, timeout=15))
except urllib.error.HTTPError as e:
    sys.exit(f"{ns}/{repo}: 조회 실패 HTTP {e.code} — Docker Hub 에서 private 저장소를 먼저 만들어라")
if d.get("namespace") != ns or not d.get("is_private"):
    sys.exit(f"{ns}/{repo}: private 가 아니다(is_private={d.get('is_private')}) — 중단")
print(f"{ns}/{repo}: private 확인")
PY
}

JWT="$(hub_token)" || die "Docker Hub API 로그인 실패(SB_HUB_USERNAME/SB_HUB_TOKEN 확인)"
mkdir -p "$STATE_DIR"
for n in "${NAMES[@]}"; do
  ref="$(image_ref "$n" "$TAG")"; t="${ref##*:}"
  [ "$t" != latest ] || die "latest 태그는 직접 push 하지 않는다(--promote-latest 사용)"
  [[ "$t" =~ ^[0-9a-f]{7,40}$|^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9a-z.]+)?$|^asis-[0-9a-f]{7,40}$ ]] \
    || die "태그는 Git SHA / vX.Y.Z / asis-<sha> 형식만: $t"
  docker image inspect "$ref" >/dev/null 2>&1 || die "로컬 이미지 없음: $ref"
  rev="$(docker image inspect "$ref" --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}')"
  case "$t" in v*|asis-*) ;; *) [ "${rev:0:${#t}}" = "$t" ] || die "$ref 라벨 revision($rev) ≠ 태그" ;; esac
  assert_private_repo "studybridge-$n" "$JWT"
  "$(dirname "$0")/verify.sh" image-scan "$ref" || die "$ref 이미지 스캔 실패 — push 중단"
  log "push $ref"
  docker push "$ref"
  digest="$(docker image inspect "$ref" --format '{{range .RepoDigests}}{{println .}}{{end}}' | grep "^${SB_REGISTRY_NAMESPACE}/studybridge-$n@" | head -1)"
  printf '%s\t%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "$n" "$ref" "$digest" >> "$STATE_DIR/pushed.tsv"
  log "pushed $ref → $digest"
  if [ "$PROMOTE" = 1 ]; then
    [ "${SB_PROMOTE_APPROVED:-}" = yes ] || die "--promote-latest 는 SB_PROMOTE_APPROVED=yes(검증 완료 승인) 필요"
    docker tag "$ref" "${ref%:*}:latest"
    docker push "${ref%:*}:latest"
    log "latest → $t"
  fi
done
