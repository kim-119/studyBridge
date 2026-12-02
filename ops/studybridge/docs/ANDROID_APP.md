# Android 앱 — 배포 서버(app 컨테이너)와 설치

## 1. 실제 구조(조사 결과)
* Android 앱은 **APK** 다(Capacitor WebView). 웹 번들은 같은 frontend 프로젝트의 모바일 진입점(`src/mobile/main.jsx`, HashRouter, `vite.mobile.config.js`)을
  절대 주소 `VITE_API_BASE_URL` 로 빌드한 것이고, API·인증 계층(`services/api.js`)을 웹과 공유한다. 서버에서 실행되는 별도 "앱 서버"는 기존 프로젝트에 없다.
  기존 운영의 배포 방식은 Spring `/api/app/version` + S3 `android/latest/version.json` + `/downloads/android/*.apk`(presigned) 였다.
* 그래서 `app` 컨테이너는 **APK 배포·다운로드 서버(nginx 정적 파일)** 로 구성했다. 커스텀 이미지 없이 nginx:1.27-alpine + `app/` 폴더 마운트.
* 기존 계약 유지: `minio-init` 이 `app/release/version.json`·APK 를 MinIO `android/latest/` 에 게시 → Spring `/api/app/version` 이 메타데이터를 돌려주고
  웹의 "앱 다운로드" 화면(AppDownload)이 그 `downloadUrl`(= `https://<서버>:8443/downloads/android/StudyBridge-latest.apk`)로 받는다.

## 2. 포함된 APK
| 항목 | 값 |
|---|---|
| 파일 | `app/release/StudyBridge-latest.apk` (= `StudyBridge-1.0.apk`) |
| SHA-256 | `5c36af0123d3661b10b5103678b886a76512cd3e9c3e9f00ba24d8c546f7f913` (19,299,942 bytes) |
| 패키지 / 버전 | `kr.co.studybridge.app.portable` / versionCode 1, versionName 1.0-portable (aapt 실측), minSdk 24, targetSdk 36 |
| 서명 | 디버그(debug-portable) — 운영 Play 스토어 앱과 나란히 설치되는 별도 패키지 |
| 소스 | GitHub kim-119/studyBridge `feature/android-portable` `e17b4b44` (main `0e626b26` + portable 빌드 타입), 작업트리 깨끗한 상태 빌드. **이 패키지에는 소스를 넣지 않았다** — 소스(웹 `StudyRoom.jsx`·`utils/webrtc/iceServers.js`)에 운영 TURN 자격증명이 하드코딩돼 있기 때문(SECURITY.md §3) |
| 접속 서버 | `https://10.30.4.163:8443` 고정, 신뢰 CA 지문 `39:09:4B:D0:…:E6:81`(빌드 PC 의 사설 CA) — `app/release/build-info.json` |

**중요**: 이 APK 는 위 서버 주소와 CA 로만 접속한다. 새 PC 에 설치한 서버는 새 CA 를 만들기 때문에(install) 이 APK 로는 접속되지 않는다 → 재빌드 필요.

## 3. 설치(기기)
1. 휴대폰을 서버와 같은 Wi-Fi 에 연결. 서버 방화벽에서 8443(및 필요 시 8089) 인바운드 허용 — 스크립트는 방화벽을 바꾸지 않는다.
2. 기기 브라우저로 `https://<서버>:8443/downloads/android/` → "APK 내려받기"(인증서 경고 시 진행) — 또는 `.env` 의 `SB_APP_BIND` 를 서버 LAN IP 로 바꾸고 `http://<서버>:8089/`.
3. 파일 열기 → "출처를 알 수 없는 앱" 허용 → 설치 → **StudyBridge Portable** 실행 → 웹과 같은 계정으로 로그인.
4. 무결성: 안내 페이지의 SHA-256 과 비교(`certutil -hashfile <파일> SHA256`).
PC 에서 USB 디버깅으로 설치: `adb install -r app\release\StudyBridge-latest.apk`.

## 4. 다른 서버용 재빌드(요약)
필요: Node 22+, JDK 21, Android SDK(platform 36, build-tools), Git Bash(Windows).
1. Git 에서 `feature/android-portable`(e17b4b44) 체크아웃(또는 인수인계 패키지 StudyBridge-Handover-20261201 의 android-source) 후 웹 번들을 그 서버 주소로 빌드: `VITE_API_BASE_URL=https://<서버>:8443` (Capacitor 프로파일 portable)
2. 그 서버의 `tls/ca.crt` 를 앱 신뢰 CA 로 넣고(`network_security_config` 의 해당 호스트), `npx cap sync android` → `gradlew assemblePortable`
3. 원본 저장소의 자동화 스크립트: `ops/portable/android/build-apk.sh --source <소스> --profile portable`(서버 주소·CA 를 .env·tls 에서 읽어 번들 가드까지 수행)
4. 교체·게시: `.\scripts\update-apk.ps1 -Apk <새 APK> -VersionCode 2 -VersionName 1.1 -BuildInfo <build-info.json>`
   → app/release 갱신 + SHA256SUMS + MinIO 재게시(Spring /api/app/version 은 30초 캐시 후 반영)

## 5. 검증 범위(정직한 구분)
| 항목 | 결과 |
|---|---|
| APK 배포 경로(HTTPS /downloads/android/, app HTTP 포트, SHA-256 일치, Content-Type) | PASS(verify V10·V11) |
| Spring /api/app/version 메타데이터·downloadUrl | PASS(verify V09) |
| Android 앱이 쓰는 API 계약(앱 오리진 https://localhost 의 CORS — Spring REST·/ws-group 은 모든 오리진 허용·Bearer 인증, MinIO presigned 는 https://localhost·서버 주소만 허용 / 로그인·JWT·기기별 세션·파일·WebSocket) | PASS(verify -Full A02~A12·B·D02) — 앱과 같은 HTTP 계약을 테스트 클라이언트로 확인 |
| 실제 APK 를 이 통합 스택에 설치한 E2E | NOT TESTED(이 작업에서는 에뮬레이터 미실행). 이전 작업에서 같은 백엔드·프론트 이미지의 portable 스택 대상 에뮬레이터 E2E 16/16 PASS |
| 실기기(LAN) 설치·사용 | NOT TESTED(기기 없음) |
**APK 배포 컨테이너가 정상이라는 것은 Android 앱 전체 기능 검증이 아니다.**

## 6. 앱 업데이트 알림 동작(참고)
앱의 업데이트 확인은 웹 번들(`src/mobile/update/`)이 `/api/app/version` 의 versionCode 를 설치된 앱과 비교한다. 패키지의 version.json 은
설치된 APK 와 같은 versionCode 1 이라 업데이트 안내가 뜨지 않는다(정상). 새 APK 를 배포할 때는 versionCode 를 올려 `update-apk` 에 넘긴다.
