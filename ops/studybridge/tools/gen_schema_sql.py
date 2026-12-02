#!/usr/bin/env python3
"""운영 RDS 구조 덤프(pg_dump --schema-only --no-owner --no-privileges, 데이터 없음) → database/init/02-schema.sql

  python -I tools/gen_schema_sql.py <운영 schema.sql> database/init/02-schema.sql

원천: StudyBridge_DB_MultiRDBMS_Final.zip 의 database/postgresql/schema.sql
      (2026-11-25 RDS PostgreSQL 16.14 읽기 전용 pg_dump, 구조만 — 행 데이터·개인정보 없음)
변환 규칙(그 밖의 문장은 바이트 그대로 둔다):
  * psql 16.10+ 전용 메타명령 \\restrict / \\unrestrict 제거(이미지 psql 버전과 무관하게 실행되도록)
  * vector 확장 생성·주석 블록 제거 → 01-extensions.sql(슈퍼유저)이 담당
  * 운영 장애 대응용 1회성 백업 테이블(materials_backup_planner_pollution_20260623) 블록 제거 — 코드가 쓰지 않는 운영 데이터 사본
  * 맨 앞에 SET ROLE studybridge_app — 모든 객체를 앱 전용 역할이 소유(Spring ddl-auto=update 가 그대로 ALTER 가능)
"""
import re
import sys

DROP_NAMES = ("materials_backup_planner_pollution_20260623",)

# 코드 호환 패치 — 운영 구조가 배포 코드(backend 11a5adff)보다 좁아 기능이 실패하는 곳만 코드 정의에 맞춘다.
# (2026-12-01 실측: 패치 전 마인드맵 저장 500 = materials_material_type_check 위반. ddl-auto=update 는 CHECK·타입을 넓히지 않는다)
# 같은 내용을 기존 DB·운영 덤프 복원 후에 적용하는 SQL: database/patches/001-code-compat.sql
PATCHES = (
    ("CONSTRAINT materials_material_type_check CHECK (((material_type)::text = ANY (ARRAY['STUDY_LOG'::text, 'SYLLABUS'::text, 'PDF'::text, 'PLANNER'::text, 'REVIEW_NOTE'::text])))",
     "CONSTRAINT materials_material_type_check CHECK (((material_type)::text = ANY (ARRAY['STUDY_LOG'::text, 'SYLLABUS'::text, 'PDF'::text, 'PLANNER'::text, 'REVIEW_NOTE'::text, 'MINDMAP'::text])))",
     "MaterialType enum 에 MINDMAP(마인드맵 저장)"),
    ("CREATE TABLE public.roadmap_steps (\n    step_id bigint NOT NULL,\n    description character varying(255),",
     "CREATE TABLE public.roadmap_steps (\n    step_id bigint NOT NULL,\n    description text,",
     "RoadmapStep.description @Column(columnDefinition=\"TEXT\")"),
)


def convert(text: str) -> str:
    text = text.replace("\r\n", "\n")
    lines = [l for l in text.split("\n") if not re.match(r"^\\(un)?restrict\b", l)]
    text = "\n".join(lines)
    # pg_dump 블록: "--\n-- Name: ...; Type: ...\n--\n\n<문장>\n\n" 단위로 자른다
    parts = re.split(r"(?m)^(?=--\n-- Name: )", text)
    out = []
    for p in parts:
        head = p.split("\n", 2)[1] if p.startswith("--\n-- Name: ") else ""
        if head and any(n in head for n in DROP_NAMES):
            continue
        if head.startswith("-- Name: vector; Type: EXTENSION") or head.startswith("-- Name: EXTENSION vector; Type: COMMENT"):
            continue
        out.append(p)
    body = "".join(out)
    for old, new, why in PATCHES:
        if body.count(old) != 1:
            raise SystemExit(f"패치 대상이 정확히 1번 있어야 한다({body.count(old)}번): {why}")
        body = body.replace(old, new)
    for n in DROP_NAMES:
        if n in body:
            raise SystemExit(f"제거 대상이 남아 있다: {n}")
    if "CREATE EXTENSION" in body:
        raise SystemExit("확장 생성 문장이 남아 있다")
    header = (
        "-- StudyBridge 초기화 DDL (자동 생성: tools/gen_schema_sql.py — 직접 수정 금지)\n"
        "-- 원천: 운영 RDS PostgreSQL 16.14 구조 덤프(2026-11-25, 읽기 전용 pg_dump --schema-only, 데이터 없음)\n"
        "-- 포함: 스키마 public·ai·rag, 테이블·PK·FK·UNIQUE·CHECK·인덱스(HNSW 포함)·시퀀스. 운영에 VIEW/함수/트리거는 0개.\n"
        "-- 제외: materials_backup_planner_pollution_20260623(운영 장애 대응 백업 사본), vector 확장(01-extensions.sql)\n"
        "-- 코드 호환 패치 2건(운영 구조가 코드보다 좁아 기능 실패): materials.material_type CHECK 에 MINDMAP 추가,\n"
        "--   roadmap_steps.description varchar(255)→text. 근거·실측은 docs/DATABASE.md, 기존 DB 용은 database/patches/001-code-compat.sql\n"
        "-- 소유자: studybridge_app(00-roles.sh 가 만든 앱 전용 역할). 새 데이터 볼륨 최초 기동 때 1회만 실행된다.\n"
        "\\set ON_ERROR_STOP on\n"
        "SET ROLE studybridge_app;\n\n"
    )
    return header + body.rstrip("\n") + "\n\nRESET ROLE;\n"


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    with open(src, encoding="utf-8") as fh:
        res = convert(fh.read())
    with open(dst, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(res)
    print(f"{dst}: CREATE TABLE {res.count('CREATE TABLE ')}, FK {res.count('FOREIGN KEY')}, "
          f"CHECK {res.count('CHECK (')}, SEQUENCE {res.count('CREATE SEQUENCE')}, INDEX {res.count('CREATE INDEX') + res.count('CREATE UNIQUE INDEX')}")
