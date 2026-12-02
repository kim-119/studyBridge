# StudyBridge app 이미지 = 공식 nginx + APK 배포 안내 페이지·설정. APK 자체는 넣지 않는다(서버마다 주소·CA 가 달라
# compose 가 app/release 를 /srv/files/downloads/android 에 마운트한다 — 현재 APK 에는 TURN 자격증명이 있어 이미지 배포 대상에서 제외).
# 빌드(컨텍스트 = ops/studybridge): docker build -f docker/app.Dockerfile -t kimdohyen/studybridge:app-r20261202 .
FROM nginx:1.27-alpine@sha256:65645c7bb6a0661892a8b03b89d0743208a18dd2f3f17a54ef4b76fb8e2f2a10
LABEL org.opencontainers.image.title="studybridge-app" \
      org.opencontainers.image.version="r20261202" \
      org.opencontainers.image.description="StudyBridge Android APK download server (nginx static; APK mounted at runtime)" \
      org.opencontainers.image.source="https://github.com/kim-119/studyBridge" \
      org.opencontainers.image.base.name="nginx:1.27-alpine"
COPY config/nginx/app.conf /etc/nginx/conf.d/default.conf
COPY app/www/ /srv/site/
RUN mkdir -p /srv/files/downloads/android
