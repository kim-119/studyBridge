# DEPLOYMENT_VALIDATION — Clean-room 설치 검증 (2026-12-02)

## 1. 검증 환경과 격리 조건
| 항목 | 값 |
|---|---|
| PC | Windows 11 Education 10.0.26200, Docker Desktop 29.4.0(Compose v2), Git Bash, PowerShell 7 |
| 소스 | `local-main` 을 새 폴더 `C:\sblm-verify` 에 clone(작업 원본 `C:\sb-local-main` 과 분리). 최종 검증 커밋 `cc4d1a2d` |
| Compose 프로젝트 | `sblm-verify`(운영 PC 의 기존 `studybridge`, `studybridge-portable` 프로젝트와 분리) |
| 이미지 네임스페이스 | `sblm-verify/studybridge-{backend,frontend,fastapi}:local` (기존 `kimdohyen/*` 와 분리) |
| 볼륨 | 새 볼륨 `sblm-verify_*`(postgres_data, minio_data, redis_data, hf_cache, ollama_*), 스키마 검증용 `sblm-verify_schemacheck_data` |
| 포트 | 127.0.0.1:18088(HTTP), 127.0.0.1:18443(HTTPS) — 기존 스택의 8088·8443·9088·9443 과 충돌 없음 |
| 운영 영향 | AWS EC2·RDS·S3·AI07 접속 없음. 기존 컨테이너·이미지·네트워크·볼륨 삭제 없음 |

TDD/SDD 원칙: 각 항목에 **명세(기대 결과) → 실행 명령 → 실제 로그** 를 남겼습니다. 결함을 발견하면 실패하는 테스트를 먼저 추가하고(RED), 수정한 뒤(GREEN) 전체를 다시 실행했습니다.
모든 로그는 [evidence/](evidence/) 에 있습니다(생성된 비밀값이 로그에 없는 것을 대조로 확인).

## 2. 결과 요약
| 판정 | 개수 |
|---|---|
| **PASS** | **32** |
| **FAIL** | **0**(최종) — 중간 FAIL 1건은 원인 수정 후 재검증해 PASS(§4) |
| **BLOCKED** | **1** |
| **NOT TESTED** | **4** |

API 통합 테스트 세부(기존 25 케이스 재실행): **PASS 25 / FAIL 0 / NOT TESTED 3 / BLOCKED 1**, 재시작 영속성 **PASS 5/5**.

