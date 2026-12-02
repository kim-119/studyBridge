# ADR-0001 이식형 Docker 기준선: 버전 고정과 운영 대비 의도적 차이

- 상태: 승인(사용자 결정 2026-12-01) / Phase 5 실측으로 확정 예정 항목은 "검증 대기" 표기
- 범위: `ops/portable/` (feature/portable-docker)
- 원칙: 존재하지 않는 버전을 임의로 최신으로 바꾸지 않는다. 운영(ai07 4db38372, EC2 4db38372/13dae5e4/2aa62ffa)과 다른 점은 모두 여기 기록한다.

## 결정 목록

| # | 결정 | 이유 | 영향 범위 | 근거/검증 |
|---|---|---|---|---|
| 1 | FastAPI Python `3.12.3` 고정 (`python:3.12.3-slim-bookworm@sha256:afc139a0…`) | ai07/EC2 운영 venv 가 3.12.3 | FastAPI 이미지 | Hub 태그 존재·amd64 확인. **단점**: 2024-05 이미지라 OS 패키지 보안 패치가 오래됨 → Phase 6 취약점 스캔 결과로 3.12.x 최신 패치 상향을 별도 ADR 로 판단 |
| 2 | torch `2.12.1+cpu` (CUDA 휠 대신) | 컨테이너 안 torch 는 임베딩(e5-base)·리랭커 CPU 추론 전용, 운영도 `EMBEDDING_DEVICE=cpu`. LLM·비전 GPU 추론은 Ollama | 이미지 크기 수 GB 감소, nvidia-*/triton 제외 | download.pytorch.org/whl/cpu 에 `cp312 manylinux_2_28_x86_64` 휠 존재 확인(2026-12-01). 버전은 운영과 동일 |
| 3 | `redis==8.0.0` 를 lock 에 추가 | 코드 4개 모듈이 `import redis`, requirements.txt 누락. ai07 수동 설치본 버전 | 운영 EC2 secondary 는 redis 미설치였음 → secondary 의 Redis 기능이 이미지에서는 동작 | PyPI 휠 확인 |
| 4 | 학습 전용(peft, trl, bitsandbytes, accelerate, datasets), 선택(tensorflow, asyncpg) 미포함 | 런타임 미사용. tensorflow·asyncpg 는 try/except 폴백이고 ai07 운영에도 asyncpg 없음 | 운영과 동일 동작(학습 시간 예측 가중평균 폴백) | 정적 import 분석 |
| 5 | `kiwipiepy_model==0.23.0` 는 sdist 전용 | PyPI 에 휠 없음(데이터 패키지) | 빌드 시 sdist 설치 필요 | **검증 대기**: Phase 5 `pip install` |
| 6 | 공식 `ollama/ollama:0.24.0`, `ollama/ollama:0.40.11` 사용(커스텀 이미지·저장소 없음) | 두 운영 버전 모두 공식 태그 존재·amd64 | `kimdohyen/studybridge-ollama` 불필요 | Hub 확인(index digest a6149234…/dea72d1e…) |
| 7 | 모든 베이스 이미지 `tag@sha256` 고정 | 재현성. 태그 이동 방지 | Dockerfile 3종, compose | redis/openvidu/coturn 은 EC2 운영 digest 와 동일 |
| 8 | qwen3:14b = 공식 pull 후 tag digest 비교, 다르면 불채택 | 사용자 결정. 레지스트리 manifest digest 가 운영과 동일(bdbd181c…, 2026-12-01) | 9.3GB 전송 불필요 | `restore-models.ps1 -PullText` 가 불일치 시 실패 |
| 9 | ~~qwen3-vl:4b-instruct = ai07 블롭·manifest 백업(공식 pull 안 함)~~ **→ ADR-0002 D1 로 대체(2026-12-01 사용자 지시: digest 동일 시 공식 pull 우선, 블롭 백업은 대체 경로)** | 사용자 결정. 비전 Ollama 0.40.11 의 실제 파일 보존 | 3.34GB 전송(반출 승인 후) | ai07 블롭 6/6 SHA-256 일치. *1차 보고의 "공식 pull 시 다른 모델" 은 오류였다 — 레지스트리 digest 동일(84f7ed80…)* |
| 10 | gemma3:12b 이관 제외 | 코드·env 미참조, Gemma 약관 | – | grep 0건 |
| 11 | FastAPI GPU 텔레메트리: GPU 모드 `NVIDIA_DRIVER_CAPABILITIES=utility`+`AI_GW_GPU_GUARD=true`, CPU 모드 `false` | `app/ai_gateway/gpu_guard.py` 가 프로세스 안 `nvidia-smi` 로 VRAM 판단, 텔레메트리 없으면 비전 적재 거부 | 비전 기능 | **검증 대기**: Phase 5 GPU 가드 테스트 |
| 12 | 두 Ollama 가 GPU 1장 공유 — 인스턴스별 제한(비전 MAX_LOADED=1/NUM_PARALLEL=1)만으로 전체 VRAM 상한이 보장되지 않음 | 운영과 동일 구조 유지 | 전역 제어는 FastAPI AI Gateway(TEXT_SLOTS=1, VISION_SLOTS=1, footprint 10600/4800MiB) 에만 의존 | **검증 대기**: 동시 텍스트+비전 요청 시 거부/대기 동작 실측. Gateway 를 우회하는 경로(직접 Ollama 호출)는 없어야 함 |
| 13 | 같은 호스트 primary/secondary = `secondary` 프로필 | Spring failover 경로 유지용 | 애플리케이션 프로세스 장애 대응만. **물리 서버 HA 아님** | 이름을 `ha` → `secondary` 로 변경 |
| 14 | FastAPI 에 `DATABASE_URL`, `AI_OLLAMA_BASE_URL` 주입 안 함 | 소스가 읽지 않음(ai07 .env 잔재) | 없음 | 정적 테스트 `test_env_names_exist_in_source` |
| 15 | React 운영 빌드 값 build-arg 명시 | `frontend/.env.production` git 미추적 | 로고·AI 타임아웃이 운영과 같아짐 | 정적 테스트 |
| 16 | 개인 환경 비밀은 새로 생성 | 운영 JWT/AI 키/DB 비밀번호 재사용 금지 | install.sh/ps1 가 랜덤 생성 | – |
