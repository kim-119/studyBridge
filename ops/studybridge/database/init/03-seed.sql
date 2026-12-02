-- [DML] 초기 데이터 — 새 설치에 반드시 필요한 행만 넣는다.
--
-- 실측(2026-12-01, 빈 DB + Spring 11a5adff 기동): 서비스 동작에 SQL 로 미리 넣어야 하는 기준(reference) 데이터는 없다.
--   * 관리자 계정: Spring AdminInitializer 가 .env 의 ADMIN_EMAIL / ADMIN_INITIAL_PASSWORD 로 최초 1회 생성(BCrypt 해시는 앱이 만든다
--     — 해시를 SQL 에 박아 두면 모든 설치가 같은 비밀번호를 갖게 되므로 넣지 않는다).
--   * 배너·플래너 보정 등은 Spring 기동 시 코드가 처리한다(BannerService, Planner*Backfill).
-- 운영 사용자·게시글·자료 등 실데이터는 넣지 않는다(개인정보). 시연용 합성 데이터는 database/sample/ 을 별도로 적재한다.
\set ON_ERROR_STOP on
SET ROLE studybridge_app;
-- 설치 기록(데이터베이스 주석) — 테이블을 새로 만들지 않고 카탈로그 주석만 남긴다.
DO $$ BEGIN
  EXECUTE format('COMMENT ON DATABASE %I IS %L', current_database(),
                 'StudyBridge 통합 배포(studybridge) — 초기화 SQL 00~04 적용, 스키마 원천: 운영 RDS 구조 덤프 2026-11-25');
END $$;
RESET ROLE;
