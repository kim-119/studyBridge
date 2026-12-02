# StudyBridge 이식형 Docker 아키텍처

근거: 2026-12-01 EC2·ai07 읽기 전용 전수조사(보존본 `preserve/`, 조사 기록은 MIGRATION.md §1).

## 1. as-is — 현재 운영 (변경하지 않음)

```
브라우저 ─https─► EC2 호스트 nginx (:443, LE 인증서, /var/www/studybridge/current = 13dae5e4 dist)
   └ /api/, /ws-group → 127.0.0.1:8080 capstone-spring (jaehyeon2k/studybridge-backend:latest = 4db38372 로컬 빌드)
        ├ RDS PostgreSQL 16.14 + pgvector 0.8.2 (DB=postgres)
        ├ capstone-redis (redis 7.4.9, db0)
        ├ PRIMARY  host.docker.internal:18000 → socat 172.17.0.1:18000 → sshd 127.0.0.1:18000 ═SSH -R═► ai07 127.0.0.1:8000
        │            ai07 studybridge-ai.service: uvicorn hotfix_main:app (4db38372, 79 routes)
        │              ├ Ollama :11434 (0.24.0, qwen3:14b)          ← 텍스트
        │              ├ Ollama :11435 (0.40.11, qwen3-vl:4b-instruct) ← 비전 (user unit)
        │              ├ RDS  ← ssh -L 127.0.0.1:15432 (EC2 경유)
        │              └ Redis ← ssh -L 127.0.0.1:16379 → EC2 capstone-redis
        └ SECONDARY host.docker.internal:8000 → EC2 systemd studybridge-fastapi (release 2aa62ffa, 74 routes)
                     ├ Ollama localhost:11434 = ai07 reverse 터널  ← ai07 에 의존
                     ├ DB 127.0.0.1:15432 — EC2 에 리스너 없음(연결 불가)
                     └ REDIS_URL=capstone-redis — 호스트에서 이름 해석 불가
```

ai07 → EC2 SSH 세션 5개: `-R 18000`(FastAPI, ssh), `-R 22207`(ai07 sshd, ssh), `-R 11434`(Ollama, autossh), `-L 15432`(RDS, autossh), `-L 16379`(Redis, autossh).

## 2. target — 이 디렉터리가 만드는 구성

### 모드
| 모드 | 파일 | 용도 |
|---|---|---|
| remote | `compose.yaml` + `compose.remote.yaml` | 기존 ai07 터널·EC2 secondary 를 그대로 쓰는 as-is 재현. SSH/socat 은 호스트에 이미 있어야 하며 이 구성은 만들지 않는다 |
| standalone | `compose.yaml` + `compose.standalone.yaml` [+ `compose.gpu.yaml`] [+ `compose.localdb.yaml`] [`--profile secondary`] | 한 서버에서 전부. SSH·autossh·socat 없음 |
| test | standalone + localdb + `compose.test.yaml` `--profile test` | 격리 프로젝트(`studybridge-portable-test`), 새 DB/Redis 볼륨, 모델 볼륨만 공유 |
| media(선택) | `--profile media` | openvidu-dev 2.30.0 + coturn 4.6 (Linux, 공인 IP·TLS 필요, Docker Desktop 미지원) |

### standalone 연결 (전부 Docker 서비스 이름)
```
브라우저 → frontend(nginx:80, 공개 ${SB_HTTP_BIND}:${SB_HTTP_PORT})
            ├ /            SPA (vite build dist, try_files → index.html)
            ├ /api/        → spring:8080 (버퍼링 off, 3600s — SSE)
            ├ /ws-group    → spring:8080 (WebSocket upgrade)
            └ /openvidu/   → openvidu:4443 (profile media)
spring → fastapi-primary:8000 (PRIMARY) / fastapi-secondary:8000 (SECONDARY, profile secondary)
       → redis:6379, DB(RDS 또는 postgres:5432), S3, SMTP
fastapi-* → ollama:11434 (텍스트) / ollama-vision:11434 (비전) / redis:6379 / DB(AI_DATABASE_URL) / OpenAI / Tavily / S3
```

