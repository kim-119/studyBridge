# FILE_INVENTORY — 인수인계 산출물 위치와 배포 분류 (2026-12-02 실측)

분류: **GIT**(local-main 저장소에 포함) · **RELEASE**(GitHub Release Asset) · **REGISTRY**(컨테이너 레지스트리) · **INTERNAL**(학교 내부 전달만, 공개 금지) · **EXCLUDE**(어디에도 올리지 않음)

## 1. 소스·배포 구성
| 항목 | 실제 위치 | 크기 | 분류 | 비고 |
|---|---|---|---|---|
| Spring Boot 백엔드 | `backend/` | — | GIT | Gradle, Java 21 |
| FastAPI AI 서버 | `fastapi/` | — | GIT | 의존성 고정 `ops/portable/fastapi/requirements.lock` |
| React 프론트엔드 | `frontend/` | — | GIT | 웹 + 모바일 화면 |
| Android(Capacitor) | `android/`, `capacitor.config.json` | — | GIT | portable 빌드 타입(`e17b4b44`) 포함 |
| Portable Docker(소스 빌드 경로) | `ops/portable/` | — | GIT | compose 9개 파일, Dockerfile 3개, scripts(.sh/.ps1), tests |
| 통합 Compose 패키지 | `ops/studybridge/` | — | GIT | Private 이미지·tar 필요(README §12) |
| 환경변수 템플릿 | `ops/portable/.env.example`(Local 용), 루트 `.env.example`(main AWS 용) | — | GIT | 실제 `.env` 는 EXCLUDE |
| DB 초기화 SQL | `ops/studybridge/database/init/{00-roles.sh,01-extensions.sql,02-schema.sql,03-seed.sql,04-dcl.sql}`, `patches/001-code-compat.sql`, `ops/portable/db/initdb/10-ai-schema.sql` | — | GIT | 데이터 없음(구조·권한만) |
| pgvector 설정 | `01-extensions.sql`, 이미지 `pgvector/pgvector:0.8.2-pg16`(digest 고정) | — | GIT | — |
| 인증서 생성 | `ops/portable/scripts/tls-init.{sh,ps1}`, `scripts/tls/` | — | GIT | 생성된 `tls/*.key` 는 EXCLUDE |
| AI 모델 설치·복원 | `ops/portable/scripts/restore.sh models`, `restore-models.ps1`, `MODEL_MANIFEST.json`, `models/` | — | GIT | 가중치는 EXCLUDE |
| AI 서버 LAN 연결 설정 | 원본 `C:\Users\YJU\Desktop\studybridge-ai-lan.conf`(750B) → 일반화 템플릿 `ops/portable/config/ai-lan-proxy/studybridge-ai-lan.conf.example` | 3KB | GIT(템플릿) | 학교 IP 는 자리표시자로 바꿈, 동작 검증 V35 |
| Android 런타임 주소 패치 | 원본 `C:\Users\YJU\Desktop\StudyBridge_Android_로컬 코드.zip`(14KB) → `docs/android/school-lan-runtime-endpoint/` | 11KB | GIT(미적용 보존) | 프롬프트의 "StudyBridge_Android_수정소스.zip" 이라는 이름의 파일은 없었고, 이 파일이 가장 가까운 산출물이다 |
| Windows/Linux 스크립트 | `ops/portable/scripts/*.ps1`, `*.sh` | — | GIT | — |
| 테스트 | `ops/portable/tests/static`(101), `tests/integration/portable_api_check.py`(API 25+5), `tests/android/webview_e2e.mjs` | — | GIT | — |
| 검증 증거 로그 | `docs/handover/evidence/` | 60KB | GIT | 생성된 비밀값이 없음을 대조로 확인 |
| AWS 운영 네트워크 구성도 | `docs/images/aws-production-network-topology.png` | 167KB | GIT | README 2.1 |

