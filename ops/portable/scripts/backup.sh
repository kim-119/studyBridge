#!/usr/bin/env bash
# 데이터·모델 백업 (읽기 전용 — 원본을 바꾸지 않는다). 결과: backups/<UTC시각>/ + SHA256SUMS
#   scripts/backup.sh db                         # .env 의 DB(RDS 또는 로컬 postgres) pg_dump -Fc
#   scripts/backup.sh redis [--container NAME]   # 마지막 RDB 스냅샷 복사(기본: portable redis / 운영은 --container capstone-redis)
#   scripts/backup.sh models --from-volumes      # portable 설치의 Ollama 볼륨 tar
#   scripts/backup.sh models --from-host TEXT_DIR VISION_DIR
#        예) ai07: --from-host /usr/share/ollama/.ollama/models /home/ai07/ollama-vision/models
#   scripts/backup.sh hf --from-volumes | --from-host ~/.cache/huggingface/hub
#   scripts/backup.sh config                     # .env, config/fastapi.env (권한 600, 외부 반출 금지)
#   scripts/backup.sh storage                    # MinIO 버킷 파일 → backups/<시각>/storage/<버킷>/ (mc mirror, 앱 사용자 읽기 권한, 원본 무변경)
# 대상 디스크 여유를 먼저 확인한다(모델 ≈ 21GB, HF ≈ 1.5GB). 운영 EC2 루트 디스크(여유 ~6GB)에는 모델 백업 금지.
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
load_env

OUT="${SB_BACKUP_DIR:-$PORTABLE_DIR/backups}/$(date -u +%Y%m%dT%H%M%SZ)"
PROJECT="${COMPOSE_PROJECT_NAME:-studybridge-portable}"
vol() { printf '%s_%s' "$PROJECT" "$1"; }

need_space() { # need_space <dir> <GB>
  local avail; avail=$(df -Pk "$1" | awk 'NR==2{print int($4/1024/1024)}')
  [ "$avail" -ge "$2" ] || die "$1 여유 ${avail}GB < 필요 ${2}GB"
}
finish() { (cd "$OUT" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS); log "백업 완료: $OUT"; }

backup_db() {
  mkdir -p "$OUT"; need_space "$OUT" 2
  local envf; envf="$(mktemp)"; chmod 600 "$envf"
  printf 'PGPASSWORD=%s\n' "$DB_PASSWORD" > "$envf"
  if [ "$SB_LOCALDB" = 1 ]; then
    log "로컬 postgres → pg_dump"
    compose exec -T postgres pg_dump -U "$DB_USER" -d "$DB_NAME" -Fc > "$OUT/db-${DB_NAME}.dump"
  else
    log "원격 DB($DB_HOST) → pg_dump (읽기 전용, postgres:16 클라이언트)"
    docker run --rm --env-file "$envf" postgres:16 \
      pg_dump -h "$DB_HOST" -p "${DB_PORT:-5432}" -U "$DB_USER" -d "$DB_NAME" -Fc > "$OUT/db-${DB_NAME}.dump"
  fi
  rm -f "$envf"
  [ -s "$OUT/db-${DB_NAME}.dump" ] || die "덤프가 비어 있다"
}

backup_redis() {
  mkdir -p "$OUT"
  local cname=""
  [ "${1:-}" = --container ] && cname="${2:?컨테이너 이름}"
  [ -n "$cname" ] || cname="$(compose ps -q redis)"
  [ -n "$cname" ] || die "redis 컨테이너 없음"
  # 마지막 스냅샷 파일만 복사 — SAVE/BGSAVE 를 실행하지 않는다(운영 영향 0).
  docker cp "$cname:/data/dump.rdb" "$OUT/redis-dump.rdb"
  log "redis 스냅샷 시각(컨테이너 기준): $(docker exec "$cname" redis-cli LASTSAVE 2>/dev/null || echo '?')"
}

tar_volume() { # tar_volume <volume> <out.tar>
  docker volume inspect "$1" >/dev/null 2>&1 || die "볼륨 없음: $1"
  MSYS_NO_PATHCONV=1 docker run --rm -v "$1":/src:ro -v "$(host_path "$OUT")":/dst --entrypoint tar "$(local_image_or studybridge-offline/ollama:0.24.0 "${SB_OLLAMA_IMAGE:-ollama/ollama:0.24.0@sha256:a6149234667efc71d37766d61c1a16f24c33e4cd7a0bf4125c44a7e47e2419c4}")" \
    -C /src --exclude=./id_ed25519 --exclude=./id_ed25519.pub -cf "/dst/$2" .   # Ollama 노드 키는 백업하지 않는다
}

host_model_files() { # <models_dir> <service> → tar 상대경로 목록(models/...)
  python3 - "$PORTABLE_DIR/MODEL_MANIFEST.json" "$1" "$2" <<'PY'
import json, os, sys
man, root, svc = json.load(open(sys.argv[1], encoding="utf-8")), sys.argv[2], sys.argv[3]
base = os.path.basename(root.rstrip("/"))
for m in man["ollama_models"]:
    if m["service"] != svc or not m.get("required"):
        continue
    fam, tag = m["name"].split(":")
    print(f"{base}/manifests/registry.ollama.ai/library/{fam}/{tag}")
    for d in [m["config_blob"]["digest"]] + [l["digest"] for l in m["layers"]]:
        f = f"{base}/blobs/{d.replace(':', '-')}"
        if not os.path.exists(os.path.join(os.path.dirname(root.rstrip('/')), f)):
            sys.exit(f"blob 없음: {f}")
        print(f)
    # Ollama 0.40+ 는 manifest 자체도 blob(sha256-<tag_digest>)으로 보관한다 — 있으면 함께 담는다.
    td = f"{base}/blobs/{m['tag_digest'].replace(':', '-')}"
    if os.path.exists(os.path.join(os.path.dirname(root.rstrip('/')), td)):
        print(td)
PY
}

