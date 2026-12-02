# 이관 기록·절차 (Phase 1–8)

## 1. 운영 기준선 (2026-12-01 실측, 읽기 전용)

| 구성요소 | 운영 버전 | 근거 |
|---|---|---|
| EC2 저장소 | `LLM-clean` @ `4db38372` (origin 동일) | `git status -sb` |
| Spring | `4db38372` — 이미지 `jaehyeon2k/studybridge-backend:latest` id `5e934764…`(EC2 로컬 빌드, push 안 됨) | `docker inspect capstone-spring`, cd.yml |
| React | `/var/www/studybridge/current → releases/13dae5e4` | `readlink` |
| FastAPI PRIMARY | ai07 `/home/ai07/capstoneLLM` `LLM-clean` @ `4db38372`, `hotfix_main:app`, 79 routes | ai07 git·openapi |
| FastAPI SECONDARY | EC2 `~/studybridge-releases/2aa62ffa`(= git `2aa62ffa` + 테스트 1개 차이), 74 routes | diff -rq |
| Docker Hub `jaehyeon2k/*` latest | backend 2026-06-25, frontend 06-15, fastapi 06-11 — 운영과 다름 | Hub API |

### as-is ↔ target 차이 분석
* **Spring**: 13dae5e4→4db38372 변경은 백엔드 8파일(문의 type 정규화, 비밀번호 찾기 SMTP 재시도·테스트)뿐. 운영 실행본이 이미 4db38372 → target = as-is.
* **React**: 13dae5e4..4db38372 사이 `frontend/` 변경 0건 → 4db38372 소스 빌드가 운영 dist 와 같은 소스. 단, 빌드 env(`.env.production` 미추적)는 Dockerfile 에 명시. as-is dist 원본은 `--target runtime-asis` 로 그대로 서빙 가능.
* **FastAPI**: secondary(2aa62ffa) 대비 4db38372 는 73파일(+11,899/-44) — `ai_gateway`, `vision`, `adaptive_planner`, `network_guard` 신규, 10개 서비스 모듈 수정. **OpenAPI 비교: 4db38372 = 2aa62ffa 의 상위집합**(추가 5개: `/api/ai/vision/analyze|health`, `/api/ai/planner/adaptive|health`, `/api/ai/gateway/status`; 이 기능들은 Spring 이 원래 PRIMARY 전용으로 호출). 공통 74개 경로의 요청 스키마 차이 0건. → target 은 primary/secondary 모두 4db38372 로 통일해도 Spring 계약 호환. 차이는 secondary 가 응답하던 경우의 내부 동작(게이트웨이·비전 등)뿐.

### ai07 미추적 파일 26개 분류 (4,086 파일)
| 분류 | 항목 | 처리 |
|---|---|---|
| 실행 필수 코드 | **없음** — 런타임이 import 하는 미추적 모듈 0개(`reinforced` 참조 grep 0건) | – |
| 학습/실험 코드 | `fastapi/app/training/studybridge_ft/balanced/reinforced/*.py`, `tests/test_reinforced_*.py`, `run_generate_reinforced.sh`, `run_qlora_*.sh` | 보존(`preserve/ai07/untracked-code-docs.tar.gz`), 이미지 제외 |
| 문서 | `FINETUNE_SAFE55_PLAN.md`, `docs/HANDOVER-*`, `docs/finetuning`, `docs/handoff`(패치 2개 포함), `docs/superpowers/specs/2026-06-23-*`, `reports/` | 보존 |
| 설정 | 없음(설정은 무시 파일 `.env` + `/etc/studybridge/ai-overrides.env` + systemd drop-in — 키 이름/비밀 아닌 값만 보존) | `preserve/ai07/config/` |
| 백업 사본 | `*.bak-*`, `scripts/start-fastapi.sh.bak-*` | 미보존(git 원본 있음) |
| 로그 | `logs/`(1,945개 21MB), `144857`(GPU 온도 가드 로그) | 미보존 |
| 감사 산출물 | `fastapi/audit_reports/`(2,108개 78MB) | 미보존(필요 시 별도 승인) |
| 빌드 산출물 | `frontend/dist/*` | 미보존(재빌드 가능) |
| 민감정보 | 미추적 파일 비밀 패턴 스캔 0건. 단 무시된 `fastapi/.env`·`.env.bak*` 16개에 실제 키 존재 | 반출 금지(키 이름만 기록) |

### 보존본 (`ops/portable/preserve/`, gitignore)
`git/studybridge-4db38372.tar.gz`, `git/fastapi-2aa62ffa.tar.gz`, `git/SHAS.txt`, `ec2/frontend-dist-13dae5e4.tar.gz`, `ec2/fastapi-secondary-2aa62ffa.sha256`, `ec2/config/{compose,nginx,systemd}`, `ai07/config/systemd-units.txt`, `ai07/untracked-code-docs.tar.gz`, `inventory/*`(이미지·컨테이너·env 키 이름·pip freeze). 비밀 스캔 통과(테스트용 더미 `AKIAIOSFODNN7EXAMPLE`, `sk-ABCDEFGHI…` 만 존재).

