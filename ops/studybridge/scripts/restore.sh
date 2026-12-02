#!/usr/bin/env bash
# StudyBridge 복원 — scripts/restore.sh --from backups/<시각> | --db <덤프>  [--yes]
# 복원하는 동안 spring·fastapi 를 멈춘다. 기존 DB 내용은 덤프 내용으로 바뀐다(먼저 backup.sh 권장).
. "$(dirname "$0")/lib/common.sh"
check_docker
from=""; dump=""; yes=""
while [ $# -gt 0 ]; do case "$1" in --from) from="$2"; shift 2 ;; --db) dump="$2"; shift 2 ;; --yes) yes=1; shift ;; *) die "알 수 없는 인자: $1" ;; esac; done
storage=""; if [ -n "$from" ]; then dump="$from/db-studybridge.dump"; storage="$from/storage"; [ ! -f "$from/SHA256SUMS" ] || (cd "$from" && sha256sum -c --quiet SHA256SUMS) || die "백업 무결성 불일치"; fi
[ -f "$dump" ] || die "덤프 파일이 없다: $dump"
[ -n "$yes" ] || { read -r -p "현재 DB 를 '$dump' 내용으로 바꾼다. 계속하려면 yes: " a; [ "$a" = yes ] || die "취소"; }
sb_compose stop spring fastapi
db="$(docker compose -p "$SB_PROJECT" ps -q database | head -1)"
docker cp "$(host_path "$dump")" "$db:/tmp/sb-restore.dump" >/dev/null
# vector 확장(슈퍼유저 소유)은 복원 목록에서 제외, 단일 트랜잭션(실패 시 전체 취소)
rc=0; docker exec "$db" sh -c "pg_restore -l /tmp/sb-restore.dump | grep -v -E ' EXTENSION | COMMENT - EXTENSION ' > /tmp/sb-restore.list && pg_restore -U \"\$POSTGRES_USER\" -d \"\$POSTGRES_DB\" --clean --if-exists --no-owner --no-privileges --role=studybridge_app --single-transaction --exit-on-error -L /tmp/sb-restore.list /tmp/sb-restore.dump" || rc=$?
docker exec "$db" rm -f /tmp/sb-restore.dump /tmp/sb-restore.list
[ $rc = 0 ] || die "pg_restore 실패 — 단일 트랜잭션이라 DB 는 복원 전 상태 그대로다(spring·fastapi 는 멈춘 상태)"
# 코드 호환 패치(멱등) → 조회 역할 권한 재적용
for f in /sb-patches/001-code-compat.sql /docker-entrypoint-initdb.d/04-dcl.sql; do
  docker exec "$db" psql -v ON_ERROR_STOP=1 -U "$(env_get DB_ADMIN_USER)" -d "$(env_get DB_NAME)" -q -f "$f" || die "적용 실패: $f"
done
log "DB 복원 완료: $dump"
if [ -n "$storage" ] && [ -d "$storage/$(env_get AWS_S3_BUCKET)" ]; then
  b="$(env_get AWS_S3_BUCKET)"
  docker run --rm --network "${SB_PROJECT}_sb-internal" -e "MC_HOST_sb=http://$(env_get MINIO_ROOT_USER):$(env_get MINIO_ROOT_PASSWORD)@minio:9000"     -v "$(host_path "$(cd "$storage/$b" && pwd)"):/in:ro" "$(env_get SB_IMG_MINIO_CLIENT)" mirror --quiet --overwrite /in "sb/$b" >/dev/null || die "파일 저장소 복원 실패(mc mirror)"
  log "파일 복원 완료: $storage/$b"
fi
sb_compose up -d
wait_healthy database minio fastapi spring tls-proxy || true
log "복원 후 기동 완료 — ./verify.sh 로 점검"
