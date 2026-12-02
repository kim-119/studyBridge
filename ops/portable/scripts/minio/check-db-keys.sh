#!/usr/bin/env bash
# DB 가 참조하는 파일 키 ↔ MinIO 객체 대조(읽기 전용). SQL 덤프 복원·S3 이전 뒤 "어떤 파일이 빠졌는지"를 보고한다.
#   scripts/minio/check-db-keys.sh            # 결과: state/db-key-check-<시각>/{db-keys.txt,objects.txt,missing.txt}
# 대상 컬럼(엔티티 기준, 2026-12-01): materials.s3_file_url, planners.s3_key, review_notes.s3_key, study_journals.s3_key,
#   blogs.pdf_s3_key·image_s3_key, group_studies.cover_image_key, group_study_materials.s3key(실제 컬럼명, 밑줄 없음), users.photo_url(http 로 시작하는 외부 URL 제외)
set -euo pipefail
. "$(dirname "$0")/../lib/common.sh"
load_env
[ "${SB_MINIO:-0}" = 1 ] && [ "${SB_LOCALDB:-0}" = 1 ] || die "SB_MINIO=1 + SB_LOCALDB=1 구성에서만"
OUT="$STATE_DIR/db-key-check-$(date -u +%Y%m%dT%H%M%SZ)"; mkdir -p "$OUT"
PROJECT="${COMPOSE_PROJECT_NAME:-studybridge-portable}"
MC_IMAGE="${SB_MINIO_CLIENT_IMAGE:-cgr.dev/chainguard/minio-client@sha256:955cfc89a3fb595fa4424fbcbc667a3852a49d445c4ce7c67c0bd4a6ac60530e}"
SQL="select s3_file_url from materials where s3_file_url is not null and s3_file_url <> ''
union select s3_key from planners where s3_key is not null and s3_key <> ''
union select s3_key from review_notes where s3_key is not null and s3_key <> ''
union select s3_key from study_journals where s3_key is not null and s3_key <> ''
union select pdf_s3_key from blogs where pdf_s3_key is not null and pdf_s3_key <> ''
union select image_s3_key from blogs where image_s3_key is not null and image_s3_key <> ''
union select cover_image_key from group_studies where cover_image_key is not null and cover_image_key <> ''
union select s3key from group_study_materials where s3key is not null and s3key <> ''
union select photo_url from users where photo_url is not null and photo_url <> '' and photo_url not like 'http%'"
compose exec -T postgres psql -U "$DB_USER" -d "$DB_NAME" -At -c "$SQL" | tr -d '\r' | sort -u > "$OUT/db-keys.txt"
MSYS_NO_PATHCONV=1 docker run --rm --network "${PROJECT}_default" -e MC_CONFIG_DIR=/tmp/.mc \
  -e K="$AWS_ACCESS_KEY_ID" -e S="$AWS_SECRET_ACCESS_KEY" -e B="${AWS_S3_BUCKET:-studybridge-materials}" \
  --entrypoint /usr/bin/bash "$MC_IMAGE" -c 'mc alias set sb http://minio:9000 "$K" "$S" >/dev/null && mc ls --recursive --json "sb/$B"' \
  | python -I -c 'import sys,json; [print(json.loads(l)["key"]) for l in sys.stdin if l.strip()]' | tr -d '\r' | sort -u > "$OUT/objects.txt"   # Windows python 은 CRLF 출력
comm -23 "$OUT/db-keys.txt" "$OUT/objects.txt" > "$OUT/missing.txt"
log "DB 참조 키 $(wc -l < "$OUT/db-keys.txt")개 / MinIO 객체 $(wc -l < "$OUT/objects.txt")개 / 누락 $(wc -l < "$OUT/missing.txt")개 → $OUT"
if [ -s "$OUT/missing.txt" ]; then
  warn "누락 파일(신규 업로드는 정상 동작, 아래 기존 파일만 열리지 않음):"; head -20 "$OUT/missing.txt" >&2; exit 1
fi