## 2. Phase 진행
| Phase | 상태 |
|---|---|
| 1 운영 버전·소스 보존 | 완료 |
| 2 ai07 모델·구성 조사 | 완료(MODEL_MANIFEST.json) |
| 3 Dockerfile 결함 수정·독립 아키텍처 | 완료(정적 검증) — 빌드 미수행 |
| 4 Compose·스크립트 | 완료(정적 검증·`compose config`) |
| 5 격리 빌드·테스트 | **대기 — 아래 승인 필요** |
| 6 비밀·재배포 권한 검증 | 대기 |
| 7 개인 Docker Hub push | 대기(승인 필수) |
| 8 새 환경 pull·복원 | 대기 |

## 3. 승인이 필요한 항목
1. **빌드 환경**: EC2(디스크 여유 6.4GB, 92%)·ai07 에서는 빌드하지 않는다. 후보: 개인 PC(Docker Desktop, 디스크 ≥40GB) 또는 GitHub Actions 별도 워크플로(운영 cd.yml 과 분리, 수동 트리거). fastapi 이미지 예상 크기 ~2–3GB(CPU torch).
2. **base 이미지 pull**: python:3.12.3-slim-bookworm, node:20-bookworm-slim, nginx:1.27-alpine, eclipse-temurin:21-jdk/jre, ollama/ollama:0.24.0·0.40.11, pgvector/pgvector:0.8.2-pg16, redis:7.4.9-alpine — 태그 존재·digest 를 Phase 5 에서 기록.
3. **GPU 테스트**: `verify.sh e2e`(SB_APPROVE_LLM=yes) 는 실제 추론 — ai07 이 아닌 이관 대상 GPU 서버에서.
4. **모델 반출(결정됨 2026-12-01)**: qwen3:14b = 공식 pull 후 digest(bdbd181c…) 일치 시 채택 — 레지스트리 조회상 동일. qwen3-vl:4b-instruct = ai07 블롭·manifest 백업(SHA-256 6/6 검증 완료, ≈3.34GB). *정정: 1차 보고의 '공식 pull 시 다른 모델' 판단은 틀렸다 — 레지스트리 manifest digest 가 운영과 동일(84f7ed80…). 그래도 결정에 따라 블롭 백업을 기본으로 한다.* gemma3:12b 제외. HF e5-base revision d128750597153bb5987e10b1c3493a34e5a4502a(1.1GB) 캐시 백업. 개인 저장소 업로드는 반출 권한 확인 후.
5. **소스 반출 권한**: 학교 ai07 코드/데이터의 개인 계정 이관 권한 확인.
6. **Docker Hub**: `kimdohyen` 계정 소유 확인 + private 저장소 3개 사전 생성(Hub 기본 공개설정으로 자동 생성되는 것을 막기 위해 push.sh 가 private 여부를 API 로 확인).
7. **RDS 데이터**: `backup.sh db`(RDS pg_dump, 36MB) 실행 위치·보관처.
8. **Git 반영**: `ops/portable/` 은 EC2 작업트리에 **미커밋** 상태다(기존 브랜치 직접 수정 금지). 승인 시 새 브랜치(예: `feature/portable-docker`, 기준 `4db38372`)에 커밋·push 해야 빌드 머신이 받을 수 있다. `preserve/`·`.env`·`backups/`·`state/` 는 `.gitignore` 로 제외된다.

## 4. 절차 (Phase 5 이후)
```bash
# 빌드 머신(개인 PC/CI). 운영 서버 아님.
git clone … && git checkout feature/portable-docker   # 승인 후 만들 브랜치(4db38372 + ops/portable)
cd ops/portable && cp .env.example .env    # 또는 scripts/install.sh 가 생성
scripts/verify.sh static && scripts/verify.sh config
DOCKER_BUILDKIT=1 docker build -f ops/portable/docker/fastapi.Dockerfile  --build-arg SB_GIT_SHA=4db38372 -t kimdohyen/studybridge-fastapi:4db38372 ../..
DOCKER_BUILDKIT=1 docker build -f ops/portable/docker/backend.Dockerfile  --build-arg SB_GIT_SHA=4db38372 -t kimdohyen/studybridge-backend:4db38372 ../..
DOCKER_BUILDKIT=1 docker build -f ops/portable/docker/frontend.Dockerfile --build-arg SB_GIT_SHA=4db38372 -t kimdohyen/studybridge-frontend:4db38372 ../..
scripts/verify.sh image-scan kimdohyen/studybridge-{fastapi,backend,frontend}:4db38372
# 모델: restore.sh models <백업dir> 또는 --pull, restore.sh hf <백업dir>
scripts/verify.sh contract                       # 추론 없음
SB_ALLOW_DISRUPTIVE=yes scripts/verify.sh fault  # 503 재현(테스트 스택만)
SB_APPROVE_LLM=yes scripts/verify.sh e2e         # GPU 추론
# Phase 7 (승인 후)
SB_PUSH_APPROVED=yes DOCKER_CONFIG=$HOME/.docker-sb-personal SB_HUB_USERNAME=kimdohyen SB_HUB_TOKEN=… scripts/push.sh --tag 4db38372
```
