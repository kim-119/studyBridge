-- [DCL] 권한 — 최소 권한 원칙. 슈퍼유저(POSTGRES_USER)로 실행.
\set ON_ERROR_STOP on

-- 1) 데이터베이스 접속: 기본 PUBLIC 권한을 거두고 필요한 역할에만 준다
DO $$ BEGIN
  EXECUTE format('REVOKE ALL ON DATABASE %I FROM PUBLIC', current_database());
  EXECUTE format('GRANT CONNECT, TEMPORARY ON DATABASE %I TO studybridge_app', current_database());
  EXECUTE format('GRANT CONNECT ON DATABASE %I TO studybridge_readonly', current_database());
END $$;

-- 2) 스키마: PUBLIC 의 객체 생성 금지(PG15+ 기본값을 명시), 조회 역할은 사용만
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public, ai, rag TO studybridge_readonly;

-- 3) 조회 전용 역할: 현재 테이블·시퀀스 SELECT
GRANT SELECT ON ALL TABLES IN SCHEMA public, ai, rag TO studybridge_readonly;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA public, ai, rag TO studybridge_readonly;

-- 4) 앞으로 앱(Spring ddl-auto=update)이 만들 테이블에도 조회 권한이 자동으로 붙도록
ALTER DEFAULT PRIVILEGES FOR ROLE studybridge_app IN SCHEMA public, ai, rag GRANT SELECT ON TABLES TO studybridge_readonly;
ALTER DEFAULT PRIVILEGES FOR ROLE studybridge_app IN SCHEMA public, ai, rag GRANT SELECT ON SEQUENCES TO studybridge_readonly;

-- 조회 전용 로그인 계정이 필요하면(예: DataGrip ERD 확인) 운영자가 직접:
--   CREATE ROLE report_reader LOGIN PASSWORD '<새 비밀번호>' IN ROLE studybridge_readonly;