## 3. 항목별 결과
| ID | 명세(기대 결과) | 실행 명령(요약) | 결과 | 증거 |
|---|---|---|---|---|
| V01 | local-main 을 새 폴더에 clone 할 수 있다 | `git clone -b local-main <repo> C:\sblm-verify` | PASS | — (GitHub 원격 clone 은 push 후 V30) |
| V02 | 정적 계약 테스트 전부 통과 | `python -m pytest ops/portable/tests/static` | PASS 101/101 | [static-tests.log](evidence/static-tests.log) |
| V03 | 모든 Compose 조합 `config` 유효 | `scripts/verify.sh config` + minio·tls·host-ai·gpu 조합 | PASS | [compose-config.log](evidence/compose-config.log) |
| V04 | `install.sh --build` 가 소스 빌드 → healthy | `scripts/install.sh --mode standalone --localdb --build --public-host 127.0.0.1 --https-bind 127.0.0.1` | **1차 FAIL → 수정 → PASS**(RC=0, 53초) | [install-sh-attempt1-FAIL.log](evidence/install-sh-attempt1-FAIL.log), [install-sh.log](evidence/install-sh.log) |
| V05 | Windows `install.ps1 -Build` 동작(멱등 재실행) | `.\scripts\install.ps1 -Mode standalone -LocalDb -Build -PublicHost 127.0.0.1 -HttpsBind 127.0.0.1` | PASS(RC=0, 49초) | [install-ps1.log](evidence/install-ps1.log) |
| V06 | 캐시 없이 이미지 3종 빌드 | `docker build --no-cache --pull -f ops/portable/docker/<svc>.Dockerfile` | PASS(backend 99초, frontend 25초, fastapi 297초) | [nocache-summary.log](evidence/nocache-summary.log) |
| V07 | 기반 이미지를 로그인 없이 받을 수 있다 | 레지스트리 매니페스트 익명 조회 | PASS(temurin·node·python·nginx·pgvector·redis·ollama·Chainguard MinIO 모두 200) | 본문 §5 |
| V08 | 컨테이너 10개 healthy(minio-init 은 정상 종료) | `docker compose ps` | PASS | [install-sh.log](evidence/install-sh.log) |
| V09 | PostgreSQL 연결, pgvector 0.8.2 | healthcheck, `verify.sh deps` | PASS | [deps.log](evidence/deps.log) |
| V10 | Redis 연결(Spring·FastAPI) | healthcheck `Redis PING`, deps `redis OK` | PASS | [deps.log](evidence/deps.log) |
| V11 | Spring → FastAPI `/health`, Spring → MinIO | healthcheck | PASS | [install-sh.log](evidence/install-sh.log) |
| V12 | Frontend HTTP·HTTPS 응답, 사설 CA 로 TLS 검증 | healthcheck, API A01 | PASS | [api-final.log](evidence/api-final.log) |
| V13 | 표준 스키마 SQL 을 빈 볼륨에 적용하면 3 스키마·54 테이블·576 컬럼 | `ops/studybridge/database/init` → pgvector 컨테이너 initdb, information_schema 집계 | PASS(PK54·FK48·UNIQUE19·CHECK18·IDX98·SEQ48) | [db-schema-check.log](evidence/db-schema-check.log) |
| V14 | 합성 샘플 덤프 SHA-256 일치·복원 | `sha256sum` 대조 → `pg_restore --single-transaction` | PASS(15 users 모두 합성, 46 테이블) | [db-restore-check.log](evidence/db-restore-check.log) |
| V15 | portable 스택 DB 구조 확인 | information_schema 집계 | PASS(public 45 + rag 1 = 46, vector 0.8.2) | [db-portable.log](evidence/db-portable.log) |
| V16 | 회원가입·로그인·JWT 회전·로그아웃·기기별 세션 | `portable_api_check.py --phase full` A03~A06, A09~A12 | PASS | [api-final.log](evidence/api-final.log) |
| V17 | 학습메이트 SSE 스트리밍 경로 | 같은 검사 A07 | PASS(LLM 미호출 로컬 라우팅) | [api-final.log](evidence/api-final.log) |
| V18 | 자료보관함(MinIO) 업로드·다운로드·presigned 서명·권한·삭제·프로필 사진 | B01~B05 | PASS | [api-final.log](evidence/api-final.log) |
| V19 | 플래너·오답노트 목록·마인드맵·그룹(STOMP/WSS)·게시판·리포트 | C01~C03, C05, D01~D03, E01~E02 | PASS | [api-final.log](evidence/api-final.log) |
| V20 | 재시작 후 DB·파일 유지 | `scripts/restart.sh` → `--phase persist` R01~R05 | PASS 5/5 | [api-final.log](evidence/api-final.log), [persist.log](evidence/persist.log) |
| V21 | AI 서버 URL 을 `.env` 로 바꿀 수 있다(LAN IP) | `OLLAMA_BASE_URL=http://<LAN IP>:31434` → start → 컨테이너 안에서 `/api/version` | PASS(vision 0.40.11 → 0.24.0 으로 대상 변경 확인) | [ai-url.log](evidence/ai-url.log) |
| V22 | 호스트 Ollama 경로(`SB_HOST_AI=1`, host.docker.internal) | 같은 방법 | PASS(`extra_hosts=[host.docker.internal:host-gateway]`) | [ai-url.log](evidence/ai-url.log) |
| V23 | FastAPI 안 의존성 점검 | `scripts/verify.sh deps` | PASS | [deps.log](evidence/deps.log) |
| V24 | Android Portable APK 빌드(clean clone) | `android/build-apk.sh --source /c/sblm-verify --profile portable` | PASS(BUILD SUCCESSFUL, 75초, SHA-256 기록) | [apk-build.log](evidence/apk-build.log) |
| V25 | 빌드 산출물에 운영 비밀 없음 | 프론트 번들·APK 압축 해제 후 고정 문자열 대조 | PASS(0/0/0). 비교용 공개 이미지에서는 1건 검출 | [sec-bundle.log](evidence/sec-bundle.log), [apk-scan.log](evidence/apk-scan.log) |
| V26 | DB·파일 백업과 무결성 검증 | `backup.sh db`, `backup.sh storage`, `restore.sh verify-backup` | PASS | [backup.log](evidence/backup.log) |
| V27 | 백업 덤프를 새 DB 에 복원하면 행 수가 같다 | `pg_restore --single-transaction` → 행 수 비교 | PASS(12 테이블 일치) | [db-roundtrip.log](evidence/db-roundtrip.log) |
| V28 | README 내부 링크가 모두 실제 파일을 가리킨다 | 링크 추출 스크립트 | PASS | §6 |
| V35 | 외부 GPU PC용 nginx 프록시 템플릿이 허용 IP·허용 API 만 통과시킨다 | 템플릿을 nginx:1.27-alpine 에 적용 → `nginx -t` → 허용/차단 요청 | PASS(200/200/403/403/200, 비허용 IP 403) | [lan-proxy-test.log](evidence/lan-proxy-test.log) |
| V29 | 학습메이트 실제 AI 답변·멀티에이전트·퀴즈/요약 생성·비전 | — | **NOT TESTED** | 모델 가중치 미설치(12.6GB), 검증 PC 에서 GPU 추론 안 함. 연결 경로(V21·V22)만 검증 |
| V30 | GitHub 에서 `git clone -b local-main --single-branch` 한 뒤 README 대로 설치·검증 | clone → `install.sh --build`(1차: 기본 포트 사용 중 → README 23장대로 `.env` 포트 변경) → 2차 install → API full → restart → persist | **PASS** — clone 1,958 파일·CRLF 0/56·정적 101(당시)·install RC=0(47초)·API 25/0/3/1·영속 5/5 | [v30-clone.log](evidence/v30-clone.log), [v30-install-1-port-conflict.log](evidence/v30-install-1-port-conflict.log), [v30-install-2.log](evidence/v30-install-2.log), [v30-api.log](evidence/v30-api.log) |
| V36 | Release 덤프 다운로드·SHA-256·복원(README 13.1) | `curl -LO` → `sha256sum -c` → `restore.sh db` | **1차 FAIL → 수정(D5) → PASS** — 체크섬 OK, 복원 후 13 테이블 행 수가 원본과 일치(관리자 1행은 Spring 이 다시 생성), pg_restore 오류 0, `.env` 관리자 로그인 200, **데이터가 있는 DB 재복원은 거부(RC=1, 사유 정확)** | [v30-release-restore.log](evidence/v30-release-restore.log), [v30-restore-fixed.log](evidence/v30-restore-fixed.log), [v30-restore-verify.log](evidence/v30-restore-verify.log) |
| V37 | README 링크(내부 110 + 외부 7)가 실제로 열린다 | 상대 경로·앵커 존재 확인 + 외부 URL GET | **PASS** — 내부 깨짐 0, 외부 7개 모두 200(Release 페이지·덤프·SHA256SUMS 다운로드 포함) | [v30-links.log](evidence/v30-links.log) |
| V31 | Android APK 를 실기기에 설치해 서버 연결 | — | **NOT TESTED** | 실기기 없음(2026-12-01 인수인계 때 E2E 16/16 기록은 있으나 이번에는 재실행 안 함) |
| V32 | GPU 오버레이(`--gpu`) 실행 | — | **NOT TESTED** | config 유효성만 PASS(V03) |
| V33 | API 검사 C04·D04(LLM 퀴즈 기반 오답노트·그룹퀴즈 생성) | — | **NOT TESTED** | LLM 필요(V29 와 같은 이유) |
| V34 | 그룹 화상(OpenVidu/coturn) D05 | — | **BLOCKED** | Windows Docker Desktop 은 coturn host network 미지원. Linux + 공인 IP 필요 |

