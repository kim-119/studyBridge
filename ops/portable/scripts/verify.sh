#!/usr/bin/env bash
# StudyBridge portable 검증 도구
#   static            정적 계약 테스트(빌드 불필요, 운영 서버에서도 안전)
#   config            모든 모드 조합 docker compose config 검증(읽기 전용)
#   health            실행 중 스택의 컨테이너 health
#   deps              FastAPI 컨테이너 안에서 Redis/DB(pgvector)/Ollama/HF 캐시 연결 확인(추론 없음)
#   models            Ollama 모델 digest 가 MODEL_MANIFEST.json 과 일치하는지
#   image-scan IMG..  이미지 파일시스템(평탄화 + 레이어별)·히스토리·ENV 비밀 스캔(컨테이너 실행 없음)
#   contract          격리 테스트 스택(compose.test.yaml)에서 FastAPI 계약 + 프론트/프록시 테스트(추론 없음)
#   e2e               + 학습메이트 질문·응답, SSE 첫 이벤트 (SB_APPROVE_LLM=yes 필요 — GPU 추론 발생)
#   fault             503 재현(모든 FastAPI 중지) + failover(primary 만 중지) (SB_ALLOW_DISRUPTIVE=yes, 테스트 스택 한정)
#   diagnose          503 원인 수집(컨테이너 상태·FastAPI 로그·Spring AI-UPSTREAM 로그·연결 URL) — 비밀 미출력
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
MANIFEST="$PORTABLE_DIR/MODEL_MANIFEST.json"

cmd="${1:-}"; shift || true

static() {
  sb_python >/dev/null   # python3(Linux) 또는 python(Windows, 스토어 스텁 회피)
  (cd "$PORTABLE_DIR/tests" && "$(sb_python)" -B -m unittest discover -s static -p 'test_*.py' -v)
}

config() {
  local tmp; tmp="$(mktemp)"; cp "$PORTABLE_DIR/.env.example" "$tmp"
  local P="$PORTABLE_DIR" rc=0
  for combo in "compose.yaml compose.remote.yaml" \
               "compose.yaml compose.standalone.yaml" \
               "compose.yaml compose.standalone.yaml compose.gpu.yaml" \
               "compose.yaml compose.standalone.yaml compose.localdb.yaml" \
               "compose.yaml compose.standalone.yaml compose.gpu.yaml compose.localdb.yaml compose.test.yaml"; do
    local args=() f
    for f in $combo; do args+=(-f "$P/$f"); done
    if docker compose --project-directory "$P" --env-file "$tmp" "${args[@]}" --profile secondary --profile test config -q; then
      log "config OK: $combo"
    else
      warn "config FAIL: $combo"; rc=1
    fi
  done
  rm -f "$tmp"; return $rc
}

health() {
  load_env
  local out bad=0
  out="$(compose ps --format '{{.Service}} {{.State}} {{.Health}}')"
  printf '%s\n' "$out"
  while read -r svc state h; do
    [ -z "$svc" ] && continue
    [ "$svc" = contract-tests ] && continue
    if [ "$state" != running ] || { [ -n "${h:-}" ] && [ "$h" != healthy ]; }; then bad=1; fi
  done <<< "$out"
  [ "$bad" = 0 ] || { warn "비정상 컨테이너 있음"; return 1; }
}

deps() {
  load_env
  [ "$SB_MODE" = standalone ] || die "deps 는 standalone 전용(remote 는 호스트 터널 — ops/studybridge-ai-route-verify.sh 사용)"
  compose exec -T fastapi-primary python - <<'PY'
import os, json, urllib.request
res = {}
def ok(k, f):
    try:
        res[k] = "OK " + str(f())
    except Exception as e:  # 값/DSN 은 출력하지 않는다
        res[k] = "FAIL " + type(e).__name__ + ": " + str(e).split("@")[-1][:160]
def redis_ping():
    import redis
    return redis.Redis.from_url(os.environ["REDIS_URL"], socket_timeout=3).ping()
def pg():
    import psycopg
    with psycopg.connect(os.environ["AI_DATABASE_URL"], connect_timeout=5) as c:
        v = c.execute("select extversion from pg_extension where extname='vector'").fetchone()
        return f"pgvector={v[0] if v else 'MISSING'}"
def ollama(base):
    return json.load(urllib.request.urlopen(base + "/api/version", timeout=5))["version"]
def hf():
    from huggingface_hub import try_to_load_from_cache
    p = try_to_load_from_cache(os.environ.get("EMBEDDING_MODEL_NAME", "intfloat/multilingual-e5-base"), "config.json")
    if not isinstance(p, str):
        raise RuntimeError("임베딩 모델이 HF 캐시에 없음(첫 사용 시 인터넷 다운로드 시도) — restore.sh hf")
    return "cached"
ok("redis", redis_ping); ok("postgres", pg)
ok("ollama", lambda: ollama(os.environ["OLLAMA_BASE_URL"]))
ok("ollama-vision", lambda: ollama(os.environ["VISION_OLLAMA_BASE_URL"]))
ok("hf-embedding", hf)
ok("ai-server-api-key", lambda: "set" if os.environ.get("AI_SERVER_API_KEY") else (_ for _ in ()).throw(RuntimeError("unset")))
for k, v in res.items(): print(f"{k:18} {v}")
raise SystemExit(1 if any(v.startswith("FAIL") for v in res.values()) else 0)
PY
}

