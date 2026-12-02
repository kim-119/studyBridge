#!/usr/bin/env bash
# 복원 — portable 설치(새 서버)의 '비어 있는' 대상에만 쓴다. RDS·운영 컨테이너에는 절대 쓰지 않는다.
#   scripts/restore.sh db <db.dump>            # SB_LOCALDB=1 의 postgres 가 비어 있을 때만
#   scripts/restore.sh redis <redis-dump.rdb>  # portable redis 볼륨에 dump.rdb 가 없을 때만(--replace 로 교체, 기존본 보관)
#   scripts/restore.sh models <backup-dir>     # ollama-models.tar / ollama-vision-models.tar → 볼륨, blob sha256 재검증
#   scripts/restore.sh models --pull           # 공식 Ollama 레지스트리에서 pull 후 manifest digest + blob sha256 검증(ADR-0002)
#   scripts/restore.sh hf <backup-dir>         # hf-cache.tar → hf_cache 볼륨 + 파일별 digest 검증
#   scripts/restore.sh hf --pull               # HF 허브에서 고정 revision 다운로드 + 파일별 digest·refs/main 검증(ADR-0002)
#   scripts/restore.sh storage <backup-dir> [--merge]  # storage/<버킷> → MinIO. 버킷이 비어 있을 때만(--merge: 없는 객체만 추가, 덮어쓰기 없음)
#   scripts/restore.sh verify-backup <backup-dir>   # SHA256SUMS 검증만
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
load_env
refuse_on_production "restore"

PROJECT="${COMPOSE_PROJECT_NAME:-studybridge-portable}"
vol() { printf '%s_%s' "$PROJECT" "$1"; }
HELPER_IMAGE="${SB_OLLAMA_IMAGE:-ollama/ollama:0.24.0@sha256:a6149234667efc71d37766d61c1a16f24c33e4cd7a0bf4125c44a7e47e2419c4}"   # tar/sha256sum 이 있는 이미 받아 둔 이미지 재사용
# 오프라인 패키지 설치 PC 에서는 같은 이미지의 studybridge-offline 태그를 쓴다(common.sh local_image_or)
HELPER_IMAGE="$(local_image_or studybridge-offline/ollama:0.24.0 "$HELPER_IMAGE")"

verify_backup() { (cd "$1" && sha256sum -c SHA256SUMS) || die "백업 무결성 실패: $1"; }

# 새 설치 DB 판별: install 이 Spring 을 띄우면 JPA 가 빈 public 테이블을 만들고 관리자(ADMIN_EMAIL) 1명만 넣는다.
# "users 에는 관리자 1명 이하, 그 밖의 public·rag·ai 테이블은 모두 0행"(table_name <> 'users' 기준)일 때만 새 설치로 본다(사용자 데이터가 하나라도 있으면 아님).
is_fresh_install_db() {
  local q users_other others
  q="select count(*) from users where email <> '${ADMIN_EMAIL:-admin@studybridge.com}'"
  users_other="$(compose exec -T postgres psql -U "$DB_USER" -d "$DB_NAME" -Atc "$q" 2>/dev/null)" || return 1
  q="select coalesce(sum((xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', table_schema, table_name), false, true, '')))[1]::text::bigint), 0)
     from information_schema.tables where table_schema in ('public', 'rag', 'ai') and table_type = 'BASE TABLE'
       and not (table_schema = 'public' and table_name = 'users')"
  others="$(compose exec -T postgres psql -U "$DB_USER" -d "$DB_NAME" -Atc "$q" 2>/dev/null)" || return 1
  log "새 설치 판별: 관리자 외 사용자 ${users_other}명, 다른 테이블 행 ${others}개"
  [ "$users_other" = 0 ] && [ "$others" = 0 ]
}

