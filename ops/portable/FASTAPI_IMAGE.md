# StudyBridge FastAPI 이미지 — 설치 매뉴얼 (`kimdohyen/studybridge-fastapi:4db38372`)

ai07 에서 운영하던 FastAPI 애플리케이션(4db38372, `hotfix_main:app`)만 담은 이미지다. **모델 가중치·DB·Ollama 는 들어 있지 않다** —
실행할 때 외부 서비스로 연결한다. 검증: 2026-12-01 Windows(Docker Desktop 29.4.0) — 로그 `state/windows-validation-20261201/logs/`(gitignore).

## 1. 이미지 정보

| 항목 | 값 |
|---|---|
| 이미지 | `kimdohyen/studybridge-fastapi:4db38372` (Docker Hub private, push 후 §8 에 레지스트리 digest 기록) |
| 로컬 이미지 ID(index digest) | `sha256:8354e8b66acf1f9bc2d39cd46f708f7cee5996fc9942d18db160b3de08b402af` |
| 라벨 | `org.opencontainers.image.revision=4db38372`, `source=https://github.com/kim-119/studyBridge` |
| 베이스 | `python:3.12.3-slim-bookworm@sha256:afc139a0…` (ai07 venv 와 같은 Python 3.12.3) |
| 플랫폼 / 크기 | linux/amd64 / 압축 0.74GB(`docker save`), 풀린 크기 3.1GB, 레이어 12 |
| 실행 | `python -m uvicorn hotfix_main:app --host 0.0.0.0 --port 8000`, 사용자 uid 10001(비루트), 포트 8000 |
| 헬스체크 | `GET /health` (30s 간격, start-period 180s) |
| 의존성 | `ops/portable/fastapi/requirements.lock` 117개 고정 + `pip check` 통과, `torch==2.12.1+cpu`(CUDA 없음) |
| 포함 코드 | `/app` 407개 파일 — **git 4db38372 와 바이트 일치 407/407**, CRLF 0. 멀티에이전트·RAG·Vision·SSE·요약/퀴즈/로드맵/마인드맵/시맨틱그래프·AI Gateway(GPU Guard, failover) 전부 |
| 제외 | 학습 전용 `app/training/studybridge_ft`(29개), 모델 가중치, `.env`/`*.pem`/로그 |

## 2. 외부 의존성 (이미지 밖)

| 의존성 | 운영 기준 | 연결 변수 | 없으면 |
|---|---|---|---|
| Ollama(텍스트) | 0.24.0 + `qwen3:14b`(digest `bdbd181c…`) | `OLLAMA_BASE_URL`, `OLLAMA_MODEL` | 채팅·요약·퀴즈 등 답변 불가 |
| Ollama(비전) | 0.40.11 + `qwen3-vl:4b-instruct`(`84f7ed80…`) | `VISION_OLLAMA_BASE_URL`, `VISION_MODEL` | 화면 분석 불가 |
| Redis | 7.4.x | `REDIS_URL` | 세션·캐시 기능 강등 |
| PostgreSQL 16 + pgvector 0.8.2 | `vector` 확장 + `rag.document_chunk` | `AI_DATABASE_URL`, `VECTOR_DATABASE_URL` | RAG 불가. 빈 DB 는 `db/initdb/10-ai-schema.sql` 적용 |
| 임베딩 모델 | `intfloat/multilingual-e5-base@d1287505…`(CPU) | `HF_HOME=/models/hf` 볼륨 | 첫 사용 시 허브 다운로드(인터넷) |
| OpenAI / Tavily / S3 | 선택 | `OPENAI_API_KEY` 등 | 해당 기능 불가/강등 |

## 3. 실행

```powershell
# 1) 양식 복사 후 값 채우기 (채운 파일은 git·업로드 금지)
Copy-Item ops\portable\config\fastapi.runtime.env.example fastapi.runtime.env
notepad fastapi.runtime.env        # AI_SERVER_API_KEY(Spring 과 같은 값), Ollama/Redis/DB 주소

# 2) 실행 — 튜닝 값(config/fastapi.env.example) 먼저, 연결 양식을 '뒤'에(뒤 --env-file 이 우선)
docker run -d --name studybridge-fastapi --restart unless-stopped `
  -p 127.0.0.1:8000:8000 `
  --env-file ops\portable\config\fastapi.env.example `
  --env-file fastapi.runtime.env `
  -v studybridge_hf_cache:/models/hf `
  kimdohyen/studybridge-fastapi:4db38372

