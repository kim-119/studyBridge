# RELEASE_MANIFEST — `local-v1.0.0` (계획, push 승인 대기)

* 태그: `local-v1.0.0`(2026-12-02 기준 원격에 같은 이름의 태그·Release 없음)
* 기준 커밋: push 후 검증을 마친 `local-main` HEAD. 생성 뒤 이 문서와 FINAL_REPORT 에 SHA 를 기록합니다.
* 상태: **미생성.** push 보안 게이트가 사용자 승인을 기다리고 있습니다(SECURITY_AUDIT §3).

## 포함 예정 Asset
| 파일 | 출처 | 크기 | SHA-256 | 공개 가능 근거 |
|---|---|---|---|---|
| `db-postgres.dump` | 인수인계 패키지 `database/sample/` | 192KB | `3bbe103869799a2c677643a98e6fb1f5c8ef17afcad2ba3d0f36ff9bedefc9df` | 합성 계정(@portable.test) 14명 + 시스템 관리자 1명만 있음. 복원 검증 V14 PASS |
| `SHA256SUMS` | 생성 | <1KB | — | 위 파일들의 체크섬 |

## 포함하지 않는 것과 이유
| 항목 | 이유 |
|---|---|
| Local APK | Portable APK 는 서버 주소와 사설 CA 가 빌드 때 고정되어 다른 서버에서 동작하지 않습니다(README 19장, `build-info.json` 실측). 기존 참고 APK(`e17b4b44`)에는 운영 TURN 자격증명이 들어 있습니다. → 각자 `android/build-apk.sh` 로 빌드합니다 |
| Docker 이미지 tar | ollama tar 2개가 Release 파일 한도(2 GiB)를 넘고(3.74/3.14 GiB), frontend tar 에 TURN 자격증명이 있습니다. 소스 빌드로 대체합니다(V04~V06 PASS) |
| 운영 DB 덤프 | 실사용자 개인정보가 들어 있습니다 |
| 모델 가중치 | 12.6GB. Ollama 공식 레지스트리에서 받습니다 |
