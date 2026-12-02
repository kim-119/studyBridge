# TEST REPORT — Phase 1–4 (2026-12-01, 운영 EC2 에서 정적 검증만, 운영 무변경)

실행 환경 제약: 운영 EC2 에서 수행 → **이미지 빌드·pull·컨테이너 기동·GPU 추론은 하지 않았다**(지시사항). 아래 "실행됨" 은 실제 명령 결과, "미검증" 은 Phase 5 격리 환경에서 할 일.

## 1. 실행됨

### 정적 계약 테스트 — `scripts/verify.sh static`
`Ran 50 tests … OK (skipped=1)` — skip 1건은 `pwsh` 미설치로 `install.ps1` 구문 검사(Windows 에서 수행 필요).

TDD 순서: 테스트 작성 → RED(31 실패/에러, 레거시 결함 증명 2건만 통과) → 구현 → GREEN. 구현 중 테스트가 잡은 실제 결함:
| 테스트 | 잡아낸 것 | 조치 |
|---|---|---|
| `LegacyDockerfileDefect` (통과=결함 존재 증명) | 기존 `fastapi/Dockerfile` 이 `app/` 미복사, CMD `main:app` | portable Dockerfile 에서 수정 |
| `test_every_statically_imported_module_reaches_image` | hotfix_main 정적 import 폐포 225개 로컬 모듈이 전부 이미지에 들어가는지 | `app/` 전체 + 최상위 7개 COPY |
| `test_runtime_imports_are_satisfied` / `test_redis_client_included…` | `redis` 가 requirements.txt 에 누락 | lock 에 `redis==8.0.0` |
| `test_env_names_exist_in_source` | compose 에 넣은 `DATABASE_URL` 을 FastAPI 소스가 읽지 않음 | 제거 |
| 〃 (relaxed binding) | `OPENVIDU_URL` 은 Spring relaxed binding(`openvidu.url`)으로 읽힘 | 테스트가 relaxed binding 인식 |
| `GpuOverlay` | GPU 가드(nvidia-smi) 부재 시 비전 적재 거부 | GPU 모드 utility 텔레메트리 / CPU 모드 가드 off |
| `test_real_worktree_context_has_no_forbidden_files` | 실제 작업트리(미추적 `fastapi/studybridge2026.pem`, `.env`, `.venv` 존재)에서 컨텍스트 시뮬레이션 | `*.pem`·`.env` 0건, fastapi 408파일/5.0MB |
| `test_no_forbidden_commands` | 스크립트 메시지에 `docker login` 문자열 | 문구 수정 |

### Compose 구성 검증 — `scripts/verify.sh config`
remote / standalone / standalone+gpu / standalone+localdb / standalone+gpu+localdb+test(+secondary,+test 프로필) 5조합 모두 `config OK`.

### 이미지 비밀 스캐너 자체 검증
합성 tar 로: `app/studybridge2026.pem`, 루트 `.env`, 실제 형태 `sk-…` 키 → 탐지(rc=1). AWS 공식 더미 `AKIAIOSFODNN7EXAMPLE`, `etc/ssl/certs/*.pem` → 허용. (`lstrip("./")` 로 루트 `.env` 를 놓치던 버그를 이 과정에서 발견·수정.)

### 운영 대조(읽기 전용)
* primary(ai07 4db38372) vs secondary(EC2 2aa62ffa) OpenAPI: 79 vs 74, 차이 5개(전부 primary 전용 기능), 공통 경로 requestBody 차이 0.
* RDS: PostgreSQL 16.14, `vector 0.8.2`, public 47 테이블, 36MB (ai07 RDS 터널 경유 SELECT 만).
* Ollama: 0.24.0(qwen3:14b, gemma3:12b) + 0.40.11(qwen3-vl:4b-instruct), 로드된 모델 0개(`/api/ps`), 추론 미실행.
* 보존본 비밀 스캔: 통과(테스트 더미만).
* 모델 백업 파일목록 생성 로직: 가짜 트리로 dry-run — qwen3:14b manifest+blob 6개, 비전 7개(gemma3 제외).

