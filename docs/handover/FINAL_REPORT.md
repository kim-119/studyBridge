# FINAL_REPORT — StudyBridge `local-main` 인수인계 (2026-12-02)

## 0. 한눈에 보기
| 항목 | 결과 |
|---|---|
| local-main | https://github.com/kim-119/studyBridge/tree/local-main — 독립(orphan) 이력, 기본 브랜치는 `main` 유지 |
| Release | **https://github.com/kim-119/studyBridge/releases/tag/local-v1.0.1**(현행, restore 수정 포함) · local-v1.0.0(`08431cf6`, 보존 — D5 결함 이전) |
| 신규 사용자 실행 | `git clone -b local-main --single-branch …` → `ops/portable` → `install.ps1 -Build` (GitHub clone 으로 재현 PASS, V30) |
| 검증(clean-room + V30) | **PASS 32 / FAIL 0 / BLOCKED 1 / NOT TESTED 4**, 재구성 회귀 G1~G6 PASS — [DEPLOYMENT_VALIDATION.md](DEPLOYMENT_VALIDATION.md) |
| 기존 25 케이스 API | 최종 코드에서 PASS 25 / FAIL 0 / NOT TESTED 3 / BLOCKED 1, 재시작 영속 5/5(두 번 — clean clone, GitHub clone) |
| 보안 | 새 local-main 전체 이력·트리·Release 파일 gitleaks **0건**(allowlist 없음, 대조군 23건 검출로 방법 검증) |
| 기존 공개 인증정보 | 교체 필요 6종 + Drive 공유 노출 3건 — [SECURITY_INCIDENT.md](SECURITY_INCIDENT.md) |
| AWS 운영 환경 변경 | **없음** |

## 1. 재구성 전후 커밋
| 구분 | SHA | 비고 |
|---|---|---|
| 재구성 전(merge 기반 local-main) | `1533f8f08add90fafdc205f0a2afd5376153c74a`(트리 `7996aa71`) | main 이력 상속. **push 하지 않음**. 로컬 브랜치 `backup/local-main-merged-20261202` + bundle 로 보존 |
| 독립 루트 | `5dbed177` (트리 `8bc3122a`) | 위 트리 + 테스트 픽스처 2개만 다름 |
| AWS 배포 워크플로 제거 | `1c61291a` | `cd.yml`, `android-release.yml`(local-main 에서만 제거) |
| 문서·보안 기록 | `d2bb70a2`, `08431cf6`(← local-v1.0.0) | ADR-0006, SECURITY_INCIDENT, 증거 |
| 복원 결함 수정(V30 에서 발견) | `e52a0e11` | `restore.sh db` 를 새 설치 DB 에서 쓸 수 있게 하고 회귀 테스트 추가 |
| 최종 문서 | `e8a462b9` → 이 수정 커밋(← **local-v1.0.1**) | |

### 신규 커밋 12개 작업 내용 보존
모두 보존했습니다(SHA 는 바뀜). 대응표는 루트 커밋 `5dbed177` 메시지에 있습니다. 트리 비교 결과, 1,956개 파일 중 의도한 2개(픽스처)를 빼면 바이트 단위로 같습니다([reconstruction-integrity.log](evidence/reconstruction-integrity.log)).
`3b5c4b7b` TURN 하드코딩 제거 · `f696b047` AI URL 환경변수 · `890f3e31` 로컬 빌드 네임스페이스 · `348023e8` AI 키 문서 마스킹 · `cc4d1a2d` portable-docker 잔여 4커밋 merge · `f38ba5f8` AI LAN 프록시 · `67d26a85` Android 패치 보존 · `b45ccfbb` README·ADR-0005·구성도 · `06a9ff48` 인수인계 문서 · `1533f8f0` ADR 정정 (+ merge `5c7de022`, `be12fb69`)

## 2. 보안 검증 결과
| 범위 | gitleaks | 알려진 유출값 대조 |
|---|---|---|
| 새 local-main 전체 이력 | 0 (각 커밋 전체 트리 0/0/0) | 0 |
| 트리·스테이징 | 0 | 0 (`AKIA` 7건은 전부 AWS 문서 예시 키) |
| Release Asset 4개 | 0 | 0 |
| 원본 샘플 덤프 | **10(jwt)** → 업로드하지 않고 정제본으로 대체 | — |
| 기존 APK `e17b4b44` | 0 | **TURN 1** → 업로드 금지 |
| local-main 빌드 APK·프론트 번들 | 0 | 0 |
처음 실행한 이력 스캔 하나가 worktree 마운트 문제로 "partial scan" 이었던 것을 발견해, 메인 저장소 마운트로 다시 실행하고 대조군으로 방법을 검증했습니다([security-scans.log](evidence/security-scans.log)).

## 3. 통합 내용
* 소스: `backend/`, `fastapi/`, `frontend/`, `android/`(portable 빌드 타입) · Docker: `ops/portable/compose*.yaml`(10개) + Dockerfile 3개 · 통합 패키지 `ops/studybridge/`
* DB: `ops/studybridge/database/init`(54 테이블 DDL·DCL·Seed), `patches/`, `ops/portable/db/initdb`, `scripts/backup.sh`·`restore.sh`(새 설치 DB 복원 지원)
* 문서: README(30개 장 + Quick Start + Mermaid 5종 + AWS 운영 구성도 설명), ADR-0005·0006, `docs/handover/` 10개 문서 + `evidence/` 33개 파일, AI LAN 프록시 템플릿, Android 패치 보존본

