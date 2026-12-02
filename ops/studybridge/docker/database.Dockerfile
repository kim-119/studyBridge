# StudyBridge 배포용 DB 이미지 = 공식 pgvector + 초기화 SQL(역할·확장·스키마·DML·DCL) + 코드 호환 패치
# 운영 사용자 데이터·실제 비밀번호는 넣지 않는다: 비밀번호는 실행 시 환경변수(POSTGRES_PASSWORD, DB_APP_PASSWORD)로만 받는다.
# 빌드(컨텍스트 = ops/studybridge/database): docker build -f ../docker/database.Dockerfile -t kimdohyen/studybridge:database-r20261202 .
FROM pgvector/pgvector:0.8.2-pg16@sha256:00ba258a66dac104fd5171074a0084462a64a1369d8513f3d0a634e2f24d15bc
LABEL org.opencontainers.image.title="studybridge-database" \
      org.opencontainers.image.version="r20261202" \
      org.opencontainers.image.description="PostgreSQL 16 + pgvector 0.8.2 + StudyBridge init SQL (no data, no secrets)" \
      org.opencontainers.image.source="https://github.com/kim-119/studyBridge" \
      org.opencontainers.image.base.name="pgvector/pgvector:0.8.2-pg16"
COPY --chmod=0755 init/00-roles.sh /docker-entrypoint-initdb.d/00-roles.sh
COPY --chmod=0644 init/01-extensions.sql init/02-schema.sql init/03-seed.sql init/04-dcl.sql /docker-entrypoint-initdb.d/
COPY patches/ /sb-patches/
RUN chmod 0755 /sb-patches && chmod 0644 /sb-patches/*.sql
