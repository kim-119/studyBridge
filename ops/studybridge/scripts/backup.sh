#!/usr/bin/env bash
# StudyBridge 백업 — DB(pg_dump -Fc) + 파일 저장소(버킷 객체 mc mirror).   scripts/backup.sh [--db-only]
# 결과물에는 실사용자 데이터가 들어 있다 — 외부 반출·업로드 금지.
. "$(dirname "$0")/lib/common.sh"
check_docker
stamp="$(date +%Y%m%dT%H%M%S)"; out="$SB_ROOT/backups/$stamp"; mkdir -p "$out"
db="$(docker compose -p "$SB_PROJECT" ps -q database | head -1)"; [ -n "$db" ] || die "database 컨테이너가 실행 중이 아니다"
docker exec "$db" sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc --no-owner --no-privileges -f /tmp/sb-backup.dump'
docker cp "$db:/tmp/sb-backup.dump" "$(host_path "$out/db-studybridge.dump")" >/dev/null; docker exec "$db" rm -f /tmp/sb-backup.dump
log "DB 백업: $out/db-studybridge.dump"
if [ "${1:-}" != --db-only ]; then
  # 파일: 버킷 객체만 논리 복사(mc mirror). MinIO 내부 메타(.minio.sys)는 설치마다 달라 백업하지 않는다.
  b="$(env_get AWS_S3_BUCKET)"; mkdir -p "$out/storage"; ua=(); mapfile -t ua < <(user_args)
  docker run --rm "${ua[@]}" --network "${SB_PROJECT}_sb-internal" -e "MC_HOST_sb=http://$(env_get MINIO_ROOT_USER):$(env_get MINIO_ROOT_PASSWORD)@minio:9000"     -v "$(host_path "$out/storage"):/out" "$(env_get SB_IMG_MINIO_CLIENT)" mirror --quiet "sb/$b" "/out/$b" >/dev/null || die "파일 저장소 백업 실패(mc mirror)"
  log "파일 백업: $out/storage/$b ($(find "$out/storage" -type f | wc -l)개)"
fi
(cd "$out" && find . -type f ! -name SHA256SUMS | sed 's|^\./||' | sort | while IFS= read -r f; do sha256sum "$f"; done > SHA256SUMS)
log "완료: $out"
