-- [DDL 패치] 코드 호환(backend 11a5adff) — 운영 RDS 구조 덤프(2026-11-25)가 코드 정의보다 좁아 기능이 실패하는 2곳을 맞춘다.
-- 새 설치(02-schema.sql)에는 이미 반영돼 있다. 이 파일은 "기존 DB" 또는 "운영 덤프를 복원한 DB" 에 적용한다(restore 스크립트가 자동 실행).
-- 멱등: 여러 번 실행해도 결과가 같다. 데이터는 바꾸지 않는다(제약 확장·타입 확장만).
--   1) materials.material_type CHECK 에 'MINDMAP' 추가 — 없으면 마인드맵 저장이 500(check constraint 위반, 2026-12-01 실측)
--   2) roadmap_steps.description varchar(255) → text — 엔티티 @Column(columnDefinition="TEXT"), 긴 AI 주차 설명 저장 실패 방지
-- 운영 RDS 에 적용할지는 운영 담당자가 결정한다(이 패키지 작업에서는 운영 DB 를 변경하지 않았다).
\set ON_ERROR_STOP on
SET ROLE studybridge_app;
BEGIN;
ALTER TABLE public.materials DROP CONSTRAINT IF EXISTS materials_material_type_check;
ALTER TABLE public.materials ADD CONSTRAINT materials_material_type_check
  CHECK (((material_type)::text = ANY (ARRAY['STUDY_LOG'::text, 'SYLLABUS'::text, 'PDF'::text, 'PLANNER'::text, 'REVIEW_NOTE'::text, 'MINDMAP'::text])));
ALTER TABLE public.roadmap_steps ALTER COLUMN description TYPE text;
COMMIT;
RESET ROLE;