> 집계: **PASS 32**(V01~V28, V30, V35, V36, V37) · **FAIL 0** · **BLOCKED 1**(V34) · **NOT TESTED 4**(V29, V31, V32, V33). 재구성 회귀 G1~G6 은 §9 에서 따로 PASS 6.

## 4. 발견한 결함과 수정(설치 실패 원인 분석)
### D1. `--build` 이미지가 레지스트리 태그를 덮어씀 (V04 1차 FAIL)
* **증상**: 1차 install 이 이미지를 `kimdohyen/studybridge-backend:11a5adff` 등 **기존 레지스트리 태그**로 빌드했습니다. 그 결과 같은 PC 의 기존 이미지 태그가 소스 빌드본을 가리키게 됐고, 포트도 기본값(8088·8443)으로 잡혀 사전 점검에서 실패했습니다(데이터 변경 없음).
* **원인**: 검증 스크립트가 셸 환경변수로 넘긴 `SB_REGISTRY_NAMESPACE`·포트를 install 의 `load_env` 가 `.env` 값으로 덮어썼습니다. 그리고 `.env.example` 기본값이 운영 레지스트리 태그였습니다.
* **즉시 복구**: 원래 이미지 ID(실행 중 컨테이너 `docker inspect` 와 인수인계 `images.tsv` 두 곳에서 일치 확인)로 `docker tag` 해 원상 복구했습니다. 삭제된 이미지·컨테이너는 없고, 실행 중이던 기존 컨테이너는 원래 이미지 ID 로 계속 동작했습니다.
* **영구 수정(TDD)**: `test_source_build_never_reuses_registry_tags` 를 추가해 RED 를 확인한 뒤, `install.sh`·`install.ps1` 이 `--build` 시 `SB_LOCAL_BUILD_NAMESPACE`(기본 `studybridge-local`):`local` 로 태그하게 고쳐 GREEN 을 확인했습니다. 커밋 `890f3e31`.
* **재검증**: V04 2차·V05 PASS. 설치 후 `kimdohyen/*` 태그가 원래 ID 그대로인지 확인했습니다.

