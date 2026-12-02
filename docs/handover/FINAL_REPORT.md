# FINAL_REPORT — StudyBridge `local-main` 구성 및 인수인계 (2026-12-02)

## 0. 한눈에 보기
| 항목 | 결과 |
|---|---|
| 브랜치 | `local-main` — `main`(751b1cb9) + `feature/studybridge-unified` + `feature/android-portable` + `feature/portable-docker` 를 merge(충돌 0, 강제 병합·이력 재작성 없음) |
| 신규 사용자 실행 | `git clone -b local-main …` → `ops/portable` → `install.ps1 -Build` (clean clone 에서 PASS) |
| 테스트(clean-room) | **PASS 29 / FAIL 0 / BLOCKED 1 / NOT TESTED 4 / 대기 1**(GitHub clone) — [DEPLOYMENT_VALIDATION.md](DEPLOYMENT_VALIDATION.md) |
| 기존 25 케이스 API 테스트 재실행 | PASS 25 / FAIL 0 / NOT TESTED 3 / BLOCKED 1, 재시작 영속 PASS 5/5 |
| 보안 | 신규 커밋 gitleaks 0건. 기존 Public 이력의 비밀 5종은 운영 측 교체 필요 — [SECURITY_AUDIT.md](SECURITY_AUDIT.md) |
| AWS 운영 변경 | **없음** |
| push / Release / 브랜치 삭제 | **보류(승인 대기)** — 사유 §5 |

## 1. 통합한 소스·구성
* 소스: `backend/`, `fastapi/`, `frontend/`, `android/`(portable 빌드 타입) — 모두 `main` 기반이고 portable 수정(JWT 토큰 유형, 관리자 비밀번호 하드코딩 제거, `/api/test/**` 차단, S3 엔드포인트)을 포함합니다.
* Docker 구성: `ops/portable/compose{,.standalone,.localdb,.minio,.tls,.gpu,.offline,.remote,.test,.host-ai}.yaml`, `docker/{backend,frontend,fastapi}.Dockerfile`, `ops/studybridge/compose.yaml`
* DB: `ops/studybridge/database/init`(DDL 54 테이블·DCL·Seed), `patches/001-code-compat.sql`, `ops/portable/db/initdb/10-ai-schema.sql`, `scripts/backup.sh`·`restore.sh`(db·storage·models·hf·verify-backup)
* local-main 에서 새로 한 변경(커밋):
  * `3b5c4b7b` 프론트 운영 TURN 자격증명 하드코딩 제거(`VITE_TURN_*`)
  * `f696b047` AI 서버 URL 환경변수화(`OLLAMA_BASE_URL`, `VISION_OLLAMA_BASE_URL`) + `compose.host-ai.yaml`(`SB_HOST_AI`)
  * `890f3e31` `--build` 이미지를 로컬 전용 네임스페이스로 태그(회귀 테스트 포함), 정적 테스트 오탐 수정
  * `348023e8` FastAPI 문서의 노출 API 키를 자리표시자로 교체
  * `cc4d1a2d` 빠져 있던 `feature/portable-docker` 4커밋 merge
  * 문서 커밋: README 전면 개편, ADR-0005, `docs/handover/*`, AI LAN 프록시 템플릿, Android 패치 보존본, 운영 네트워크 구성도

## 2. 추가·수정한 문서
`README.md`(Local 버전 30개 장 + Quick Start + Mermaid 5종 + 운영 구성도 설명), `docs/adr/0005-local-main-baseline.md`, `docs/handover/{FINAL_REPORT,BRANCH_AUDIT,BRANCH_CLEANUP_REPORT,FILE_INVENTORY,DEPLOYMENT_VALIDATION,SECURITY_AUDIT,KNOWN_LIMITATIONS,RELEASE_MANIFEST}.md`, `docs/handover/evidence/*.log`(23개), `docs/android/school-lan-runtime-endpoint/`, `ops/portable/config/ai-lan-proxy/studybridge-ai-lan.conf.example`, `docs/images/aws-production-network-topology.png`

## 3. 브랜치
* 유지: `main`, `local-main`, `LLM-clean`, `android-main`, `android-features`, `backend`, `frontend`, 열린 Draft PR head 4개, 고유 커밋이 있는 Android 계열 — [BRANCH_AUDIT.md](BRANCH_AUDIT.md)
* 삭제: **없음**(push 승인 전에는 정리하지 않는다는 규칙)
* 삭제 후보 8개(main 에 완전 병합, 고유 0, CI 트리거 아님): [BRANCH_CLEANUP_REPORT.md](BRANCH_CLEANUP_REPORT.md) §1
* 보류: 고유 커밋이 있는 브랜치 전부, 로컬 `feature/android-screenshare-port`(UNKNOWN)

## 4. 백업 위치
* Git bundle(전 refs): `C:\Users\YJU\StudyBridge-Backups\pre-local-main-20261202\studybridge-pre-local-main-backup.bundle` — verify OK, SHA-256 `2b1c38d30e1cdb663be16219271f2b715df500168458222bf3c2eab20ea77a34`
* refs 스냅샷 `refs-snapshot.txt`, 무시된 미추적 파일 `untracked/CLAUDE-*.md`(3개)
* 커밋되지 않은 변경: 없었습니다(`git status` clean).

## 5. 승인이 필요한 항목(보류 사유)
1. **push**: 지시사항에 "local-main 이력에서 민감정보가 발견되면 push 를 중단하고 보고"가 명시되어 있습니다. 이력에서 AWS 키·개인키·GCP 키·TURN·AI 키가 검출됐습니다. 모두 `origin/main` 에 **이미 공개된 커밋**이라 push 해도 노출이 늘지는 않지만, 규칙에 따라 멈췄습니다.
2. Release `local-v1.0.0` 생성(합성 샘플 덤프만) — push 이후에 가능합니다.
3. 삭제 후보 원격 브랜치 8개 정리 — push 와 원격 검증 이후에 가능합니다.
4. 검증용 Docker 리소스(`sblm-verify` 프로젝트·이미지·볼륨) 정리 — 삭제는 사용자 확인 후에 합니다.

## 6. 신규 사용자 최종 실행 명령
```powershell
git clone -b local-main --single-branch https://github.com/kim-119/studyBridge.git
cd studyBridge\ops\portable
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\install.ps1 -Mode standalone -LocalDb -Build -PublicHost 127.0.0.1 -HttpsBind 127.0.0.1
# → http://127.0.0.1:8088/  ·  https://127.0.0.1:8443/  (관리자 admin@studybridge.com / .env ADMIN_INITIAL_PASSWORD)
```

## 7. 남은 제약
[KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) — AI 실추론 NOT TESTED, APK 는 서버별 재빌드 필요, 그룹 화상 BLOCKED(Windows), 이미지 CVE, 공개 이력 비밀은 운영 측 교체 필요.