## 4. 브랜치
| 구분 | 목록 |
|---|---|
| **삭제(원격 7)** | `integration/llm-clean-to-main`(711f7003), `feature/hotfix-inquiry-password-reset`(87e973b8), `feature/ai-gateway-scheduler`(2c4ef951), `feature/exhibit-test-accounts`(13dae5e4), `feature/material-quiz-ranking`(1f19e937), `feature/timer-sync-legacy-archive-cleanup`(c005e291), `features/utopia`(b2b7040c) — 복구 명령: [BRANCH_CLEANUP_REPORT.md](BRANCH_CLEANUP_REPORT.md) §1 |
| 보존(운영·CI) | `main`, `local-main`, `LLM-clean`(운영 배포 `cd.yml`), `android-main`, `android-features`, `backend`, `frontend`, `fastapi`(`ci.yml` 트리거) |
| 보존(열린 Draft PR) | `feature/learning-loop-ai07`(#116), `feature/learning-loop-ec2`(#117), `feature/security-stomp-jwt`(#119), `feature/android-stomp-jwt`(#120) |
| 보존(고유 커밋 있음) | Android 계열 8개, `feature/portable-docker`·`feature/studybridge-unified`·`feature/android-portable`(보고서가 참조) |
| 로컬 | 변경 0(7개 유지). `feature/android-screenshare-port` 는 upstream 없음 → 사용자 확인 필요 |
원격 30 → 23개. 운영 브랜치 SHA 불변: main `751b1cb9`, LLM-clean `4db38372`, android-main `7f19a7e3`, android-features `b0da9427`.

## 5. APK·이미지를 올리지 않은 이유
* **Local APK 다운로드 URL: 없음(의도).** Portable APK 는 서버 주소와 사설 CA 가 빌드 때 고정되어, 미리 만든 APK 는 다른 서버에서 동작하지 않습니다. 기존 인수인계 APK 에는 운영 TURN 자격증명이 있습니다. 대신 README 19·20장의 재빌드 절차를 clean clone 에서 검증했습니다(V24 PASS).
* **Docker 이미지 tar**: ollama tar 가 Release 한도 2 GiB 초과(3.74/3.14 GiB), frontend tar 에 TURN 포함 → `-Build` 소스 빌드(V04~V06·V30 PASS).

## 6. 백업 위치(저장소 밖, 업로드 안 함)
* `C:\Users\YJU\StudyBridge-Backups\pre-local-main-20261202\` — 작업 전 전체 refs bundle(verify OK, SHA-256 `2b1c38d3…7a34`), refs 스냅샷, 무시 파일 3개
* `C:\Users\YJU\StudyBridge-Backups\local-main-merged-20261202\` — 재구성 전 local-main bundle(verify OK), ls-tree, 파일별 SHA-256(1,956), 신규 커밋 12개 목록, SHA256SUMS
* `C:\Users\YJU\StudyBridge-Backups\sblm-verify-final-20261202\` — 검증 스택 리소스 목록·컨테이너 로그 11개

## 7. 검증용 Docker 스택(중지됨, 이미지·볼륨 보존)
| 프로젝트 | 경로 | 보존 | 다시 시작 |
|---|---|---|---|
| `sblm-verify`(clean clone) | `C:\sblm-verify\ops\portable` | 이미지 9, 볼륨 7 | `cd /c/sblm-verify/ops/portable && COMPOSE_PROJECT_NAME=sblm-verify scripts/start.sh` (+ `docker start sblm-verify-schemacheck`) |
| `sblm-v30`(GitHub clone) | `C:\sblm-v30\ops\portable` | 이미지 3, 볼륨 6 | `cd /c/sblm-v30/ops/portable && COMPOSE_PROJECT_NAME=sblm-v30 scripts/start.sh` |
두 스택 모두 포트 127.0.0.1:18088/18443 을 쓰므로 **한 번에 하나만** 시작합니다. `down -v`, `prune` 은 실행하지 않았습니다.

## 8. 신규 사용자 최종 실행 명령
```powershell
git clone -b local-main --single-branch https://github.com/kim-119/studyBridge.git
cd studyBridge\ops\portable
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\install.ps1 -Mode standalone -LocalDb -Build -PublicHost 127.0.0.1 -HttpsBind 127.0.0.1
# → http://127.0.0.1:8088/ · https://127.0.0.1:8443/ (관리자 admin@studybridge.com / .env ADMIN_INITIAL_PASSWORD)
```

## 9. 남은 인수인계 과제
1. **[긴급·운영]** SECURITY_INCIDENT I-1(AWS 키)·I-2(PEM)·I-4(TURN) 교체, D-1(Drive "제출금지" 폴더)·**D-4(Drive 의 TURN 포함 "로컬 전용 APK.apk")** 링크 공유 해제, D-5(Docker ZIP) 내용 확인 — 절차·영향도: [SECURITY_ROTATION_PLAN.md](SECURITY_ROTATION_PLAN.md)
2. AI 실제 추론 검증(GPU PC + 모델) — NOT TESTED
3. Android 실기기에서 Portable APK 설치·접속 검증 — NOT TESTED
4. 그룹 화상: Linux + 공인 IP 에서 `--media` 와 TURN 빌드 변수로 검증 — BLOCKED(Windows)
5. 이미지 CVE 대응(의존성 업그레이드), LICENSE 결정
6. 로컬 `feature/android-screenshare-port` 처리 결정