### D2. 정적 테스트의 순서 의존 오탐
* `test_no_forbidden_commands` 가 다른 테스트가 만든 `scripts/lib/__pycache__/*.pyc` 를 읽다가 UnicodeDecodeError 로 실패했습니다. `__pycache__` 를 제외하도록 고쳤습니다(`890f3e31`).

### D3. 통합 누락 커밋
* `feature/studybridge-unified` 가 `feature/portable-docker` 의 `b2286afb` 에서 갈라졌기 때문에, 마지막 4커밋(백업·복원·모델 스크립트의 Windows Git Bash 수정 등)이 빠져 있었습니다. `git merge-base --is-ancestor` 로 확인한 뒤 merge 했습니다(`cc4d1a2d`). 그 뒤 V02·V05·V16~V20·V26·V27 을 다시 실행해 PASS 를 확인했습니다.

### D5. 설치 직후 DB 복원 불가(V36 1차 FAIL)
* **증상**: README 대로 `install` 후 `restore.sh db` 를 실행하면 항상 `이미 테이블 45개 — 덮어쓰지 않는다` 로 거부됐습니다. install 이 Spring 을 띄우고 JPA 가 빈 테이블을 만들기 때문에, 문서에 적힌 순서로는 복원이 절대 성공할 수 없었습니다.
* **원인**: `restore_db` 의 "빈 DB" 판정이 "public 테이블 0개"였습니다.
* **수정(TDD)**: `test_restore_db_allows_only_fresh_install` 로 RED 를 확인한 뒤 구현했습니다. "users 에는 관리자 1명 이하, 그 밖의 public·rag·ai 테이블은 모두 0행"일 때만 새 설치로 봅니다. 이때 spring·fastapi 를 멈추고 스키마를 초기화한 뒤 `pg_restore --single-transaction` → `start.sh` 순서로 진행합니다. 사용자 데이터가 하나라도 있으면 계속 거부합니다. 처음 구현에서는 initdb 가 만든 `rag.document_chunk` 가 덤프와 겹쳐 단일 트랜잭션이 중단될 위험을 놓쳤고, 실행 전에 발견해 rag·ai 스키마까지 포함하도록 고쳤습니다(커밋 `e52a0e11`).
* **재검증**: V36 PASS(정상 복원 + 데이터 있는 DB 거부).