| 서비스 | 이미지 | 내부 포트 | 외부 공개 | 볼륨 |
|---|---|---|---|---|
| frontend | kimdohyen/studybridge-frontend:<sha> | 80 | `${SB_HTTP_BIND:-127.0.0.1}:${SB_HTTP_PORT:-8088}` | – |
| spring | kimdohyen/studybridge-backend:<sha> | 8080 | 없음(test: 127.0.0.1:18080) | – |
| fastapi-primary / -secondary | kimdohyen/studybridge-fastapi:<sha> | 8000 | 없음(test: 127.0.0.1:18100) | hf_cache |
| ollama | ollama/ollama:0.24.0 | 11434 | 없음 | ollama_models |
| ollama-vision | ollama/ollama:0.40.11 | 11434 | 없음 | ollama_vision_models |
| redis | redis:7.4.9-alpine | 6379 | 없음 | redis_data |
| postgres (localdb) | pgvector/pgvector:0.8.2-pg16 | 5432 | 없음 | postgres_data |

## 3. 환경변수 — 소스가 읽는 이름 그대로

| 연결 | 변수(읽는 곳) | remote | standalone |
|---|---|---|---|
| Spring → FastAPI PRIMARY | `FASTAPI_PRIMARY_BASE_URL`, 레거시 `FASTAPI_BASE_URL` (application.yml `ai.server.fastapi.*`) | `http://host.docker.internal:18000` | `http://fastapi-primary:8000` |
| Spring → FastAPI SECONDARY | `FASTAPI_SECONDARY_BASE_URL` (비우면 secondary 비활성) | `http://host.docker.internal:8000` | `http://fastapi-secondary:8000` (secondary 프로필) / 빈 값 |
| Spring → PDF 추출 | `FASTAPI_EXTRACTION_URL` | `…:18000/api/extract` | `http://fastapi-primary:8000/api/extract` |
| Spring ↔ FastAPI 인증 | `AI_SERVER_API_KEY` (Spring `ai.server.api-key` → `Authorization: Bearer`, FastAPI network_guard·ai_gateway·adaptive) | 동일 | 동일 값 양쪽 주입 |
| FastAPI → Ollama(텍스트) | `OLLAMA_BASE_URL` (app/core/config.py) | ai07 `http://localhost:11434` | `http://ollama:11434` |
| FastAPI → Ollama(비전) | `VISION_OLLAMA_BASE_URL`, `VISION_MODEL` (app/vision/config.py) | 기본 `127.0.0.1:11435` | `http://ollama-vision:11434` |
| FastAPI → Redis | `REDIS_URL` | `redis://127.0.0.1:16379/0` (ai-overrides.env) | `redis://redis:6379/0` |
| FastAPI → PostgreSQL | `AI_DATABASE_URL`, `VECTOR_DATABASE_URL` | `…@127.0.0.1:15432/postgres` | RDS 또는 `…@postgres:5432/…` |
| Spring → PostgreSQL | `DB_*`, `SPRING_DATASOURCE_*` | RDS | RDS 또는 `postgres` |
| Spring → Redis | `SPRING_DATA_REDIS_HOST/PORT` | `redis` | `redis` |

메모:
* `DATABASE_URL`, `AI_OLLAMA_BASE_URL`, `DB_HOST/DB_PORT`(FastAPI 측)는 ai07 `.env` 에 있지만 FastAPI 소스가 읽지 않는다 → 주입하지 않는다(정적 테스트로 강제).
* FastAPI 튜닝 값 213개는 `config/fastapi.env.example`(ai07 `.env` 중 소스가 읽는 키만, 비밀·연결 키 제외)로 옮겼다.
* `AGENT_EVENT_BUS_BACKEND=zmq` 는 ai07 systemd drop-in 값과 동일.
* 네트워크 가드: 출발지가 RFC1918(Docker 네트워크 172.16/12 포함)이면 신뢰. 그래서 FastAPI 포트를 외부에 공개하지 않는다.

