#!/usr/bin/env python3
"""합성 샘플 DML 정리: pg_dump --data-only --inserts 결과 → database/sample/sample-data.sql (머리말·역할 지정 추가)
  python -I tools/make_sample_sql.py <pg_dump 결과.sql> database/sample/sample-data.sql [계정 안내 줄 파일(저장소 밖)]
"""
import sys

HEADER = """-- [DML] StudyBridge 합성 샘플 데이터 — 시연·교육용(실사용자 데이터 아님)
-- 만든 방법(2026-12-01): 이 패키지로 새로 설치한 테스트 서버에서 API 통합 검사(scripts/tests/api_check.py)가 만든 합성 계정·자료를
--   백업 → 일회용 DB 에 복원 → 관리자 계정·refresh 토큰 행 삭제 → pg_dump --data-only --inserts --column-inserts.
-- 계정(모두 @portable.test, 시연용 공개 테스트 비밀번호 — 실제 서비스 계정이 아님):
{accounts}-- 적재 권장: .\\scripts\\restore.ps1 -From database\\sample   (DB + 첨부 파일 함께, SHA-256 확인, 관리자 계정은 Spring 이 다시 만든다)
-- 이 SQL 만 직접 적재할 때: 초기화 직후의 "빈" DB 에만(PK 충돌 방지). 첨부 파일(MinIO 객체)은 들어가지 않는다.
--   docker compose -p studybridge exec -T database psql -U sb_admin -d studybridge -v ON_ERROR_STOP=1 < database/sample/sample-data.sql
"""


def main(src, dst, accounts_file=None):
    lines = open(src, encoding="utf-8").read().replace("\r\n", "\n").split("\n")
    out = [l for l in lines if not (l.startswith("\\restrict") or l.startswith("\\unrestrict"))]
    body = "\n".join(out)
    body = body.replace("SET client_min_messages = warning;", "SET client_min_messages = warning;\nSET ROLE studybridge_app;", 1)
    if accounts_file:
        accounts = open(accounts_file, encoding="utf-8").read().rstrip("\n") + "\n"
    else:
        accounts = "--   (계정·비밀번호 안내는 배포 패키지의 database/sample/sample-data.sql 머리말 참고)\n"
    text = HEADER.replace("{accounts}", accounts) + body.rstrip("\n") + "\n\nRESET ROLE;\n"
    with open(dst, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    print(f"{dst}: INSERT {text.count('INSERT INTO')}, setval {text.count('setval(')}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
