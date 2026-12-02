#!/usr/bin/env bash
# 배포할 Android APK 교체 — scripts/update-apk.sh <apk> <versionCode> <versionName(숫자.숫자[.숫자])> [build-info.json] [릴리스 노트]
. "$(dirname "$0")/lib/common.sh"
apk="${1:?APK 경로}"; vc="${2:?versionCode}"; vn="${3:?versionName}"; bi="${4:-}"; notes="${5:-서버 주소·인증서에 맞춘 재빌드}"
[[ "$vn" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || die "versionName 형식: 숫자.숫자[.숫자]"
[[ "$vc" =~ ^[0-9]+$ ]] || die "versionCode 는 정수"
rel="$SB_ROOT/app/release"
rm -f "$rel"/StudyBridge-*.apk
cp "$apk" "$rel/StudyBridge-latest.apk"; cp "$apk" "$rel/StudyBridge-$vn.apk"; [ -z "$bi" ] || cp "$bi" "$rel/build-info.json"
sha="$(sha256sum "$rel/StudyBridge-latest.apk" | cut -d' ' -f1)"; size="$(wc -c < "$rel/StudyBridge-latest.apk" | tr -d ' ')"
notes_json="$(printf '%s' "$notes" | sed 's/\\/\\\\/g; s/"/\\"/g')"
cat > "$rel/version.json" <<JSON
{
  "platform": "android", "packageName": "kr.co.studybridge.app.portable", "versionCode": $vc, "versionName": "$vn",
  "downloadUrl": "/downloads/android/StudyBridge-latest.apk", "versionedDownloadUrl": "/downloads/android/StudyBridge-$vn.apk",
  "releaseDate": "$(date +%Y-%m-%dT%H:%M:%S%:z)", "releaseNotes": ["$notes_json"], "forceUpdate": false,
  "minimumSupportedVersionCode": 1, "sha256": "$sha", "fileSize": $size
}
JSON
(cd "$rel" && sha256sum $(ls | grep -v SHA256SUMS) > SHA256SUMS)
log "app/release 갱신: $vn (versionCode $vc) sha256 $sha"
sb_compose up -d --force-recreate --no-deps minio-init
log "게시 완료 — /api/app/version 은 최대 30초 캐시 후 새 버전을 보여 준다"
