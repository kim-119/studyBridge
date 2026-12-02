# FINAL_REPORT — StudyBridge `local-main` 인수인계

## 1. 요약
| 항목 | 내용 |
|---|---|
| 브랜치 | [`local-main`](https://github.com/kim-119/studyBridge/tree/local-main) — AWS 없이 Docker 로 실행하는 독립 이력 브랜치(ADR-0005·0006). 기본 브랜치는 `main` |
| Release | [local-v1.0.1](https://github.com/kim-119/studyBridge/releases/tag/local-v1.0.1)(현행) · local-v1.0.0(이전 버전 보존) — 합성 샘플 DB 덤프 · 환경변수 템플릿 · AI 서버 nginx 템플릿 · SHA256SUMS |
| 설치 검증 | 깨끗한 GitHub clone 기준 **PASS 32 / FAIL 0 / BLOCKED 1 / NOT TESTED 4** — [DEPLOYMENT_VALIDATION.md](DEPLOYMENT_VALIDATION.md) |
| API 통합 테스트 | PASS 25 / FAIL 0 / NOT TESTED 3 / BLOCKED 1, 재시작 후 데이터 유지 5/5 |
| AWS 운영 환경 | 변경하지 않음 |

## 2. 신규 사용자 실행 명령
```powershell
git clone -b local-main --single-branch https://github.com/kim-119/studyBridge.git
cd studyBridge\ops\portable
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\install.ps1 -Mode standalone -LocalDb -Build -PublicHost 127.0.0.1 -HttpsBind 127.0.0.1
# → http://127.0.0.1:8088/ · https://127.0.0.1:8443/ (관리자 admin@studybridge.com / ops/portable/.env 의 ADMIN_INITIAL_PASSWORD)
```

## 3. 포함 내용
* 소스: `backend/`, `fastapi/`, `frontend/`, `android/`(portable 빌드 타입)
* 실행 구성: `ops/portable/`(Compose 파일 10개 · Dockerfile 3개 · Windows/Linux 스크립트 · 정적 계약 테스트) · `ops/studybridge/`(단일 Compose 통합 패키지)
* DB: `ops/studybridge/database/init`(빈 DB 초기화 SQL) · `scripts/backup.sh` · `scripts/restore.sh`(새 설치 DB 복원)
* AI: Compose 안의 Ollama 또는 `OLLAMA_BASE_URL` 로 LAN GPU PC 연결, GPU PC 보호용 nginx 템플릿
* 문서: README(28장), 구성도 3종(`docs/images/` SVG + 3840 px PNG), ADR-0005·0006, 이 폴더의 인수인계 문서

## 4. 브랜치 (2026-12-03 정리 후)
| 브랜치 | 역할 |
|---|---|
| `main` | 전체 통합 프로젝트(기본) |
| `local-main` | 로컬 독립 실행 · 인수인계 |
| `frontend` · `backend` · `fastapi` · `android-main` | 기술 스택별 브랜치 |
| `LLM-clean` | AWS 운영 배포 전용(임시) — AWS 운영 종료 후 정리 |

삭제한 브랜치와 복구 방법: [BRANCH_CLEANUP_REPORT.md](BRANCH_CLEANUP_REPORT.md)

## 5. Release 에 APK · 이미지가 없는 이유
* **APK**: Portable APK 는 서버 주소와 그 서버의 사설 CA 를 넣어 빌드되므로 서버마다 개별 빌드합니다(README 18장, 빌드 검증 PASS).
* **Docker 이미지**: 소스에서 빌드합니다(`install -Build`, 로그인 불필요, 검증 PASS). 오프라인 이미지 tar 는 학교 내부 인수인계 패키지에만 있습니다.

## 6. 백업 위치(저장소 밖)
* `C:\Users\YJU\StudyBridge-Backups\final-refinement-20261203\` — 브랜치 정리 직전 전체 refs bundle(verify OK), 삭제 브랜치 목록, 정리한 문서 원본
* `C:\Users\YJU\StudyBridge-Backups\local-main-merged-20261202\` — 독립 이력 재구성 전 local-main bundle
* `C:\Users\YJU\StudyBridge-Backups\pre-local-main-20261202\` — 작업 전 전체 refs bundle

## 7. 검증용 Docker 스택(중지, 이미지 · 볼륨 보존)
| 프로젝트 | 다시 시작 |
|---|---|
| `sblm-verify` | `cd /c/sblm-verify/ops/portable && COMPOSE_PROJECT_NAME=sblm-verify scripts/start.sh` |
| `sblm-v30` | `cd /c/sblm-v30/ops/portable && COMPOSE_PROJECT_NAME=sblm-v30 scripts/start.sh` |

두 스택은 같은 포트(127.0.0.1:18088/18443)를 쓰므로 하나씩만 시작합니다.

## 8. 남은 과제
1. AI 실제 추론 검증(GPU PC + 모델 설치) — NOT TESTED
2. Android 실기기 설치 · 접속 검증 — NOT TESTED
3. 그룹 화상: Linux + 공인 IP 서버에서 `--media` 와 TURN 빌드 변수로 검증 — Windows 에서 BLOCKED
4. 이미지 의존성 업그레이드(운영과 같은 버전 고정 상태), LICENSE 결정
5. AWS 운영 종료 시 `LLM-clean` 브랜치 정리와 운영 측 설정 정리(별도 작업)
