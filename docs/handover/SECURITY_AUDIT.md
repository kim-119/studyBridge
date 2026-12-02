# SECURITY_AUDIT — local-main 보안 감사 (2026-12-02)

> 비밀값 자체는 이 문서, 로그, 보고서 어디에도 적지 않았습니다. 값 대조는 로컬에서만 했고, 출력은 길이·파일명·커밋 SHA 로 제한했습니다.

## 1. 도구
| 도구 | 버전 | 대상 | 결과 파일(검증 PC scratchpad, 저장소 미포함) |
|---|---|---|---|
| gitleaks (Docker `zricethezav/gitleaks:v8.21.2`) | 8.21.2 | local-main 작업 트리 | `gitleaks-tree.json` |
| gitleaks git 모드 | 8.21.2 | local-main 신규 커밋(`local-main --not --remotes`) | `gitleaks-new-commits.json` |
| gitleaks git 모드 | 8.21.2 | local-main 전체 이력 | `gitleaks-history.json` |
| 고정 문자열 대조(grep -F) | — | 트리, 빌드된 프론트 번들, 빌드된 APK | `sec-bundle.log`, `apk-scan.log` |

## 2. 결과 요약
| 범위 | 결과 |
|---|---|
| **local-main 신규 커밋(원격에 없는 커밋)** | **0건** (`no leaks found`) |
| local-main 최종 트리 | 4건. 모두 테스트 픽스처 오탐(가짜 JWT, 예시 키 `secret-123456789` 등). 실값 0건 |
| 소스 빌드한 프론트 번들(`sblm-verify/studybridge-frontend:local`) | TURN 자격증명 0, 이전 AI 키 0, 운영 TURN IP 0 |
| 소스 빌드한 APK(`StudyBridge-portable-890f3e31.apk`) | TURN 자격증명 0, 이전 AI 키 0, 운영 TURN IP 0 |
| 비교 대상: 공개 이미지 `kimdohyen/studybridge-frontend:4db38372` | TURN 자격증명 **1개 파일에서 검출** |
| **local-main 전체 이력** | **23건**. 전부 `origin/main` 의 조상 커밋(이미 Public)에 있음 |

## 3. 이력에서 검출된 항목(모두 기존 Public 노출, local-main 이 새로 노출하는 것 아님)
| 커밋(날짜) | 파일 | 규칙 | 현재 main 트리 | local-main 트리 | 필요한 조치(운영 담당) |
|---|---|---|---|---|---|
| `ec84714d` (2026-05-27) | `fastapi/main.py` | gcp-api-key ×2 (39자, `626e2c76` 에서 삭제) | 없음 | 없음 | Google API 키 폐기/교체 여부 확인 |
| `57a32a2f` (2026-06-08) | `fastapi/studybridge2026.pem` | private-key | 없음(`577b8a6f` 에서 삭제) | 없음 | **해당 키쌍 폐기**(EC2 키페어로 쓰였다면 교체) |
| `ff9b7999` (2026-06-11) | `fastapi/.env` | aws-access-token, generic-api-key | 없음(`577b8a6f` 에서 삭제) | 없음 | **AWS 액세스 키 비활성화·교체**, 함께 있던 API 키 교체 |
| `b72a4830` (2026-06-24) 이후 | `frontend/src/components/StudyRoom.jsx`, `frontend/src/utils/webrtc/iceServers.js` | generic-api-key(TURN credential, 48자) | **있음** | **제거함**(`3b5c4b7b`) | coturn 비밀번호 교체 + 시간제한 자격증명 구조로 전환(`ops/studybridge/docs/TURN_CREDENTIAL_REMEDIATION.md`) |
| (여러 커밋) | `fastapi/AI_MANUAL_CHECKLIST.md`, `fastapi/SERVER_RUN_COMMANDS.txt` | curl-auth-header | **있음** | **자리표시자로 교체**(`348023e8`) | main 이 `3be12073` 에서 "실값"으로 판단해 `.env.example` 에서만 지운 값과 같음. 운영 `AI_SERVER_API_KEY` 가 이 값이면 양쪽 동시 교체 |

* GitHub 저장소는 **Public** 입니다(`gh repo view` 확인). 위 항목은 최초 커밋 이후 계속 공개되어 있었습니다.
* 이력 재작성(filter-repo, force push)은 하지 않았습니다. 지시사항("기존 운영 저장소 이력을 임의로 재작성하지 않는다")에 따른 것이며, 이미 공개·복제된 값은 이력을 지워도 회수할 수 없습니다. **해결책은 값 교체(rotation)뿐**입니다.
* `ec84714d` 의 gcp-api-key 2건은 패턴 일치만 확인했고, 실제 유효한 키인지는 확인하지 않았습니다(외부 호출 안 함).

## 4. local-main 에서 한 보안 조치
1. 프론트엔드의 운영 TURN 주소·자격증명 하드코딩 제거. 빌드 시 `VITE_TURN_*` 로 주입하고, 없으면 STUN 만 사용합니다.
2. FastAPI 운영 문서 2개의 API 키를 `<AI_SERVER_API_KEY>` 자리표시자로 교체.
3. 소스 빌드 이미지가 레지스트리 태그(`kimdohyen/*`)를 덮어쓰지 않도록 수정했습니다(공급망 혼동 방지, 회귀 테스트 추가).
4. `.env`, `tls/*.key`, `backups/`, `state/`, `preserve/` 는 `.gitignore` 대상임을 확인했습니다(`ops/portable/.gitignore`).
5. APK 는 GitHub Release 에 올리지 않았습니다. 서버별 주소·CA 가 고정되어 있어 공용 배포가 불가능하고, 기존 인수인계 APK(`e17b4b44`)에는 TURN 자격증명이 들어 있기 때문입니다.

## 5. 남은 위험
* 이미지 취약점: FastAPI Critical 24 / High 171, 백엔드 Critical 14 / High 57(운영과 같은 의존성, `ops/studybridge/docs/SECURITY.md`, `ops/portable/BACKEND_CVE_REVIEW.md`).
* Ollama 에는 인증이 없습니다. 외부 GPU PC 의 11434 포트는 같은 LAN 에만 허용해야 합니다(README 17장).
* 합성 샘플 덤프에는 테스트 계정의 bcrypt 해시와 refresh 토큰 행이 들어 있습니다. 실사용자 정보는 없지만, 토큰은 해당 설치의 `JWT_SECRET` 없이는 쓸 수 없습니다.

## 6. AWS 운영 환경 변경 여부
**없음.** EC2·RDS·S3·AI07·운영 coturn 에 접속하거나 설정을 바꾸지 않았습니다. 모든 테스트는 개발 PC 의 격리 Compose 프로젝트(`sblm-verify`)에서만 실행했습니다.
