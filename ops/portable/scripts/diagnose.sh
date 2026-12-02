#!/usr/bin/env bash
# 장애 진단(읽기 전용) — 상태·로그를 모아 흔한 원인을 한국어로 알려준다. 비밀은 마스킹해 state/diagnose-<시각>.txt 로 저장.
#   scripts/diagnose.sh            # 결과 파일을 담당자에게 그대로 전달해도 비밀이 없다(.env 비밀값·토큰·서명 마스킹)
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
EV_PY="$(sb_python)"; export EV_PY
. "$(dirname "$0")/lib/evidence.sh"
load_env
OUT="$STATE_DIR/diagnose-$(date +%Y%m%dT%H%M%S).txt"; mkdir -p "$STATE_DIR"
hint() { printf '  → %s\n' "$*"; }

{
  echo "# StudyBridge 진단 $(date '+%F %T')  mode=$SB_MODE gpu=$SB_GPU localdb=$SB_LOCALDB minio=${SB_MINIO:-0} tls=${SB_TLS:-0} offline=${SB_OFFLINE:-0}"
  echo "## 버전"; docker version --format 'docker {{.Server.Version}}' 2>&1; docker compose version 2>&1
  echo "## 디스크"; df -h "$PORTABLE_DIR" 2>&1 | tail -1
  echo "## 컨테이너"; compose ps -a --format 'table {{.Service}}\t{{.State}}\t{{.Health}}\t{{.Status}}' 2>&1
  echo "## 문제 서비스 로그(마지막 60줄)"
  compose ps -a --format '{{.Service}} {{.State}} {{.Health}}' 2>/dev/null | while read -r svc state health; do
    if [ "$svc" != minio-init ] && { [ "$state" != running ] || { [ -n "$health" ] && [ "$health" != healthy ]; }; }; then
      echo "### $svc ($state/$health)"; compose logs --no-color --tail 60 "$svc" 2>&1
    fi
  done
  echo "## 최근 오류 서명(전체 서비스 마지막 300줄)"
  compose logs --no-color --tail 300 2>&1 | grep -E 'ERROR|Exception|FATAL|denied|refused|allocated|not found|x509|certificate' | tail -40
} 2>&1 | EV_ENV_FILE="$ENV_FILE" _ev_mask > "$OUT"

log "진단 결과: $OUT"
log "자동 판정(해당되는 것만):"
f="$OUT"
grep -q 'port is already allocated\|address already in use' "$f" && { warn "포트 충돌"; hint ".env 의 SB_HTTP_PORT/SB_HTTPS_PORT 변경 후 scripts/start.sh (RECOVERY.md #8)"; }
grep -qi 'pull access denied\|No such image\|manifest unknown' "$f" && { warn "이미지 없음/레지스트리 접근 실패"; hint "scripts/images.sh load <패키지>/images → .env SB_OFFLINE=1 → start (RECOVERY #1·#2)"; }
grep -q 'password authentication failed' "$f" && { warn "DB 비밀번호 불일치"; hint ".env DB_PASSWORD 는 볼륨 최초 생성 때 값과 같아야 한다 — 바꾼 적 있으면 되돌린다 (RECOVERY #4)"; }
grep -qi 'InvalidAccessKeyId\|SignatureDoesNotMatch\|NoSuchBucket' "$f" && { warn "MinIO 자격/버킷 문제"; hint "docker compose up minio-init (멱등) — 버킷·앱 사용자 재생성 (RECOVERY #5)"; }
grep -qi 'file access denied\|permission denied' "$f" && { warn "볼륨 권한 문제"; hint "RECOVERY #6 (MinIO uid 65532 소유권)"; }
grep -qi 'x509\|certificate' "$f" && { warn "인증서 문제"; hint "scripts/server-host.sh show → 주소·SAN 확인, scripts/tls-init.sh (RECOVERY #10·#11)"; }
grep -q 'JWT_SECRET' "$f" && { warn "JWT_SECRET 문제"; hint ".env JWT_SECRET 32바이트 이상(install 이 생성)"; }
grep -qi "model '.*' not found" "$f" && { warn "Ollama 모델 없음"; hint "MODEL_RESTORE.md (온라인 --pull / 오프라인 백업 복원)"; }
grep -q 'AI_UPSTREAM_UNAVAILABLE' "$f" && { warn "AI 서버(FastAPI) 연결 실패"; hint "docker compose logs fastapi-primary — 모델·Ollama 상태 확인"; }
"$PORTABLE_DIR/scripts/healthcheck.sh" >/dev/null 2>&1 && log "헬스체크: 통과" || warn "헬스체크: 실패 항목 있음 — scripts/healthcheck.sh 로 상세 확인"
