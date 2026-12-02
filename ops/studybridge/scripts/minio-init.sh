#!/usr/bin/bash
# MinIO 초기화 — 멱등(재실행해도 기존 객체·버킷은 그대로). compose.yaml 의 minio-init 서비스가 실행한다.
# 원본: ops/portable/scripts/minio/minio-init.sh + 7) Android 릴리스 메타데이터 게시(통합 배포 추가분)
# 실행 환경: Chainguard minio-client 이미지(bash + mc + coreutils, grep·sh 없음) → bash 내장 기능과 mc 만 쓴다.
#   1) 버킷 생성(있으면 유지)  2) 익명 접근 차단  3) 앱 전용 정책(이 버킷만)  4) 앱 사용자 생성/비밀번호 동기화 + 정책 연결
#   5) (선택) 버킷 용량 쿼터  6) 상태 요약
set -euo pipefail
export MC_CONFIG_DIR=/tmp/.mc

log() { printf '[minio-init] %s\n' "$*"; }
fail() { printf '[minio-init] ERROR %s\n' "$*" >&2; exit 1; }

: "${MINIO_ROOT_USER:?}" "${MINIO_ROOT_PASSWORD:?}" "${SB_S3_BUCKET:?}" "${SB_S3_APP_ACCESS_KEY:?}" "${SB_S3_APP_SECRET_KEY:?}"
[ "$SB_S3_APP_ACCESS_KEY" != "$MINIO_ROOT_USER" ] || fail "앱 사용자(AWS_ACCESS_KEY_ID)는 MinIO 루트 사용자와 달라야 한다"
[ "${#SB_S3_APP_SECRET_KEY}" -ge 8 ] || fail "AWS_SECRET_ACCESS_KEY 는 8자 이상이어야 한다"

mc alias set sb http://minio:9000 "$MINIO_ROOT_USER" "$MINIO_ROOT_PASSWORD" >/dev/null
mc ready sb >/dev/null
log "MinIO 연결 OK"

mc mb --ignore-existing "sb/${SB_S3_BUCKET}" >/dev/null
log "버킷 ${SB_S3_BUCKET}: 존재 확인/생성"

mc anonymous set none "sb/${SB_S3_BUCKET}" >/dev/null
log "익명 접근: none (presigned URL 로만 다운로드)"

policy=/tmp/studybridge-app-policy.json
cat > "$policy" <<JSON
{
  "Version": "2012-10-17",
  "Statement": [
    {"Effect": "Allow", "Action": ["s3:GetBucketLocation", "s3:ListBucket"], "Resource": ["arn:aws:s3:::${SB_S3_BUCKET}"]},
    {"Effect": "Allow", "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"],
     "Resource": ["arn:aws:s3:::${SB_S3_BUCKET}/*"]}
  ]
}
JSON
mc admin policy create sb studybridge-app "$policy" >/dev/null
log "정책 studybridge-app: 이 버킷 객체 읽기/쓰기/삭제만"

mc admin user add sb "$SB_S3_APP_ACCESS_KEY" "$SB_S3_APP_SECRET_KEY" >/dev/null
info="$(mc admin user info sb "$SB_S3_APP_ACCESS_KEY" --json)"
if [[ "$info" != *'"studybridge-app"'* ]]; then
  mc admin policy attach sb studybridge-app --user "$SB_S3_APP_ACCESS_KEY" >/dev/null
fi
log "앱 사용자: 생성/비밀번호 동기화 + 정책 연결 확인"

if [ -n "${SB_S3_BUCKET_QUOTA:-}" ]; then
  mc quota set "sb/${SB_S3_BUCKET}" --size "$SB_S3_BUCKET_QUOTA" >/dev/null
  log "버킷 쿼터: ${SB_S3_BUCKET_QUOTA}"
fi

# 7) Android 릴리스 게시(app/release → android/). Spring /api/app/version 이 android/latest/version.json 을 읽는다.
#    APK 다운로드는 app 컨테이너(/downloads/android/)가 직접 제공하지만, Spring 의 /api/app/downloads/... 경로도 같은 파일을 가리키도록 함께 올린다.
rel=/sb/release
if [ -f "$rel/version.json" ] && [ -f "$rel/StudyBridge-latest.apk" ]; then
  json="$(<"$rel/version.json")"
  if [[ "$json" =~ \"versionName\"[[:space:]]*:[[:space:]]*\"([0-9]+\.[0-9]+(\.[0-9]+)?)\" ]]; then
    ver="${BASH_REMATCH[1]}"
    mc cp --quiet --attr "Cache-Control=public, max-age=31536000, immutable" "$rel/StudyBridge-latest.apk" "sb/${SB_S3_BUCKET}/android/releases/StudyBridge-${ver}.apk" >/dev/null
    mc cp --quiet "$rel/version.json" "sb/${SB_S3_BUCKET}/android/releases/StudyBridge-${ver}.json" >/dev/null
    mc cp --quiet --attr "Cache-Control=no-cache" "$rel/StudyBridge-latest.apk" "sb/${SB_S3_BUCKET}/android/latest/StudyBridge-latest.apk" >/dev/null
    # 메타데이터는 맨 마지막(원본 릴리스 절차와 같은 순서 — APK 가 먼저 있어야 한다)
    mc cp --quiet --attr "Cache-Control=no-store" "$rel/version.json" "sb/${SB_S3_BUCKET}/android/latest/version.json" >/dev/null
    log "Android 릴리스 게시: versionName=${ver} → android/latest/version.json"
  else
    fail "app/release/version.json 의 versionName 형식 오류(숫자.숫자[.숫자])"
  fi
else
  log "Android 릴리스 없음(app/release/version.json·StudyBridge-latest.apk) — /api/app/version 은 404 NO_RELEASE"
fi

log "익명 정책: $(mc anonymous get "sb/${SB_S3_BUCKET}")"
log "사용량: $(mc du "sb/${SB_S3_BUCKET}")"
log "완료"