restore_db() {
  local dump="${1:?dump 파일}"
  [ -f "$dump" ] || die "덤프 파일 없음: $dump"
  [ "$SB_LOCALDB" = 1 ] && [ "${DB_HOST:-}" = postgres ] || die "로컬 DB 모드(SB_LOCALDB=1, DB_HOST=postgres)에서만 복원한다 — RDS 보호"
  compose up -d --wait postgres
  local n
  n="$(compose exec -T postgres psql -U "$DB_USER" -d "$DB_NAME" -Atc "select count(*) from information_schema.tables where table_schema='public'")"
  if [ "$n" != 0 ]; then
    is_fresh_install_db       || die "대상 DB 에 이미 테이블 ${n}개와 사용자 데이터가 있다 — 덮어쓰지 않는다(새로 설치한 서버에서 다시 시도)"
    log "데이터 없는 새 설치 DB(테이블 ${n}개, 관리자 행만) — 앱을 멈추고 public 스키마를 비운 뒤 복원한다"
    compose stop spring fastapi-primary fastapi-secondary >/dev/null 2>&1 || true   # stop spring 먼저(재연결·재생성 방지)
    compose exec -T postgres psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$DB_NAME" -c "DROP SCHEMA public CASCADE; CREATE SCHEMA public; DROP SCHEMA IF EXISTS rag CASCADE; DROP SCHEMA IF EXISTS ai CASCADE;"       || die "public 스키마 초기화 실패"
  fi
  compose exec -T postgres psql -U "$DB_USER" -d "$DB_NAME" -c "CREATE EXTENSION IF NOT EXISTS vector"
  compose exec -T postgres pg_restore -U "$DB_USER" -d "$DB_NAME" --no-owner --no-acl --single-transaction < "$dump"     || warn "pg_restore 경고(확장/권한·rag 스키마 중복 메시지는 정상일 수 있음) — 테이블 수 확인"
  log "복원 후 public 테이블: $(compose exec -T postgres psql -U "$DB_USER" -d "$DB_NAME" -Atc "select count(*) from information_schema.tables where table_schema='public'")"
  log "앱 시작(관리자가 없으면 Spring 이 .env ADMIN_EMAIL·ADMIN_INITIAL_PASSWORD 로 생성)"
  "$(dirname "$0")/start.sh"
}

restore_redis() {
  local rdb="${1:?dump.rdb}" replace="${2:-}"
  local cid; compose up -d redis; cid="$(compose ps -q redis)"
  if docker exec "$cid" test -s /data/dump.rdb; then
    [ "$replace" = --replace ] || die "대상 redis 에 dump.rdb 가 있다 — 교체하려면 --replace (기존본은 보관)"
    docker cp "$cid:/data/dump.rdb" "$(dirname "$rdb")/redis-dump.pre-restore.$(date +%s).rdb"
  fi
  compose stop redis
  docker cp "$rdb" "$cid:/data/dump.rdb"
  compose start redis
  log "redis 키 수: $(docker exec "$cid" redis-cli DBSIZE)"
}

untar_into_volume() { # <volume> <tar>
  docker volume create "$1" >/dev/null
  local nonempty
  nonempty="$(MSYS_NO_PATHCONV=1 docker run --rm -v "$1":/dst --entrypoint sh "$HELPER_IMAGE" -c 'ls -A /dst | head -1')"
  [ -z "$nonempty" ] || die "볼륨 $1 이 비어 있지 않다 — 덮어쓰지 않는다"
  MSYS_NO_PATHCONV=1 docker run --rm -v "$1":/dst -v "$(host_path "$(dirname "$2")")":/in:ro --entrypoint tar "$HELPER_IMAGE" \
    -C /dst -xf "/in/$(basename "$2")"
}