# 3) 확인
curl.exe http://127.0.0.1:8000/health          # {"status":"ok",...}
docker inspect studybridge-fastapi --format '{{.State.Health.Status}}'   # healthy
```
* **8000 포트를 외부에 공개하지 않는다.** `network_guard` 가 RFC1918(사설망) 출발지를 신뢰하므로 `127.0.0.1` 또는 내부 Docker 네트워크에만 둔다.
* GPU 텔레메트리(GPU 가드)를 쓰려면 `--gpus all -e NVIDIA_DRIVER_CAPABILITIES=utility -e AI_GW_GPU_GUARD=true`.
* 전체 스택(Spring·React·Ollama·DB 포함)은 `ops/portable/README.md` 의 compose 구성을 쓴다.

## 4. 검증 결과 (2026-12-01, 실제 실행 기준)

| 항목 | 결과 | 근거 |
|---|---|---|
| 이미지 빌드(BuildKit, linux/amd64) | PASS | lock 설치·`pip check`·kiwipiepy_model sdist |
| 소스 동일성(git 4db38372) | PASS | `/app` 407/407 blob 해시 일치, CRLF 0 |
| Python import | PASS | `hotfix_main` + `app.*` 339개 모듈 import 실패 0(네트워크 없음) |
| API Route | PASS | OpenAPI 79 경로(ai07 운영 79), `/api/ai/multi-chat/stream`·vision·gateway·planner·roadmap·extract 존재 |
| Entrypoint / Healthcheck | PASS | 기본 CMD 로 healthy(~10s), uid 10001 |
| 내부 인증 계약 | PASS | 무인증 401 / 오인증 401 / 정인증 400(본문 검증) |
| 실행 명령(§3) | PASS | 양식+튜닝 env 로 healthy, 호스트 `/health` 200, env 우선순위 확인 |
| 비밀 스캔(평탄화) | PASS | 64,101 항목 위반 0 |
| 비밀 스캔(레이어별 12개, whiteout 포함) | PASS | 위반 0 (공개 CA 번들 1건은 오탐 — 근거 확인 후 허용목록) |
| 빌드 history / ENV 비밀 | PASS | 0건 |
| SBOM | PASS | SPDX 2.3, 451 패키지(`state/.../sbom-studybridge-fastapi-4db38372.spdx.json`) |
| 취약점 스캔 | **FAIL(기준 미달, 결정 대기)** | Critical 24 / High 171 — §5 |
| 실제 LLM·비전 추론, RAG 적재·검색 E2E | NOT TESTED | 범위 제외(모델·Ollama 미구축) |
| Spring 연동·SSE 실스트림·failover | NOT TESTED(이번 이미지) | 직전 full-stack 단계에서 계약 테스트 6개 PASS(같은 소스, CRLF 빌드), 추론 없음 |
| Docker Hub push / pull | 대기 | 사용자 승인·로그인 후 §8 |

## 5. 취약점 기준선 (docker scout, 2026-12-01)
합계 Critical 24 · High 171 · Medium 166 · Low 160 (취약 패키지 35). 그중 베이스 `python:3.12.3-slim`(2024-05)이 C14 · H87.
* OS: openssl ×6, perl ×5, expat ×2, krb5 ×1, tiff ×1(수정판 없음) — 베이스 이미지 갱신으로 대부분 해소
* Python: pillow 12.2.0(→13.0.0, 5건), certifi(→2026.10.19), anyio(→4.14.2), sentence-transformers(→5.6.0)

운영(ai07)과 같은 버전을 의도적으로 고정한 결과다(ADR-0001 #1). 버전 상향은 운영과 다른 런타임이 되므로 ADR-0002 D8 에서 사용자 결정을 받는다.

## 6. Pull (다른 PC/서버)
```powershell
$env:DOCKER_CONFIG = "$env:USERPROFILE\.docker-sb-personal"     # 격리 인증 디렉터리
docker login -u kimdohyen                                        # 비밀번호 = Docker Hub PAT(Read)
docker pull kimdohyen/studybridge-fastapi:4db38372
docker image inspect kimdohyen/studybridge-fastapi:4db38372 --format '{{index .Config.Labels "org.opencontainers.image.revision"}}'   # 4db38372
```

## 7. 알려진 제약
* Windows 에서 `scripts/push.sh`·`verify.sh image-scan` 은 `python3`(Microsoft Store 스텁) 때문에 그대로 돌지 않는다 → §8 PowerShell 절차와 `python -I scripts/lib/image_scan.py` 를 직접 사용.
* 기존 앱 결함(이관 무관, 운영 동일): RAG 검색에 `material_id=None` 을 넘기면 psycopg3 `IndeterminateDatatype` 로 실패.
* 운영 DB 의 `rag` 스키마 정확한 DDL 은 저장소에 없다 — `db/initdb/10-ai-schema.sql` 은 코드가 쓰는 컬럼 기준.

## 8. Push 기록
| 시각(UTC) | 태그 | 레지스트리 digest | private 확인 |
|---|---|---|---|
| (승인 대기) | `4db38372` | | |