models() {
  load_env
  [ "$SB_MODE" = standalone ] || { log "remote 모드 — 모델은 ai07 에 있다(검증 생략)"; return 0; }
  sb_python >/dev/null   # python3(Linux) 또는 python(Windows, 스토어 스텁 회피)
  local svc rc=0 tmpd; tmpd="$(mktemp -d)"
  for svc in ollama ollama-vision; do
    compose exec -T "$svc" ollama list > "$tmpd/$svc" 2>&1 || { warn "$svc 응답 없음"; rc=1; continue; }
  done
  "$(sb_python)" - "$MANIFEST" "$tmpd/ollama" "$tmpd/ollama-vision" <<'PY' || rc=1
import json, sys
man = json.load(open(sys.argv[1], encoding="utf-8"))
listed = {}
for f, svc in ((sys.argv[2], "ollama"), (sys.argv[3], "ollama-vision")):
    try:
        for line in open(f, encoding="utf-8", errors="replace").read().splitlines()[1:]:
            p = line.split()
            if len(p) >= 2: listed[(svc, p[0])] = p[1]
    except FileNotFoundError:
        pass
bad = 0
for m in man["ollama_models"]:
    if not m.get("required"):
        continue
    got = listed.get((m["service"], m["name"]))
    want = m["manifest_digest"].split(":")[-1][:12]
    st = "OK" if got == want else ("MISSING" if got is None else f"DIGEST MISMATCH got={got}")
    if st != "OK": bad = 1
    print(f"{m['service']:14} {m['name']:24} want={want} {st}")
sys.exit(bad)
PY
  rm -rf "$tmpd"
  return $rc
}