verify_blobs() { # 볼륨 안 blob 파일명(sha256-<hex>)과 실제 해시 일치 확인
  MSYS_NO_PATHCONV=1 docker run --rm -v "$1":/m:ro --entrypoint sh "$HELPER_IMAGE" -c '
    bad=0; for f in $(find /m -path "*/blobs/sha256-*" -type f); do
      want=${f##*/sha256-}; got=$(sha256sum "$f" | cut -d" " -f1)
      [ "$want" = "$got" ] || { echo "MISMATCH $f"; bad=1; }
    done; exit $bad' || die "$1 blob 해시 불일치"
}

restore_models() {
  log "도우미 이미지: $HELPER_IMAGE"
  if [ "${1:-}" = --pull ]; then
    compose up -d --wait ollama ollama-vision
    compose exec -T ollama ollama pull "${OLLAMA_MODEL:-qwen3:14b}"
    compose exec -T ollama-vision ollama pull "${VISION_MODEL:-qwen3-vl:4b-instruct}"
    verify_blobs "$(vol ollama_models)"; verify_blobs "$(vol ollama_vision_models)"
  else
    local d="${1:?backup-dir}"; verify_backup "$d"
    # 백업 tar 최상위가 models/ 이든 ./ 이든 볼륨(/root/.ollama) 구조로 맞춘다
    untar_into_volume "$(vol ollama_models)" "$d/ollama-models.tar"
    untar_into_volume "$(vol ollama_vision_models)" "$d/ollama-vision-models.tar"
    verify_blobs "$(vol ollama_models)"; verify_blobs "$(vol ollama_vision_models)"
    compose up -d --wait ollama ollama-vision
  fi
  "$(dirname "$0")/verify.sh" models
}

hf_verify() { # [--download] — FastAPI 이미지(huggingface_hub 포함) 안에서 scripts/lib/hf_restore.py 실행
  local img; img="$(local_image_or "studybridge-offline/fastapi:${SB_FASTAPI_TAG}" "$(image_ref fastapi)")"; log "HF 도우미 이미지: $img"
  docker image inspect "$img" >/dev/null 2>&1 || die "FastAPI 이미지 없음: $img (pull 또는 build 먼저)"
  docker volume create "$(vol hf_cache)" >/dev/null
  MSYS_NO_PATHCONV=1 docker run --rm -v "$(vol hf_cache)":/models/hf -v "$(host_path "$PORTABLE_DIR/scripts/lib")":/sb/lib:ro     -v "$(host_path "$PORTABLE_DIR/MODEL_MANIFEST.json")":/sb/MODEL_MANIFEST.json:ro -e HF_HOME=/models/hf --entrypoint python "$img"     -I /sb/lib/hf_restore.py --manifest /sb/MODEL_MANIFEST.json --hf-home /models/hf "$@" || die "HF 모델 검증 실패"
}

restore_hf() {
  if [ "${1:-}" = --pull ]; then
    hf_verify --download
  else
    local d="${1:?backup-dir}"; verify_backup "$d"
    untar_into_volume "$(vol hf_cache)" "$d/hf-cache.tar"
    MSYS_NO_PATHCONV=1 docker run --rm -v "$(vol hf_cache)":/dst --entrypoint chown "$HELPER_IMAGE" -R 10001:10001 /dst   # FastAPI 비루트
    hf_verify
  fi
}

MC_IMAGE="${SB_MINIO_CLIENT_IMAGE:-cgr.dev/chainguard/minio-client@sha256:955cfc89a3fb595fa4424fbcbc667a3852a49d445c4ce7c67c0bd4a6ac60530e}"
restore_storage() {
  local dir="${1:?backup-dir}" merge="${2:-}" bucket="${AWS_S3_BUCKET:-studybridge-materials}" host
  [ "${SB_MINIO:-0}" = 1 ] || die "SB_MINIO=1(MinIO 모드)에서만"
  verify_backup "$dir"
  [ -d "$dir/storage/$bucket" ] || die "백업에 storage/$bucket 이 없다"
  host="$(cd "$dir/storage" && pwd)"; command -v cygpath >/dev/null 2>&1 && host="$(cygpath -w "$host")"
  # 앱 사용자(버킷 읽기/쓰기) 자격으로, 기존 객체는 절대 덮어쓰지 않는다(mc mirror 기본 동작 = 같은 이름 건너뜀)
  MSYS_NO_PATHCONV=1 docker run --rm --network "${PROJECT}_default" -e MC_CONFIG_DIR=/tmp/.mc \
    -e K="$AWS_ACCESS_KEY_ID" -e S="$AWS_SECRET_ACCESS_KEY" -e B="$bucket" -e MERGE="$merge" -v "$host:/work:ro" \
    --entrypoint /usr/bin/bash "$MC_IMAGE" -c '
      set -e; mc alias set sb http://minio:9000 "$K" "$S" >/dev/null
      n="$(mc ls --recursive "sb/$B" | wc -l)"
      if [ "$n" != 0 ] && [ "$MERGE" != "--merge" ]; then echo "ERROR 버킷 $B 에 객체 $n 개 — 덮어쓰지 않는다(없는 것만 추가하려면 --merge)"; exit 3; fi
      mc mirror --quiet "/work/$B" "sb/$B"
      mc diff "/work/$B" "sb/$B" | wc -l | { read d; echo "백업에만 있는(복원 안 된) 객체 수: $d"; }
      mc du "sb/$B"'
  log "MinIO 복원 완료 — scripts/minio/check-db-keys.sh 로 DB 참조 키 ↔ 객체 대조 권장"
}

what="${1:-}"; shift || true
case "$what" in
  db) restore_db "$@" ;; redis) restore_redis "$@" ;; models) restore_models "$@" ;; hf) restore_hf "$@" ;;
  storage) restore_storage "$@" ;;
  verify-backup) verify_backup "${1:?dir}" ;;
  *) sed -n '2,10p' "$0"; exit 2 ;;
esac
