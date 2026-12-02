# (준비만 — TURN 자격증명 제거된 APK 가 생긴 뒤에만 사용) 특정 서버용 APK 를 담은 app 이미지.
#   APK 는 빌드 때 서버 주소·CA 가 고정되므로 이 이미지는 "그 서버 전용"이다(일반 배포용은 APK 를 마운트하는 app-r20261202).
# 절차(docs/TURN_CREDENTIAL_REMEDIATION.md §4.4):
#   1) 새 APK + version.json + SHA256SUMS + build-info.json 을 app/release/ 에 둔다(scripts/update-apk.ps1)
#   2) docker build -f docker/app-with-apk.Dockerfile -t kimdohyen/studybridge:app-<버전>-apk .
#   3) docker save → tools/release_gate.py(옛 TURN 값 0건) 통과 → 보안 검사 → 승인 → push
FROM kimdohyen/studybridge:app-r20261202
LABEL org.opencontainers.image.description="StudyBridge APK download server with bundled server-specific APK"
COPY app/release/ /srv/files/downloads/android/