## 2. 데이터·바이너리
| 항목 | 실제 위치 | 크기 | 분류 | 비고 |
|---|---|---|---|---|
| 합성 샘플 DB 덤프(원본) | `C:\Users\YJU\StudyBridge-Handover-20261201\database\sample\db-postgres.dump` | 192KB | INTERNAL | SHA-256 `3bbe1038…fc9df`. 서명된 refresh 토큰 11행 포함(gitleaks jwt 10) → 업로드 금지 |
| 합성 샘플 DB 덤프(정제본) | Release `studybridge-sample-synthetic.dump` | 186KB | **RELEASE** | 토큰·초대·관리자 행 제거, gitleaks 0, SHA-256 `0ef6b914…41fa` |
| 합성 샘플 파일(MinIO) | `…\storage-backup\sample\` | 260KB | INTERNAL | 필요하면 다음 Release 에 추가 |
| 참고 APK(portable, e17b4b44) | `…\android\StudyBridge-portable-e17b4b44.apk` | 19MB | **INTERNAL** | `10.30.4.163` 서버·CA 전용 + **운영 TURN 자격증명 포함** → 공개 금지 |
| 기존 운영 APK | `C:\Users\YJU\Desktop\2조 앱모듈 최종 보고서\StudyBridge.apk` | 19MB | INTERNAL | AWS 운영 서버용, Local 용 아님 |
| 검증용 APK(이번 빌드) | `C:\sblm-verify\ops\portable\dist\android\StudyBridge-portable-890f3e31.apk` | — | EXCLUDE | `https://127.0.0.1:18443` 과 검증 PC 의 CA 전용 — 다른 곳에서 쓸 수 없음 |
| Docker 이미지 tar 13개 | `…\StudyBridge-Handover-20261201\images\` | 8.5GB | INTERNAL | GitHub Release 파일당 한도(2 GiB)를 넘는 파일이 있고(ollama 0.24.0 3.74 GiB, ollama 0.40.11 3.14 GiB — 실측), frontend tar 에 TURN 자격증명이 포함됨 |
| Docker 이미지(레지스트리) | `kimdohyen/studybridge-*`(일부 공개), `kimdohyen/studybridge`(Private) | — | REGISTRY | 신규 개발자는 소스 빌드 권장(V04~V06) |
| Git 이력 bundle(인수인계 패키지) | `…\source-history\` | 100MB | INTERNAL | — |
| Git 백업 bundle(이번 작업 전) | `C:\Users\YJU\StudyBridge-Backups\pre-local-main-20261202\` | 54MB | EXCLUDE | 저장소 밖에 보관 |
| AI 모델 가중치 | (없음 — Ollama 레지스트리에서 pull) | 12.6GB | EXCLUDE | qwen3:14b, qwen3-vl:4b-instruct |
| 멀티 RDBMS DB 산출물 | `C:\Users\YJU\Desktop\SB_DumpTest\StudyBridge_DB_MultiRDBMS\`(postgresql·mysql·mariadb·sqlite·canonical) | 184MB | INTERNAL | `02_data.sql`·`full_backup.sql` 에 운영 데이터가 있는지 확인하지 않았음 → 공개 금지 |
| 최종 산출물 DB 폴더 | `C:\2026_캡스톤_별이다섯개_최종 산출물\4. 프로젝트 수행결과물\스터디 브릿지 DB\`(ERD·명세서·SQL·Dump·매뉴얼) | 1.4GB | INTERNAL | 하위 `97_민감정보_분리_제출금지` 는 열람하지 않았고 EXCLUDE |

## 3. 문서
| 문서 | 위치 | 분류 |
|---|---|---|
| 설치 매뉴얼(PDF) | `…\4. 프로젝트 수행결과물\StudyBridge_설치매뉴얼_최종.pdf`(68MB) | INTERNAL(저장소에는 Markdown 판 README·`ops/portable/INSTALL_MANUAL_NOTES.md`) |
| 사용자 매뉴얼(PDF) | `…\StudyBridge_사용자매뉴얼_v1.0.pdf`(27MB) | INTERNAL(`ops/portable/USER_MANUAL_NOTES.md`) |
| 소스코드 설명서 | `…\StudyBridge 소스코드\StudyBridge주요기능 모듈 및 소스코드 설명서.hwpx` | INTERNAL |
| ERD·테이블 정의서 | `…\스터디 브릿지 DB\01_ERD`, `02_데이터베이스_명세서` | INTERNAL(요약 수치는 README 13장·`ops/studybridge/docs/DATABASE.md`) |
| API 명세 | `docs/ai-contracts/`, `docs/ARCHITECTURE.md` | GIT |
| 이전 인수인계 보고서 | `…\StudyBridge-Handover-20261201\docs\FINAL_REPORT.md` 등 | GIT(`ops/portable/FINAL_REPORT.md` 동일 계열) |
| 문서 엔지니어링 작업 | `C:\Users\YJU\StudyBridge-Document-Engineering`(별도 git, Phase 2 진행 중, 최종 `5334aae`) | INTERNAL — 이번 작업에서 수정하지 않음 |
| 홍보 UCC(mp4) | `…\홍보UCC 롱버전.mp4`(70MB), `쇼츠버전`(9MB) | INTERNAL |

## 4. 찾지 못한 항목
* 프롬프트의 `C:\스터디 브릿지 DB` 경로는 없었습니다. 실제 위치는 `C:\2026_캡스톤_별이다섯개_최종 산출물\4. 프로젝트 수행결과물\스터디 브릿지 DB\` 입니다.
* 루트 `LICENSE` 파일은 없습니다(README 30장).
