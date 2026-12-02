# Portable 빌드(독립 Docker 서버용)

`portable` 빌드 타입은 AWS 없는 StudyBridge Portable 서버(ops/portable, kim-119/studyBridge `feature/portable-docker`)에 붙는 테스트 APK 를 만든다.
기존 `debug`/`release` 태스크·산출물 경로·릴리스 서명·CI(android-ci.yml, android-release.yml)는 그대로다.

* applicationId `kr.co.studybridge.app.portable`, 앱 이름 "StudyBridge Portable", 디버그 서명
* API 주소: 웹 번들의 `VITE_API_BASE_URL`(https 필수)
* Network Security Config(빌드 시 생성): 평문 HTTP 금지, 시스템 CA + `-PstudybridgePortableHost` 호스트에 한해 `-PstudybridgePortableCaCert` 사설 CA 신뢰

권장 빌드: `ops/portable/android/build-apk.sh --source <이 저장소> --profile portable` (모바일 번들 → cap sync → `assemblePortable`).
수동: `VITE_API_BASE_URL=https://<서버>:8443 npm run build:mobile && npx cap sync android && cd android && ./gradlew assemblePortable -PstudybridgePortableHost=<서버> -PstudybridgePortableCaCert=<ca.crt>`
