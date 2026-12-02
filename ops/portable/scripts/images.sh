#!/usr/bin/env bash
# Docker 이미지 오프라인 백업·복원 — 외부 레지스트리(Docker Hub·cgr.dev)가 사라져도 같은 이미지로 실행하기 위함.
#   scripts/images.sh save   [DIR]   # 현재 .env 구성의 모든 이미지를 고정 로컬 태그로 태깅 → 이미지별 docker save → 매니페스트·SHA256SUMS
#   scripts/images.sh verify [DIR]   # SHA256SUMS + tar 내부 manifest(모든 레이어 존재) 검사 — Docker 엔진 불필요
#   scripts/images.sh load   [DIR]   # verify → docker load → 이미지 ID 가 매니페스트와 같은지 확인
# 기본 DIR = ops/portable/images (gitignore). compose.offline.yaml 이 이 고정 태그(studybridge-offline/*)만 쓰고 pull 하지 않는다.
# docker load 는 레지스트리 digest(RepoDigests)를 복원하지 않을 수 있다 → digest 참조 대신 고정 로컬 태그 + 이미지 ID 대조를 쓴다.
# 이미지 백업에는 모델 가중치·DB·MinIO 파일이 들어 있지 않다(scripts/backup.sh 와 models/ 절차로 별도 백업).
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"

cmd="${1:-}"; DIR="${2:-$PORTABLE_DIR/images}"
OFFLINE_NS="studybridge-offline"

# 서비스 → 오프라인 태그. 버전은 원본 태그/릴리스에서 온다(바꾸면 compose.offline.yaml 도 같이 바꾼다).
offline_tag_for() { # offline_tag_for <원본 참조>
  local ref="$1" base tag
  base="${ref%@*}"                       # digest 제거
  case "$base" in
    */studybridge-backend:*)  echo "$OFFLINE_NS/backend:${base##*:}" ;;
    */studybridge-frontend:*) echo "$OFFLINE_NS/frontend:${base##*:}" ;;
    */studybridge-fastapi:*)  echo "$OFFLINE_NS/fastapi:${base##*:}" ;;
    ollama/ollama:*)          echo "$OFFLINE_NS/ollama:${base##*:}" ;;
    pgvector/pgvector:*)      echo "$OFFLINE_NS/pgvector:${base##*:}" ;;
    redis:*)                  echo "$OFFLINE_NS/redis:${base##*:}" ;;
    nginx:*)                  echo "$OFFLINE_NS/nginx:${base##*:}" ;;
    cgr.dev/chainguard/minio) echo "$OFFLINE_NS/minio:RELEASE.2026-11-23T00-10-37Z" ;;
    cgr.dev/chainguard/minio-client) echo "$OFFLINE_NS/minio-client:RELEASE.2025-08-13T08-35-41Z" ;;
    python:*)                 echo "$OFFLINE_NS/python:${base##*:}" ;;
    *) die "오프라인 태그 규칙 없음: $ref" ;;
  esac
}

image_list() {
  load_env
  # 롤백용: 운영 기준 4db38372 와 보안 수정 전 4db38372-s3compat 도 함께 보관
  local extra=("${SB_REGISTRY_NAMESPACE:-kimdohyen}/studybridge-backend:4db38372" "${SB_REGISTRY_NAMESPACE:-kimdohyen}/studybridge-backend:4db38372-s3compat")
  # 패키지 전체 구성(모드 플래그와 무관하게 모든 서비스 이미지 + 테스트 러너)
  SB_MINIO=1 SB_TLS=1 SB_SECONDARY=1 SB_LOCALDB=1 SB_GPU=1 SB_OFFLINE=0 compose config --images
  printf '%s\n' "python:3.12.3-slim-bookworm@sha256:afc139a0a640942491ec481ad8dda10f2c5b753f5c969393b12480155fe15a63" "${extra[@]}"
}

save() {
  mkdir -p "$DIR"
  local manifest="$DIR/images.tsv" tmp; tmp="$(mktemp)"
  printf 'offline_tag\tsource_ref\timage_id\tsize_bytes\tfile\n' > "$tmp"
  local ref tag id size file
  while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    docker image inspect "$ref" >/dev/null 2>&1 || die "로컬에 없는 이미지: $ref (먼저 pull/build)"
    tag="$(offline_tag_for "$ref")"
    id="$(docker image inspect "$ref" --format '{{.Id}}')"
    size="$(docker image inspect "$ref" --format '{{.Size}}')"
    docker tag "$ref" "$tag"
    file="$(echo "$tag" | tr '/:' '__').tar"
    if [ -f "$DIR/$file" ] && grep -q "^$tag	.*	$id	" "$DIR/images.tsv" 2>/dev/null; then
      log "유지(같은 이미지 ID 백업 있음): $file"
    else
      log "docker save $tag → $file ($((size / 1048576)) MiB)"
      docker save -o "$DIR/$file.partial" "$tag"
      mv "$DIR/$file.partial" "$DIR/$file"
    fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$tag" "$ref" "$id" "$size" "$file" >> "$tmp"
  done < <(image_list | sort -u)
  mv "$tmp" "$manifest"
  (cd "$DIR" && sha256sum *.tar images.tsv > SHA256SUMS)
  log "완료: $DIR (매니페스트 images.tsv, 체크섬 SHA256SUMS)"
  cat "$manifest"
}

verify() {
  [ -f "$DIR/SHA256SUMS" ] || die "SHA256SUMS 없음: $DIR"
  (cd "$DIR" && sha256sum -c --quiet SHA256SUMS) || die "체크섬 불일치 — 손상된 백업"
  log "SHA-256 일치: $(wc -l < "$DIR/SHA256SUMS")개 파일"
  local f
  for f in "$DIR"/*.tar; do
    python -I - "$f" <<'PY' || die "tar 구조 오류: $f"
import json, sys, tarfile
t = tarfile.open(sys.argv[1])
names = set(t.getnames())
m = json.load(t.extractfile("manifest.json"))
missing = [l for e in m for l in e.get("Layers", []) + [e["Config"]] if l not in names]
tags = [x for e in m for x in (e.get("RepoTags") or [])]
if missing or not tags:
    print("missing", missing[:3], "tags", tags); sys.exit(1)
print(f"  ok {sys.argv[1].rsplit('/', 1)[-1]}: tags={tags} layers={sum(len(e['Layers']) for e in m)}")
PY
  done
}

load() {
  verify
  local tag ref id size file got
  while IFS=$'\t' read -r tag ref id size file; do
    [ "$tag" = offline_tag ] && continue
    if [ "$(docker image inspect "$tag" --format '{{.Id}}' 2>/dev/null)" = "$id" ]; then
      log "이미 있음(이미지 ID 일치) — 건너뜀: $tag"; continue   # 재실행(멱등) 시 8GB 재적재 방지
    fi
    log "docker load $file"
    docker load -i "$DIR/$file" | tail -1
    got="$(docker image inspect "$tag" --format '{{.Id}}')"
    [ "$got" = "$id" ] || die "이미지 ID 불일치 $tag: 기대 $id / 실제 $got"
  done < "$DIR/images.tsv"
  log "모든 이미지 ID 일치 — SB_OFFLINE=1 로 compose.offline.yaml 사용 가능"
}

case "$cmd" in
  save) save ;;
  verify) verify ;;
  load) load ;;
  list) image_list | sort -u | while IFS= read -r r; do [ -n "$r" ] && printf '%s\t%s\n' "$(offline_tag_for "$r")" "$r"; done ;;
  *) sed -n '2,8p' "$0"; exit 2 ;;
esac
