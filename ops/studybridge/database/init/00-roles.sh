#!/bin/bash
# [DCL] 역할 생성 — 새 데이터 볼륨 최초 기동 때 postgres 공식 엔트리포인트가 1회 실행한다(POSTGRES_USER = 관리용 슈퍼유저).
#   studybridge_app      : Spring·FastAPI 가 접속하는 앱 전용 로그인 역할(슈퍼유저 아님). 스키마 객체의 소유자.
#   studybridge_readonly : 조회 전용 그룹 역할(NOLOGIN). 보고·ERD 도구용 계정은 이 역할을 GRANT 받아 만든다(04-dcl.sql).
# 비밀번호는 .env 의 DB_APP_PASSWORD(install 이 랜덤 hex 생성) — 파일·로그에 남기지 않는다.
if [ -z "${DB_APP_PASSWORD:-}" ]; then
  echo "[00-roles] ERROR DB_APP_PASSWORD 가 비어 있다(.env 확인)" >&2
  false
else
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
       -v app_pw="$DB_APP_PASSWORD" -v db="$POSTGRES_DB" <<'SQL'
CREATE ROLE studybridge_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION PASSWORD :'app_pw';
CREATE ROLE studybridge_readonly NOLOGIN;
-- 앱 역할이 데이터베이스와 public 스키마를 소유 → Spring ddl-auto=update 가 테이블을 만들고 바꿀 수 있다
ALTER DATABASE :"db" OWNER TO studybridge_app;
ALTER SCHEMA public OWNER TO studybridge_app;
SQL
  echo "[00-roles] studybridge_app / studybridge_readonly 생성"
fi
