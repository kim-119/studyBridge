# syntax=docker/dockerfile:1.7
# StudyBridge Spring Boot 백엔드 — 이식용 이미지 (운영 4db38372 기준)
#   docker build -f ops/portable/docker/backend.Dockerfile --build-arg SB_GIT_SHA=$(git rev-parse --short HEAD) \
#     -t kimdohyen/studybridge-backend:<sha> .
# 운영(backend/Dockerfile)과 같은 JDK 21 + Gradle wrapper(8.7) 빌드를 쓰되, 실행 단계는 JRE 로 분리하고 비루트로 돈다.
# 비밀(JWT_SECRET, DB/SMTP/AWS/AI 키)은 이미지에 넣지 않는다 — compose env_file/environment 로만 주입한다.

FROM eclipse-temurin:21-jdk@sha256:928e6025be4491872ec701d072bf7a0699a91555b7a346b02b54f3729d832bea AS build
WORKDIR /src
COPY backend/gradle gradle
COPY backend/gradlew backend/build.gradle ./
RUN sed -i 's/\r$//' gradlew && chmod +x gradlew && ./gradlew --no-daemon dependencies > /dev/null || true
COPY backend/src src
RUN ./gradlew --no-daemon clean bootJar -x test \
 && rm -f build/libs/*-plain.jar \
 && test "$(ls build/libs/*.jar | wc -l)" -eq 1 \
 && cp build/libs/*.jar /tmp/app.jar

FROM eclipse-temurin:21-jre@sha256:efbdac94c75eb3fb454923e1e312e3b4756a737bc2fc195b5d4d49f288c498b3 AS runtime
ARG SB_GIT_SHA=unknown
LABEL org.opencontainers.image.title="studybridge-backend" \
      org.opencontainers.image.revision="${SB_GIT_SHA}" \
      org.opencontainers.image.source="https://github.com/kim-119/studyBridge"
RUN apt-get update && apt-get install -y --no-install-recommends curl && rm -rf /var/lib/apt/lists/* \
 && useradd --uid 10001 --create-home app
WORKDIR /app
COPY --from=build /tmp/app.jar /app/app.jar
ENV TZ=Asia/Seoul SB_GIT_SHA=${SB_GIT_SHA}
USER app
EXPOSE 8080
# 인증 없는 공개 GET(/api/app/version, SecurityConfig permitAll). 릴리즈 메타가 없으면 404 이므로 "HTTP 응답이 오고 5xx 아님"으로 판정.
HEALTHCHECK --interval=30s --timeout=5s --start-period=120s --retries=3 \
  CMD code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/api/app/version) && [ "$code" != "000" ] && [ "$code" -lt 500 ]
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
