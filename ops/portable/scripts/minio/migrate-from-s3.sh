#!/usr/bin/env bash
# 운영 AWS S3 → Portable MinIO 파일 이전(1회성, 읽기 전용 원본).
#   SRC_AWS_ACCESS_KEY_ID=… SRC_AWS_SECRET_ACCESS_KEY=… scripts/minio/migrate-from-s3.sh [--dry-run]
# - SQL 덤프(restore.sh db)만으로는 파일이 복원되지 않는다. DB 에는 객체 키만 있고 실제 파일은 S3 에 있다.
# - 원본 S3 는 읽기만 한다: mc mirror 에 --remove/--overwrite 를 쓰지 않는다. 원본 자격은 읽기 전용 IAM 정책을 권장
#   (s3:ListBucket, s3:GetObject). 운영 S3 삭제·변경 금지.
# - 키를 그대로 유지한다(DB 의 materials.s3_file_url, planners.s3_key 등 값 = MinIO 객체 키) → DB 수정 불필요.
# - 끝나면 scripts/minio/check-db-keys.sh 로 DB 가 참조하는 키가 전부 MinIO 에 있는지 대조한다.
# 환경변수: SRC_S3_ENDPOINT(기본 https://s3.<AWS_REGION>.amazonaws.com), SRC_S3_BUCKET(기본 AWS_S3_BUCKET), SRC_AWS_REGION
set -euo pipefail
. "$(dirname "$0")/../lib/common.sh"
load_env
refuse_on_production "migrate-from-s3"
[ "${SB_MINIO:-0}" = 1 ] || die "SB_MINIO=1(MinIO 모드)에서만"
: "${SRC_AWS_ACCESS_KEY_ID:?원본 S3 읽기 전용 자격(SRC_AWS_ACCESS_KEY_ID) 필요}" "${SRC_AWS_SECRET_ACCESS_KEY:?SRC_AWS_SECRET_ACCESS_KEY 필요}"
DST_BUCKET="${AWS_S3_BUCKET:-studybridge-materials}"
SRC_BUCKET="${SRC_S3_BUCKET:-$DST_BUCKET}"
SRC_ENDPOINT="${SRC_S3_ENDPOINT:-https://s3.${SRC_AWS_REGION:-${AWS_REGION:-ap-northeast-2}}.amazonaws.com}"
DRY="${1:-}"
PROJECT="${COMPOSE_PROJECT_NAME:-studybridge-portable}"
MC_IMAGE="${SB_MINIO_CLIENT_IMAGE:-cgr.dev/chainguard/minio-client@sha256:955cfc89a3fb595fa4424fbcbc667a3852a49d445c4ce7c67c0bd4a6ac60530e}"
OUT="$STATE_DIR/s3-migration-$(date -u +%Y%m%dT%H%M%SZ)"; mkdir -p "$OUT"
host="$OUT"; command -v cygpath >/dev/null 2>&1 && host="$(cygpath -w "$OUT")"

log "원본 $SRC_ENDPOINT/$SRC_BUCKET → 대상 MinIO $DST_BUCKET ${DRY:+(드라이런)}"
MSYS_NO_PATHCONV=1 docker run --rm --network "${PROJECT}_default" -e MC_CONFIG_DIR=/tmp/.mc \
  -e SK="$SRC_AWS_ACCESS_KEY_ID" -e SS="$SRC_AWS_SECRET_ACCESS_KEY" -e SE="$SRC_ENDPOINT" -e SB="$SRC_BUCKET" \
  -e DK="$AWS_ACCESS_KEY_ID" -e DS="$AWS_SECRET_ACCESS_KEY" -e DB="$DST_BUCKET" -e DRY="$DRY" \
  -v "$host:/work" --entrypoint /usr/bin/bash "$MC_IMAGE" -c '
    set -euo pipefail
    mc alias set src "$SE" "$SK" "$SS" >/dev/null
    mc alias set dst http://minio:9000 "$DK" "$DS" >/dev/null
    mc ls --recursive "src/$SB" > /work/source-objects.txt
    echo "원본 객체 수: $(wc -l < /work/source-objects.txt)"; mc du "src/$SB"
    if [ "$DRY" = "--dry-run" ]; then mc mirror --dry-run "src/$SB" "dst/$DB" | tail -5; exit 0; fi
    mc mirror --preserve "src/$SB" "dst/$DB" > /work/mirror.log 2>&1 || { tail -20 /work/mirror.log; exit 4; }
    mc diff "src/$SB" "dst/$DB" > /work/diff.txt || true
    echo "원본과 다른/누락 객체 수: $(wc -l < /work/diff.txt)"; mc du "dst/$DB"'
log "기록: $OUT (source-objects.txt, mirror.log, diff.txt). 다음: scripts/minio/check-db-keys.sh"
