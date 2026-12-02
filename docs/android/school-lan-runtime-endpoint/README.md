# 학교 LAN 용 Android 런타임 서버 주소 입력 패치 (미적용 보존본)

* 원본: `C:\Users\YJU\Desktop\StudyBridge_Android_로컬 코드.zip` (2026-12-02 16:14, SHA-256 `9e12822c…0fa9`)
* 기반 커밋: `e17b4b44`(`feature/android-portable`, `BASE_COMMIT.txt`) — local-main 에 `git apply --check` 로 깨끗하게 적용됨을 확인
* 변경 파일: `android/app/build.gradle`, `frontend/src/mobile/MobileBoot.jsx`, `frontend/src/mobile/screens/auth/LoginScreen.jsx`, `frontend/vite.mobile.config.js` (+236 / −6)

## 무엇을 하는 패치인가
Portable APK 에서 앱을 실행하거나 로그인할 때 **서버 주소(HTTPS IP:포트)를 직접 입력**하게 합니다. 입력한 주소는 `/api/app/version` 의 `packageName` 으로 StudyBridge 서버인지 확인한 뒤 `localStorage` 에 저장합니다. 사설 CA 를 APK 에 넣지 않은 경우에는 사용자 설치 CA(`user`)를 신뢰합니다.

## local-main 에 적용하지 않은 이유
1. 학교 서브넷 `10.30.4.x` 가 정규식으로 고정되어 있고, 기본값이 `https://10.30.4.166:8443` 입니다. 인수인계 요구사항("AI·서버 주소를 학교 장비에 하드코딩하지 않는다")과 맞지 않습니다.
2. `trust-anchors` 에 `user` 인증서를 넣으면, 기기에 사용자가 설치한 모든 CA 를 신뢰하게 됩니다. 범위가 넓어 MITM 위험이 커집니다.
3. 이 패치를 실제 기기에서 검증한 기록이 없습니다.

## 쓰고 싶다면
* 서브넷 정규식과 기본 주소를 빌드 변수(예: `-PstudybridgeAllowedHosts`)로 바꿉니다.
* `user` CA 대신 기존 portable 빌드처럼 사설 CA 를 APK 에 포함하는 방식을 유지합니다.
* 적용: `git apply docs/android/school-lan-runtime-endpoint/android-changes.patch` → `ops/portable/android/build-apk.sh` 로 재빌드 → 실기기 검증
