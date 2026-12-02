#!/usr/bin/env bash
# 증빙 로그 도우미 — 실제 실행한 명령과 결과(비밀 마스킹)를 단계별 파일로 남긴다. 매뉴얼·보고서 작성용.
#   . scripts/lib/evidence.sh
#   EV_DIR=state/android-integration-YYYYMMDD/logs ev P2-01 "설명" 'docker compose ps -a'
# - 출력은 state/(gitignore) 아래에만 쓴다. 저장소·외부로 업로드하지 않는다.
# - 마스킹: .env 의 비밀 키 값(PASSWORD/SECRET/KEY/TOKEN/DATABASE_URL), JWT(eyJ…), Bearer 토큰, AWS 키/서명 파라미터.
# - 종료 코드는 그대로 돌려준다(EV_ALLOW_FAIL=1 이면 기록만 하고 0).

EV_PORTABLE_DIR="${EV_PORTABLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
EV_DIR="${EV_DIR:-$EV_PORTABLE_DIR/state/evidence-$(date +%Y%m%d)/logs}"
EV_PY="${EV_PY:-python}"

_ev_mask() {
  "$EV_PY" -I -c '
import os, re, sys
secrets = []
env = os.environ.get("EV_ENV_FILE", "")
if env and os.path.isfile(env):
    for line in open(env, encoding="utf-8", errors="replace"):
        m = re.match(r"^([A-Z0-9_]+)=(.*)$", line.rstrip("\r\n"))
        if m and re.search(r"PASSWORD|SECRET|KEY|TOKEN|DATABASE_URL|CREDENTIAL", m.group(1)) and len(m.group(2)) >= 6:
            secrets.append(m.group(2))
pats = [
    (re.compile(r"eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}"), "<jwt>"),
    (re.compile(r"(?i)(bearer\s+)[A-Za-z0-9._~+/=-]{12,}"), r"\1<redacted>"),
    (re.compile(r"(X-Amz-(?:Signature|Credential|Security-Token)=)[^&\s\"]+"), r"\1<redacted>"),
    (re.compile(r"\b(AKIA|ASIA)[A-Z0-9]{16}\b"), "<aws-key-id>"),
    (re.compile(r"\b(sk-|tvly-)[A-Za-z0-9_-]{8,}"), r"\1<redacted>"),
    (re.compile(r"(\"(?:accessToken|refreshToken|password|passwordConfirm)\"\s*:\s*\")[^\"]*"), r"\1<redacted>"),
]
data = sys.stdin.buffer.read().decode("utf-8", "replace")
for s in sorted(set(secrets), key=len, reverse=True):
    data = data.replace(s, "<secret>")
for p, r in pats:
    data = p.sub(r, data)
sys.stdout.buffer.write(data.encode("utf-8"))
'
}

# ev <step-id> <설명> <명령 문자열>
ev() {
  local step="$1" desc="$2" cmd="$3"
  mkdir -p "$EV_DIR"
  local log="$EV_DIR/$step.log" start end rc t0 t1
  start="$(date '+%Y-%m-%dT%H:%M:%S')"; t0=$(date +%s)
  local out; out="$(bash -c "$cmd" 2>&1)"; rc=$?
  t1=$(date +%s); end="$(date '+%Y-%m-%dT%H:%M:%S')"
  {
    echo "# step     : $step — $desc"
    echo "# command  : $cmd"
    echo "# shell    : bash $BASH_VERSION ($(uname -s))"
    echo "# start    : $start  end: $end  elapsed: $((t1 - t0))s"
    echo "# exit code: $rc"
    echo "# ---- stdout+stderr (masked) ----"
    printf '%s\n' "$out"
  } | EV_ENV_FILE="${EV_ENV_FILE:-$EV_PORTABLE_DIR/.env}" _ev_mask > "$log"
  printf '%s\t%s\t%s\t%ss\t%s\n' "$step" "$rc" "$start" "$((t1 - t0))" "$desc" >> "$EV_DIR/_summary.tsv"
  # 콘솔에는 마스킹된 본문(헤더 제외)만 보여준다
  sed -n '7,$p' "$log" | head -n "${EV_HEAD:-80}"
  echo "[ev] $step exit=$rc → $log"
  if [ "${EV_ALLOW_FAIL:-0}" = 1 ]; then return 0; fi
  return $rc
}