### D4. README 문서 오류
* `scripts/backup.sh` 를 인자 없이 쓰도록 적었지만 실제로는 하위 명령(`db`, `storage`, …)이 필요했습니다. 실행해서 확인한 명령으로 고쳤습니다.

## 5. 이미지 접근성(2026-12-02, 익명 레지스트리 조회)
| 이미지 | 결과 | 의미 |
|---|---|---|
| `kimdohyen/studybridge-fastapi:4db38372`, `kimdohyen/studybridge-frontend:4db38372` | 200 | 공개(frontend 에는 TURN 자격증명 포함 — 사용 비권장) |
| `kimdohyen/studybridge-backend:11a5adff` / `4db38372-s3compat` | 404 | 익명으로 받을 수 없음 → **소스 빌드(`-Build`) 필수** |
| `kimdohyen/studybridge:*`(통합 Private 저장소) | 401 | 로그인 필요. 이 검증 범위에서는 BLOCKED(인증 정보 없음, 사용하지 않음) |
| 기반·공식 이미지 8종 | 200 | 로그인 없이 설치 가능 |

## 6. README 링크 검사
README·`docs/handover`·`docs/adr`·`docs/android` 의 상대 링크와 같은 파일 안 앵커 103개를 확인했고, 깨진 링크는 0개입니다([link-check.log](evidence/link-check.log)).

## 7. GitHub 원격 clone 재현(V30)
독립 이력(ADR-0006)으로 재구성한 local-main 을 push 한 뒤, `C:/sblm-v30` 에 GitHub 에서 새로 clone 해 격리 프로젝트 `sblm-v30`(새 볼륨, 이미지 `sblm-v30/*:local`)로 처음부터 다시 검증했습니다. 결과는 V30·V36·V37 행에 있습니다. 1차 install 은 기본 포트(8088·8443)를 이 PC 의 다른 스택이 쓰고 있어 사전 점검에서 멈췄고(컨테이너 생성 0, 데이터 변경 없음), README 23장의 안내대로 포트를 바꾼 뒤 성공했습니다. 문서에 적힌 복구 경로가 실제로 동작함을 확인한 것입니다.

## 8. 정리
검증용 리소스는 모두 `sblm-verify` 이름으로 격리되어 있습니다. 정리할 때는 사용자 확인 후 프로젝트 단위로 지웁니다(`docker compose -p sblm-verify down` — 볼륨 삭제는 별도 승인).

## 9. 독립(orphan) 이력 재구성 회귀 검증 (ADR-0006)
| ID | 명세 | 결과 | 증거 |
|---|---|---|---|
| G1 | 재구성 전후 트리 차이는 보안상 필요한 파일만이다 | PASS — 1,956개 파일 중 차이 2개(테스트 픽스처), 이어서 AWS 배포 워크플로 2개 삭제. 그 밖의 변경 0 | [reconstruction-integrity.log](evidence/reconstruction-integrity.log) |
| G2 | 바꾼 픽스처의 값이 이전과 같고 테스트 결과도 같다 | PASS — 값 동일(True×3), `test_vision_api.py` 100/100 → 100/100, 정적 101/101 | 같은 로그 |
| G3 | 새 local-main 이 main 과 이력을 공유하지 않는다 | PASS — `git merge-base` 결과 없음 | 같은 로그 |
| G4 | 새 전체 이력·트리·Release 파일 gitleaks 0 | PASS | [security-scans.log](evidence/security-scans.log) |
| G5 | 운영 브랜치 SHA 불변 | PASS — main 751b1cb9, LLM-clean 4db38372, android-main 7f19a7e3, android-features b0da9427 | FINAL_REPORT |
| G6 | local-main 에서 CI/CD·AWS 배포가 실행되지 않는다 | PASS(정적) — push 트리거 없음, 배포 워크플로 제거, 태그·release 트리거 없음 | BRANCH_AUDIT §3 |
재구성으로 영향받는 것은 위 4개 파일뿐입니다. V01~V29 의 실행 결과(소스·Compose·스크립트·Android 가 같은 트리)는 그대로 유효합니다. V30 은 GitHub 에서 새로 clone 해 처음부터 다시 실행합니다(§7).