backup_models() {
  mkdir -p "$OUT"; need_space "$OUT" 25
  case "${1:-}" in
    --from-volumes)
      tar_volume "$(vol ollama_models)" ollama-models.tar
      tar_volume "$(vol ollama_vision_models)" ollama-vision-models.tar ;;
    --from-host)
      local text="${2:?텍스트 Ollama models 디렉터리}" vision="${3:?비전 Ollama models 디렉터리}"
      # Ollama 볼륨(/root/.ollama) 구조 = models/{manifests,blobs}. MODEL_MANIFEST.json 의 required 모델 파일만 담는다
      # (gemma3:12b 등 미사용 모델 제외 — 용량·재배포 조건).
      host_model_files "$text" ollama > "$OUT/.list-text"
      host_model_files "$vision" ollama-vision > "$OUT/.list-vision"
      tar -C "$(dirname "$text")" -cf "$OUT/ollama-models.tar" -T "$OUT/.list-text"
      tar -C "$(dirname "$vision")" -cf "$OUT/ollama-vision-models.tar" -T "$OUT/.list-vision"
      rm -f "$OUT/.list-text" "$OUT/.list-vision" ;;
    *) die "models --from-volumes | --from-host TEXT_DIR VISION_DIR" ;;
  esac
  cp "$PORTABLE_DIR/MODEL_MANIFEST.json" "$OUT/"
}

backup_hf() {
  mkdir -p "$OUT"; need_space "$OUT" 3
  case "${1:-}" in
    --from-volumes) MSYS_NO_PATHCONV=1 docker run --rm -v "$(vol hf_cache)":/src:ro -v "$(host_path "$OUT")":/dst --entrypoint tar \
                      "$(local_image_or studybridge-offline/ollama:0.24.0 "${SB_OLLAMA_IMAGE:-ollama/ollama:0.24.0@sha256:a6149234667efc71d37766d61c1a16f24c33e4cd7a0bf4125c44a7e47e2419c4}")" -C /src -cf /dst/hf-cache.tar . ;;
    --from-host)
      local hub="${2:?HF hub 디렉터리(~/.cache/huggingface/hub)}"
      # 런타임 모델만(학습용 Qwen3-14B 28GB 등 제외) — MODEL_MANIFEST.json hf_models
      tar -C "$(dirname "$hub")" -cf "$OUT/hf-cache.tar" \
        hub/models--intfloat--multilingual-e5-base hub/models--cross-encoder--ms-marco-MiniLM-L-6-v2 ;;
    *) die "hf --from-volumes | --from-host HUB_DIR" ;;
  esac
}

MC_IMAGE="${SB_MINIO_CLIENT_IMAGE:-cgr.dev/chainguard/minio-client@sha256:955cfc89a3fb595fa4424fbcbc667a3852a49d445c4ce7c67c0bd4a6ac60530e}"
mc_run() { # mc_run <호스트 디렉터리 → /work> <bash 스크립트> — 프로젝트 네트워크에서 minio-client(bash+mc) 실행
  local host="$1" script="$2" uargs=()
  [ "$(uname -s)" = Linux ] && uargs=(--user "$(id -u):$(id -g)")
  command -v cygpath >/dev/null 2>&1 && host="$(cygpath -w "$host")"
  MSYS_NO_PATHCONV=1 docker run --rm "${uargs[@]}" --network "${PROJECT}_default" -e MC_CONFIG_DIR=/tmp/.mc \
    -e K="$AWS_ACCESS_KEY_ID" -e S="$AWS_SECRET_ACCESS_KEY" -e B="${AWS_S3_BUCKET:-studybridge-materials}" \
    -v "$host:/work" --entrypoint /usr/bin/bash "$MC_IMAGE" -c "mc alias set sb http://minio:9000 \"\$K\" \"\$S\" >/dev/null && $script"
}

backup_storage() {
  [ "${SB_MINIO:-0}" = 1 ] || die "SB_MINIO=1(MinIO 모드)에서만 — AWS S3 모드의 파일은 AWS 쪽에서 백업"
  mkdir -p "$OUT/storage"
  need_space "$OUT" 2
  mc_run "$OUT/storage" 'mc mirror --quiet "sb/$B" "/work/$B" && mc ls --recursive "sb/$B" > /work/objects.txt && mc du "sb/$B" > /work/du.txt && mc diff "sb/$B" "/work/$B" > /work/diff.txt; echo "diff_lines=$(wc -l < /work/diff.txt)"'
  [ ! -s "$OUT/storage/diff.txt" ] || die "백업본과 버킷이 다르다: $OUT/storage/diff.txt"
  log "MinIO 버킷 백업: $(cat "$OUT/storage/du.txt") → $OUT/storage"
  finish
}

backup_config() {
  mkdir -p "$OUT"; umask 077
  cp -p "$ENV_FILE" "$OUT/env"
  [ -f "$PORTABLE_DIR/config/fastapi.env" ] && cp -p "$PORTABLE_DIR/config/fastapi.env" "$OUT/fastapi.env"
  chmod 600 "$OUT"/*
  warn "config 백업에는 비밀이 들어 있다 — 외부 업로드/이미지/깃 금지"
}

what="${1:-}"; shift || true
case "$what" in
  db) backup_db ;; redis) backup_redis "$@" ;; models) backup_models "$@" ;; hf) backup_hf "$@" ;; config) backup_config ;; storage) backup_storage ;;
  *) sed -n '2,13p' "$0"; exit 2 ;;
esac
finish
