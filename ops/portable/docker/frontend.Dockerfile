# syntax=docker/dockerfile:1.7
# StudyBridge React 프론트 — 운영 빌드(vite build) + nginx 정적 서빙 + /api·/ws-group 프록시
#   target 이미지(기본, 소스 빌드):
#     docker build -f ops/portable/docker/frontend.Dockerfile -t kimdohyen/studybridge-frontend:<sha> .
#   as-is 이미지(운영 dist 13dae5e4 그대로, ops/portable/preserve 보존본이 있는 머신에서만):
#     docker build -f ops/portable/docker/frontend.Dockerfile --target runtime-asis -t kimdohyen/studybridge-frontend:asis-13dae5e4 .
#
# 주의: frontend/.env.production 은 git 미추적(.gitignore)이라 깨끗한 checkout 에선 없다. 운영 dist 를 만든 값을
#       아래 ARG 기본값으로 명시해 같은 결과를 낸다(비어 있는 API_BASE = same-origin 상대경로 /api).

FROM node:20-bookworm-slim@sha256:2cf067cfed83d5ea958367df9f966191a942351a2df77d6f0193e162b5febfc0 AS build
WORKDIR /src
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY frontend/ ./
ARG VITE_API_BASE_URL=
ARG VITE_BACKEND_URL=
ARG VITE_AI_TIMEOUT_MS=180000
ARG VITE_MAIN_LOGO_URL=/studybridge-main-logo.png
RUN test ! -e .env.production || (echo "빌드 컨텍스트에 .env.production 이 있으면 안 된다" && exit 1) \
 && npm run build

FROM nginx:1.27-alpine@sha256:65645c7bb6a0661892a8b03b89d0743208a18dd2f3f17a54ef4b76fb8e2f2a10 AS nginx-base
ENV SPRING_UPSTREAM=spring:8080 \
    OPENVIDU_UPSTREAM=openvidu:4443
COPY ops/portable/docker/nginx/studybridge.conf.template /etc/nginx/templates/default.conf.template
RUN rm -f /etc/nginx/conf.d/default.conf
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1/ || exit 1

FROM nginx-base AS runtime-asis
ADD ops/portable/preserve/ec2/frontend-dist-13dae5e4.tar.gz /tmp/asis/
RUN cp -a /tmp/asis/13dae5e4/. /usr/share/nginx/html/ && rm -rf /tmp/asis

FROM nginx-base AS runtime
ARG SB_GIT_SHA=unknown
LABEL org.opencontainers.image.title="studybridge-frontend" \
      org.opencontainers.image.revision="${SB_GIT_SHA}"
COPY --from=build /src/dist/ /usr/share/nginx/html/
