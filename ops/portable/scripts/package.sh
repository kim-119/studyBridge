#!/usr/bin/env bash
# 인수인계 배포 패키지 조립(재현 가능) — 커밋된 소스만 사용(git archive/bundle), 비밀·인증서 개인키·실데이터는 넣지 않는다.
#   scripts/package.sh <출력 폴더> [--android-repo <Android 저장소>] [--android-ref feature/android-portable]
#                      [--sample-backup <backups/시각 폴더(합성 데이터)>] [--apk <APK>] [--evidence <state/<작업>-날짜 폴더>]
# 결과 구조:
#   studybridge/      저장소 HEAD 스냅샷(backend·fastapi·frontend·ops/portable)   android-source/  Android 브랜치 스냅샷
#   source-history/   git bundle(전체 변경 이력) + 커밋 목록                       images/          오프라인 이미지(tar + images.tsv + SHA256SUMS)
#   database/sample/  합성 샘플 DB 덤프(공개 가능)                                 storage-backup/sample/  합성 샘플 파일
#   models/           모델 가중치 미포함 안내 + MODEL_MANIFEST.json                 android/         참고용 APK + build-info
#   manual-materials/ 매뉴얼 반영 자료(명령·실행 로그·실제 화면·설정 파일)   licenses/  docs/  reports/  checksums/SHA256SUMS(전체)
# 학교 내부 인수인계 데이터(운영 DB 덤프·운영 파일·.env·tls/ca.key)는 이 패키지에 넣지 않는다 — 별도 보안 매체로 전달.
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"
OUT="${1:?출력 폴더}"; shift
ANDROID_REPO=""; ANDROID_REF="feature/android-portable"; SAMPLE=""; APK=""; EVIDENCE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --android-repo) ANDROID_REPO="$2"; shift 2 ;; --android-ref) ANDROID_REF="$2"; shift 2 ;;
    --sample-backup) SAMPLE="$2"; shift 2 ;; --apk) APK="$2"; shift 2 ;; --evidence) EVIDENCE="$2"; shift 2 ;;
    *) die "알 수 없는 인자: $1" ;;
  esac
done
[ -z "$(git -C "$REPO_DIR" status --porcelain)" ] || die "저장소에 커밋되지 않은 변경이 있다 — 커밋 후 패키징(커밋된 소스만 담는다)"
[ ! -e "$OUT" ] || [ -z "$(ls -A "$OUT")" ] || die "출력 폴더가 비어 있지 않다: $OUT (덮어쓰지 않는다)"
mkdir -p "$OUT"/{studybridge,android-source,source-history,images,database/sample,storage-backup/sample,models,android,licenses,docs,reports,checksums}
head="$(git -C "$REPO_DIR" rev-parse --short=8 HEAD)"; branch="$(git -C "$REPO_DIR" rev-parse --abbrev-ref HEAD)"

log "소스 스냅샷($branch@$head)"
git -C "$REPO_DIR" archive --format=tar HEAD | tar -C "$OUT/studybridge" -xf -
git -C "$REPO_DIR" bundle create "$OUT/source-history/studybridge-${branch//\//_}.bundle" "$branch" 2>/dev/null
git -C "$REPO_DIR" log --oneline -40 > "$OUT/source-history/studybridge-commits.txt"
if [ -n "$ANDROID_REPO" ]; then
  a_head="$(git -C "$ANDROID_REPO" rev-parse --short=8 "$ANDROID_REF")"
  log "Android 소스 스냅샷($ANDROID_REF@$a_head)"
  git -C "$ANDROID_REPO" archive --format=tar "$ANDROID_REF" | tar -C "$OUT/android-source" -xf -
  git -C "$ANDROID_REPO" bundle create "$OUT/source-history/android-${ANDROID_REF//\//_}.bundle" "$ANDROID_REF" 2>/dev/null
  git -C "$ANDROID_REPO" log --oneline -15 "$ANDROID_REF" > "$OUT/source-history/android-commits.txt"
fi