### 빌드 전 레지스트리 검증 (2026-12-01, EC2 에서 HTTP 조회만 — pull/빌드 없음)
| 항목 | 결과 |
|---|---|
| 베이스 이미지 11개 태그 존재·linux/amd64 | 전부 OK, index digest 로 고정(ADR #7). redis/openvidu/coturn digest = EC2 운영 이미지 |
| `torch==2.12.1+cpu` | download.pytorch.org/whl/cpu 에 cp312 manylinux_2_28 x86_64 휠 존재 |
| lock PyPI 핀 117개(torch 제외) | 116 linux 휠 / 1 sdist 전용(`kiwipiepy_model==0.23.0`, 설치는 빌드에서 확인) |
| npm `package-lock.json` ↔ `package.json` | dependencies·devDependencies 일치(lockfileVersion 3, 474 packages) |
| Ollama 레지스트리 manifest | `qwen3:14b` = 운영 `bdbd181c…`, `qwen3-vl:4b-instruct` = 운영 `84f7ed80…` (동일) |
| ai07 비전 블롭 SHA-256 | 6/6 파일명 일치, 반출 목록 7파일 3,337,235,709 B 존재 확인 |
| Gradle 의존성 | NOT TESTED(빌드 시 확인) |

## 2. 미검증 (Phase 5 — 격리 빌드·GPU 환경 필요)
| 항목 | 방법 | 비고 |
|---|---|---|
| FastAPI 컨테이너 기동 / app import / hotfix_main 라우트 79개 | `verify.sh contract` (`test_hotfix_main_route_surface`) | 정적으로는 통과 |
| requirements.lock 설치 가능성(`torch==2.12.1+cpu` 휠 존재, `pip check`) | Dockerfile deps 스테이지 | 해시 고정 미적용 |
| Spring↔FastAPI 연결, AI_SERVER_API_KEY 인증(401/401/400) | `verify.sh contract` (`test_internal_auth_contract`) | 추론 없음 |
| Redis / PostgreSQL(pgvector) / Ollama / HF 캐시 연결 | `verify.sh deps` | |
| 모델 로딩·digest | `verify.sh models`, `restore.sh models` | 레지스트리 manifest 는 운영과 동일(2026-12-01 조회), 비전은 블롭 백업 기본 |
| SSE first event, 학습메이트 질문·응답 | `SB_APPROVE_LLM=yes verify.sh e2e` | GPU 부하 |
| Primary/Secondary failover, 503 재현 | `SB_ALLOW_DISRUPTIVE=yes verify.sh fault` (`--secondary` 설치) | 테스트 스택만 정지 |
| Frontend production build / nginx SPA·/api 프록시 | 이미지 빌드 + `test_spa_served_and_fallback` | `npm run build` 미실행(프론트 소스 무변경) |
| 이미지 레이어·히스토리 비밀 스캔(실이미지) | `verify.sh image-scan …` | |
| base 이미지 태그 존재·digest(ollama 0.24.0/0.40.11, redis 7.4.9-alpine, pgvector 0.8.2-pg16 등) | pull 시 기록 | |
| install.ps1 구문·동작 | Windows PowerShell 7 | |
| Docker Hub API(로그인·private 확인) 응답 형식 | push.sh 드라이런 | |

## 3. Windows HTTP 503 — 현재 판단 (확정 아님)
Spring 은 `/api/agent-rooms/{id}/chat/stream` 에서 PRIMARY·SECONDARY·non-stream 폴백이 **첫 이벤트 전에 모두 실패**하면 `503 {code: AI_UPSTREAM_UNAVAILABLE}` 을 낸다(`AiMultiChatFailoverService`, `ChatService`). `/api/learning-mate/chat` 은 실패를 200+`AI_ERROR` 로 감싸므로 503 을 내지 않는다.
원인 후보(근거 수준):
1. 기존 `fastapi/Dockerfile` 이미지가 `app/` 누락으로 기동 즉시 종료(코드 근거 확실, Windows 로그 미확보).
2. Spring 기본 URL(`host.docker.internal:18000/8000`)에 Windows 에서 응답자가 없음.
3. `main:app` 이미지라 stream 라우트 부재 → 프로브가 stream 건너뜀 → non-stream 도 실패 시 503.
4. FastAPI 의존성(Ollama `localhost`, DB `127.0.0.1:15432`, `REDIS_URL=capstone-redis`) 미해결로 요청 처리 실패.
5. Hub 의 2026-06 이미지 사용.
**확정 절차**: Windows 에서 `.\scripts\install.ps1 -Diagnose`(또는 `docker compose logs fastapi`, `docker inspect` exit code, Spring `AI-UPSTREAM` 로그) 출력 확보 → 후보 1/2/3/4 중 판정. 그 전까지 원인을 확정하지 않는다.

### 3-1. Windows 진단 결과 (2026-12-01, `diagnose-windows.ps1` 실제 실행 — PowerShell 7.7.0, exit 0)
* **C1 근거 있음(확정)**: 기존 컨테이너 `studybridge-ai`(이미지 `kimdohyen/studybridge:fastapi-latest`, 2026-11-18 빌드)가 기동 0.5초 만에 `exit 1` —
  `ModuleNotFoundError: No module named 'app'`(`/app/main.py:28`). `/app` 에는 `main.py rag.py agent_*_policy.py requirements.txt` 뿐이고 기존 `fastapi\Dockerfile` 이 `app/` 를 COPY 하지 않는다.
* **C3 근거 있음(확정)**: 같은 이미지 CMD = `uvicorn main:app`(stream compat 라우트 없음).
* C2 근거 없음: Windows 에 Spring 컨테이너가 남아 있지 않아 Spring 쪽 `AI_UPSTREAM_UNAVAILABLE` 로그는 관찰 불가. C4 근거 없음(의존성 접속 전 import 단계에서 종료). **C5 배제**(이미지 2026-11-18).
* 판정: FastAPI 프로세스가 기동할 수 없었으므로(C1) Spring 이 어떤 URL 을 보든 모든 업스트림이 실패 → 503. portable 이미지는 `app/` 포함 + `hotfix_main:app` 으로 두 원인을 모두 제거했다
  (FASTAPI_IMAGE.md §4: import 339 모듈 실패 0, OpenAPI 79, healthy). Spring 503 경로의 직접 재현(fault 테스트)은 범위 축소로 NOT TESTED.

## 4. Android 통합·MinIO·오프라인 패키지 검증 (2026-12-01, Windows 실측)
상세·명령·증빙 색인: [ANDROID_INTEGRATION.md](ANDROID_INTEGRATION.md). 요약:
| 묶음 | 결과 |
|---|---|
| 백엔드 S3 엔드포인트 변경 TDD | RED 6 → GREEN 8/8, Linux 전체 702 tests 0 fail/0 error(25 skip, 변경 전과 동일). Windows 로컬의 Planner PDF 3건 실패는 `/tmp` 경로(환경) |
| 정적 계약 | 100/100(기존 88 + MinIO·TLS 12) |
| HTTPS 공개 주소 API(full) | PASS 22 · NOT TESTED 3(LLM) · BLOCKED 1(화상) · FAIL 0 |
| 컨테이너 재생성 후 영속 | PASS 5/5(DB 행 + MinIO 객체 SHA-256) |
| 실제 APK ↔ 서버(에뮬레이터 Pixel_10 API 36.1) | PASS 16/16(회원가입·로그인 화면, Keystore 세션, MinIO 업·다운로드, PDF 미리보기, SSE, WSS 채팅, 웹↔앱 동기화) |
| Android 운영 경로 회귀 | test:mobile 438/438, lint:mobile·testDebugUnitTest·lintDebug OK, `app-debug.apk` 패키지·경로·NSC 무변화 |
| 오프라인 패키지 | 이미지 12개 save→untag→load→ID 일치, 격리 스택(pull 금지)에서 덤프+파일 이전 후 영속 5/5·full 22 PASS |
| 모델 | qwen3:14b·qwen3-vl:4b-instruct 미설치(볼륨 32KB) — 다운로드·추론 금지 지시로 NOT TESTED(MODEL_RESTORE.md) |