image_scan() {
  [ $# -gt 0 ] || die "사용: verify.sh image-scan <image>..."
  sb_python >/dev/null   # python3(Linux) 또는 python(Windows, 스토어 스텁 회피)
  local img cid rc=0
  for img in "$@"; do
    docker image inspect "$img" >/dev/null 2>&1 || die "로컬에 이미지 없음: $img"
    cid="$(docker create "$img")"
    docker export "$cid" | "$(sb_python)" -I "$PORTABLE_DIR/scripts/lib/image_scan.py" "$img" || rc=1
    docker rm "$cid" >/dev/null
    # 레이어별: 위 레이어에서 whiteout 으로 지운 파일도 push 시 그대로 올라간다
    local save; save="$(mktemp)"
    docker save "$img" -o "$save" && "$(sb_python)" -I "$PORTABLE_DIR/scripts/lib/image_scan.py" --docker-save "$save" "$img" || rc=1
    rm -f "$save"
    # 빌드 기록/이미지 설정에 비밀이 남지 않았는가(ARG/ENV 값)
    if docker history --no-trunc --format '{{.CreatedBy}}' "$img" \
        | grep -E 'sk-[A-Za-z0-9_-]{32,}|AKIA[0-9A-Z]{16}|tvly-[A-Za-z0-9]{20,}|(PASSWORD|SECRET|API_KEY|TOKEN)=[^ $]{6,}' >/dev/null; then
      warn "$img: 빌드 히스토리에 비밀로 보이는 값"; rc=1
    fi
    if docker image inspect "$img" --format '{{range .Config.Env}}{{println .}}{{end}}' \
        | grep -E '^[A-Z0-9_]*(PASSWORD|SECRET|API_KEY|ACCESS_KEY|TOKEN)[A-Z0-9_]*=.+' >/dev/null; then
      warn "$img: 이미지 ENV 에 비밀 키 값"; rc=1
    fi
  done
  return $rc
}

test_stack() { # 격리 테스트 스택: standalone + localdb + test (운영 DB 미사용)
  load_env
  export SB_MODE=standalone SB_LOCALDB=1 SB_TEST=1
  refuse_on_production "test stack"
}

contract() {
  test_stack
  compose up -d --wait --wait-timeout "${SB_WAIT_TIMEOUT:-900}"
  SB_ALLOW_LLM=0 SB_EXPECT=healthy compose run --rm contract-tests
}

e2e() {
  [ "${SB_APPROVE_LLM:-}" = yes ] || die "e2e 는 GPU 추론을 일으킨다 — SB_APPROVE_LLM=yes 로 명시 승인 필요"
  test_stack
  compose up -d --wait --wait-timeout "${SB_WAIT_TIMEOUT:-900}"
  SB_ALLOW_LLM=1 SB_EXPECT=healthy compose run --rm contract-tests
}

fault() {
  [ "${SB_ALLOW_DISRUPTIVE:-}" = yes ] || die "fault 는 테스트 스택 컨테이너를 멈춘다 — SB_ALLOW_DISRUPTIVE=yes 필요"
  test_stack
  [ "$(compose config --format json | "$(sb_python)" -c 'import json,sys;print(json.load(sys.stdin)["name"])')" = studybridge-portable-test ] \
    || die "테스트 프로젝트가 아니다 — 중단"
  compose up -d --wait --wait-timeout "${SB_WAIT_TIMEOUT:-900}"
  log "[503 재현] FastAPI 업스트림 전부 중지 → Spring 이 503 AI_UPSTREAM_UNAVAILABLE 를 내는지"
  compose stop fastapi-primary
  [ "$SB_SECONDARY" = 1 ] && compose stop fastapi-secondary || true
  local rc=0
  SB_ALLOW_LLM=0 SB_EXPECT=upstream_down compose run --rm contract-tests \
    python -m unittest -v test_e2e_learning_mate.StudyMateStream.test_all_upstreams_down_returns_503_json || rc=1
  compose start fastapi-primary
  [ "$SB_SECONDARY" = 1 ] && compose start fastapi-secondary || true
  if [ "$SB_SECONDARY" = 1 ] && [ "${SB_APPROVE_LLM:-}" = yes ]; then
    log "[failover] primary 만 중지 → secondary 로 SSE 가 이어지는지"
    compose stop fastapi-primary
    SB_ALLOW_LLM=1 SB_EXPECT=healthy compose run --rm contract-tests \
      python -m unittest -v test_e2e_learning_mate.StudyMateStream.test_first_event_and_done || rc=1
    compose start fastapi-primary
  fi
  return $rc
}

diagnose() {
  load_env
  log "모드=$SB_MODE gpu=$SB_GPU localdb=$SB_LOCALDB secondary=$SB_SECONDARY"
  compose ps -a --format '{{.Service}}\t{{.State}}\t{{.Health}}\t{{.Status}}' || true
  local fid; fid="$(compose ps -aq fastapi-primary 2>/dev/null || true)"
  if [ -n "$fid" ]; then
    log "fastapi-primary 종료코드/OOM: $(docker inspect "$fid" --format 'exit={{.State.ExitCode}} oom={{.State.OOMKilled}} restarts={{.RestartCount}}')"
    log "fastapi-primary 로그(마지막 80줄, Traceback/ModuleNotFoundError 확인)"
    compose logs --no-color --tail 80 fastapi-primary 2>&1 | sed -E 's/(sk-|tvly-|AKIA)[A-Za-z0-9_-]+/\1<redacted>/g' || true
  fi
  log "Spring 이 보는 업스트림 URL"
  compose exec -T spring sh -c 'env | grep -E "^FASTAPI_(BASE|PRIMARY_BASE|SECONDARY_BASE)_URL="' 2>/dev/null || true
  log "Spring AI 업스트림/503 로그"
  compose logs --no-color --since 2h spring 2>&1 | grep -E 'AI-UPSTREAM|AI-STREAM|AI_UPSTREAM_UNAVAILABLE|503|Connection refused|UnknownHost' | tail -40 || true
}

case "$cmd" in
  static) static ;; config) config ;; health) health ;; deps) deps ;; models) models ;;
  image-scan) image_scan "$@" ;; contract) contract ;; e2e) e2e ;; fault) fault ;; diagnose) diagnose ;;
  *) sed -n '2,13p' "$0"; exit 2 ;;
esac