log "이미지 백업 복사(검증 후)"
"$PORTABLE_DIR/scripts/images.sh" verify "$PORTABLE_DIR/images" >/dev/null
cp "$PORTABLE_DIR"/images/*.tar "$PORTABLE_DIR/images/images.tsv" "$PORTABLE_DIR/images/SHA256SUMS" "$OUT/images/"

if [ -n "$SAMPLE" ]; then
  log "합성 샘플 데이터(공개용): $SAMPLE"
  (cd "$SAMPLE" && sha256sum -c --quiet SHA256SUMS) || die "샘플 백업 무결성 실패"
  cp "$SAMPLE"/db-*.dump "$OUT/database/sample/" 2>/dev/null || true
  [ -d "$SAMPLE/storage" ] && cp -r "$SAMPLE/storage/." "$OUT/storage-backup/sample/"
fi
cp "$PORTABLE_DIR/MODEL_MANIFEST.json" "$PORTABLE_DIR/MODEL_RESTORE.md" "$OUT/models/"
if [ -n "$APK" ]; then cp "$APK" "${APK%.apk}.build-info.json" "$OUT/android/" 2>/dev/null || cp "$APK" "$OUT/android/"; fi
cp "$PORTABLE_DIR/licenses/README.md" "$OUT/licenses/"
for d in ANDROID_INTEGRATION.md FINAL_REPORT.md AWS_DEPENDENCIES.md RECOVERY.md SECURITY_ROTATION.md MODEL_RESTORE.md INSTALL_MANUAL_NOTES.md USER_MANUAL_NOTES.md BACKEND_CVE_REVIEW.md; do
  [ -f "$PORTABLE_DIR/$d" ] && cp "$PORTABLE_DIR/$d" "$OUT/docs/"
done
cp -r "$PORTABLE_DIR/docs/adr" "$OUT/docs/adr"
cp "$PORTABLE_DIR/PACKAGE_README.md" "$OUT/README.md"
if [ -n "$EVIDENCE" ]; then
  log "실행 증빙(마스킹 로그·테스트 JSON·실제 화면)"
  mkdir -p "$OUT/reports/logs" "$OUT/reports/json" "$OUT/reports/screenshots"
  cp "$EVIDENCE"/logs/*.log "$EVIDENCE"/logs/_summary.tsv "$OUT/reports/logs/"
  cp "$EVIDENCE"/reports/*full*.json "$EVIDENCE"/reports/*persist*.json "$OUT/reports/json/" 2>/dev/null || true
  for d in "$EVIDENCE"/screenshots*; do [ -d "$d" ] && cp -r "$d" "$OUT/reports/screenshots/"; done
fi

log "매뉴얼 반영 자료(manual-materials)"
M="$OUT/manual-materials"; mkdir -p "$M/install/evidence" "$M/usage/screenshots" "$M/config/nginx" "$M/config/android-profiles"
cp "$PORTABLE_DIR/manual/README.md" "$M/README.md"
cp "$PORTABLE_DIR/INSTALL_MANUAL_NOTES.md" "$M/install/"; cp "$PORTABLE_DIR/USER_MANUAL_NOTES.md" "$M/usage/"
cp "$PORTABLE_DIR/.env.example" "$PORTABLE_DIR"/compose*.yaml "$PORTABLE_DIR/MODEL_MANIFEST.json" "$PORTABLE_DIR"/config/*.example "$M/config/"   # 예시만(.env·fastapi.env 제외)
cp "$PORTABLE_DIR"/docker/nginx/*.template "$M/config/nginx/"; cp "$PORTABLE_DIR"/android/profiles/*.env "$M/config/android-profiles/"
if [ -n "$APK" ] && [ -f "${APK%.apk}.build-info.json" ]; then cp "${APK%.apk}.build-info.json" "$M/config/apk-build-info.example.json"; fi
if [ -n "$EVIDENCE" ]; then
  for p in S11 S9 S14 S4 S15 P11 S13; do cp "$EVIDENCE"/logs/"$p"-*.log "$M/install/evidence/" 2>/dev/null || true; done
  for d in "$EVIDENCE"/screenshots*; do [ -d "$d" ] && cp -r "$d" "$M/usage/screenshots/"; done
fi

# 안전 점검: 비밀·개인키가 섞이지 않았는지
if find "$OUT" -name '.env' -o -name '*.key' -o -name 'fastapi.env' | grep -q .; then die "패키지에 .env/개인키가 들어갔다 — 중단"; fi
if grep -rlE 'BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY' "$OUT" --include='*' 2>/dev/null | grep -vE '\.tar$|\.bundle$|\.apk$' | grep -q .; then die "개인키 문자열 발견 — 중단"; fi

{
  echo "# PACKAGE_MANIFEST — StudyBridge 인수인계 패키지"; echo
  echo "* 생성: $(date '+%F %T') · 소스 \`$branch@$head\`${ANDROID_REPO:+ · Android \`$ANDROID_REF@$a_head\`}"
  echo "* **AI 모델 가중치 미포함** · \`.env\`/인증서 개인키/운영 데이터 미포함"; echo
  echo "| 폴더 | 용량 | 파일 수 |"; echo "|---|---|---|"
  for d in "$OUT"/*/; do [ "$(basename "$d")" = checksums ] && continue; echo "| \`$(basename "$d")\` | $(du -sh "$d" | cut -f1) | $(find "$d" -type f | wc -l) |"; done
  echo; echo "## Docker 이미지(images/images.tsv)"; echo
  echo "| 오프라인 태그 | 원본 참조 | 이미지 ID | tar SHA-256(앞 16자) |"; echo "|---|---|---|---|"
  tail -n +2 "$OUT/images/images.tsv" | while IFS=$'\t' read -r tag ref id _ file; do
    echo "| \`$tag\` | \`$ref\` | \`${id:0:19}…\` | \`$(awk -v f="$file" '$2==f || $2=="*"f {print substr($1,1,16)}' "$OUT/images/SHA256SUMS")\` |"
  done
  for f in "$OUT"/android/*.apk; do
    [ -f "$f" ] && { echo; echo "## Android APK"; echo; echo "* \`android/$(basename "$f")\` SHA-256 \`$(sha256sum "$f" | cut -d' ' -f1)\`"; }
  done
  echo; echo "## 샘플 데이터(합성)"; echo
  echo "* DB: $(ls "$OUT/database/sample" | tr '\n' ' ')· 파일: $(find "$OUT/storage-backup/sample" -type f | wc -l)개"
} > "$OUT/PACKAGE_MANIFEST.md"
(cd "$OUT" && find . -type f ! -path './checksums/*' -print0 | sort -z | xargs -0 sha256sum > checksums/SHA256SUMS)
log "패키지 완료: $OUT ($(du -sh "$OUT" | cut -f1), 파일 $(wc -l < "$OUT/checksums/SHA256SUMS")개, 소스 $branch@$head)"
