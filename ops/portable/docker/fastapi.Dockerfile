# syntax=docker/dockerfile:1.7
# StudyBridge FastAPI AI 서버 — 이식용 이미지 (운영 엔트리포인트 hotfix_main:app 재현)
#
# 빌드 컨텍스트 = 저장소 루트. 이 파일 옆의 fastapi.Dockerfile.dockerignore(allowlist)가 컨텍스트를 최소화한다
# (BuildKit 필요 — Docker Desktop / Docker Engine 23+ 기본값).
#   docker build -f ops/portable/docker/fastapi.Dockerfile -t kimdohyen/studybridge-fastapi:<sha> .
#
# 기존 fastapi/Dockerfile 과의 차이(결함 수정):
#   * app/ 패키지와 hotfix_main/compat 모듈 전체를 포함한다(기존: main.py 등 4개만 → `from app...` 에서 기동 실패).
#   * CMD 가 운영과 같은 hotfix_main:app(= main:app + /api/ai/multi-chat/stream compat 라우터)이다.
#   * 의존성은 ai07 운영 venv 기준 requirements.lock 으로 고정, Python 3.12.3 고정.
#   * 비밀(.env, *.pem)·가중치·로그는 컨텍스트에서부터 제외되고, 모델은 볼륨(HF_HOME)으로 붙인다.

# ai07/EC2 운영 venv 와 같은 Python 3.12.3 (digest 고정은 Phase 5 격리 빌드에서 확인 후 MIGRATION.md 에 기록)
FROM python:3.12.3-slim-bookworm@sha256:afc139a0a640942491ec481ad8dda10f2c5b753f5c969393b12480155fe15a63 AS base
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1
# OCR(OCR_ENABLED=true, OCR_LANG kor) + PDF 렌더링 폰트. 기존 Dockerfile 의 시스템 패키지 유지.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      tesseract-ocr tesseract-ocr-kor fonts-nanum libgl1 libglib2.0-0 \
 && rm -rf /var/lib/apt/lists/*

FROM base AS deps
COPY ops/portable/fastapi/requirements.lock /tmp/requirements.lock
RUN python -m venv /opt/venv \
 && /opt/venv/bin/pip install --upgrade "pip==26.2.1" \
 && /opt/venv/bin/pip install -r /tmp/requirements.lock \
 && /opt/venv/bin/pip check

FROM base AS runtime
ARG SB_GIT_SHA=unknown
LABEL org.opencontainers.image.title="studybridge-fastapi" \
      org.opencontainers.image.revision="${SB_GIT_SHA}" \
      org.opencontainers.image.source="https://github.com/kim-119/studyBridge"
COPY --from=deps /opt/venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH \
    HF_HOME=/models/hf \
    SB_GIT_SHA=${SB_GIT_SHA}

RUN useradd --uid 10001 --create-home --home-dir /home/app app \
 && mkdir -p /app /models/hf \
 && chown app:app /app /models/hf
WORKDIR /app

# 코드(root 소유 = 읽기 전용) — hotfix_main 이 import 하는 전체 런타임 트리
COPY fastapi/app /app/app
COPY fastapi/hotfix_main.py fastapi/main.py fastapi/multi_chat_stream_compat.py fastapi/extract_compat.py fastapi/quiz_text_compat.py fastapi/agent_quality_policy.py fastapi/agent_feedback_policy.py /app/
# 런타임에 읽고/갱신하는 상태 파일(training_status_routes, auto_retrain_runner)은 앱 사용자 소유
COPY --chown=app:app fastapi/training_status.json fastapi/auto_retrain_config.json /app/

USER app
EXPOSE 8000
# /health 는 network_guard 예외 경로(GET)라 인증 없이 200. 라우트 표면 검증은 verify.sh 가 /openapi.json 으로 한다.
HEALTHCHECK --interval=30s --timeout=5s --start-period=180s --retries=3 \
  CMD python -c "import sys,urllib.request; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=4).status == 200 else 1)"
CMD ["python", "-m", "uvicorn", "hotfix_main:app", "--host", "0.0.0.0", "--port", "8000"]