## 4. FastAPI 이미지

* 기존 `fastapi/Dockerfile` 결함(정적 테스트로 고정): `app/` 미포함(→ `from app...` ImportError 로 기동 즉시 종료), CMD `main:app`(stream 라우트 없음), 의존성 미고정.
* `docker/fastapi.Dockerfile`: Python 3.12.3(ai07 venv 동일), `requirements.lock`(ai07 venv 메타데이터에서 생성한 118개 고정), `app/` + 최상위 런타임 모듈 7개 + 상태 JSON 2개, 비루트(uid 10001), `HEALTHCHECK /health`, `CMD uvicorn hotfix_main:app`.
* torch 는 CPU 휠(`2.12.1+cpu`): 컨테이너 안 torch 는 임베딩·리랭커 전용(`EMBEDDING_DEVICE=cpu`, 운영도 CPU). LLM·비전 GPU 추론은 Ollama 컨테이너.
* `redis==8.0.0` 추가: 코드가 import 하지만 `requirements.txt` 에 없다(ai07 수동 설치, EC2 secondary 미설치).
* GPU 가드: `app/ai_gateway/gpu_guard.py` 가 `nvidia-smi` 로 VRAM 을 본다. GPU 모드에서는 FastAPI 에 GPU 를 `NVIDIA_DRIVER_CAPABILITIES=utility`(텔레메트리 전용)로 붙이고 `AI_GW_GPU_GUARD=true`. CPU 모드는 `false` — 켜 두면 텔레메트리 부재로 비전 신규 적재가 거부된다(`AI_GW_UNKNOWN_TELEMETRY_VISION=deny`).
* 빌드 컨텍스트: Dockerfile 별 `<name>.Dockerfile.dockerignore` allowlist(BuildKit). 시뮬레이션 결과 fastapi 408파일/5.0MB, `*.pem`·`.env` 0건.

## 5. React / Spring 이미지
* frontend: `node:20-bookworm-slim` 에서 `npm ci && npm run build` → `nginx:1.27-alpine`. `frontend/.env.production` 이 git 미추적이라 운영 빌드 값(`VITE_AI_TIMEOUT_MS=180000`, `VITE_MAIN_LOGO_URL=/studybridge-main-logo.png`, API base 빈 값=same-origin)을 build-arg 기본값으로 명시. `--target runtime-asis` 는 보존된 운영 dist(13dae5e4) 그대로.
* nginx 템플릿은 운영 `snippets/studybridge-site-common.conf` 의 `/api`(SSE)·`/ws-group`·`/openvidu`·`/assets`·SPA 계약을 옮겼다. TLS·도메인 리다이렉트·모바일 UA 302·SEO sub_filter 는 도메인 운영 설정이라 앞단(호스트 nginx/caddy)에서 처리.
* backend: JDK 21 + Gradle wrapper 8.7 로 `bootJar` → `eclipse-temurin:21-jre`, 비루트, 비밀은 env 로만(`JWT_SECRET` 필수), 헬스체크 `GET /api/app/version`(permitAll, 5xx 아니면 정상).

## 6. Docker 밖 의존성 (독립 실행 불가 기능)
| 의존성 | 없으면 |
|---|---|
| OpenAI API(`OPENAI_API_KEY`) | 2·3차 에이전트 패스, 전문가 답변, 비전 답변 생성 실패/강등(1차 Ollama 초안은 동작) |
| Tavily(`TAVILY_API_KEY`) | 웹 근거 검색 비활성 |
| AWS S3 | 자료 업로드 원본·이미지·배너·Android 배포 불가 |
| Gmail SMTP | 비밀번호 찾기 메일 503 MAIL_NOT_CONFIGURED |
| NVIDIA GPU(≥16GB 권장) | CPU 추론은 qwen3:14b 기준 실사용 불가 수준으로 느림 |
| 공인 IP + TLS 도메인 | 그룹 화상(OpenVidu/TURN), 외부 접속 |
| Ollama 레지스트리 또는 모델 백업 | 모델 없음 → 학습메이트 답변 불가 |
