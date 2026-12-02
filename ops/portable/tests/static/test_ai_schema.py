"""로컬(테스트) DB 의 AI 스키마 계약 (ADR-0002 D7).

운영 RDS 에는 rag.document_chunk + vector 확장이 수동으로 만들어져 있고 저장소에 DDL 이 없다. 빈 테스트 DB 에서는
FastAPI RAG 가 'vector type not found in the database' 로 전부 실패했다(2026-12-01 Windows 실측).
localdb 모드는 initdb SQL 로 이를 만든다. 컬럼은 코드(pgvector_service.py)에서 직접 뽑아 대조한다 — 코드와 어긋나면 실패.
"""
import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PORTABLE = os.path.abspath(os.path.join(HERE, "..", ".."))
REPO = os.path.abspath(os.path.join(PORTABLE, "..", ".."))
INITDB = os.path.join(PORTABLE, "db", "initdb")
SQL = os.path.join(INITDB, "10-ai-schema.sql")
PGVEC = os.path.join(REPO, "fastapi", "app", "services", "pgvector_service.py")


def read(path):
    with open(path, encoding="utf-8-sig") as fh:
        return fh.read()


def code_columns():
    src = read(PGVEC)
    cols = set()
    for m in re.finditer(r"\(material_id, document_title, chunk_index, content, embedding(?:, metadata)?\)", src):
        cols |= {c.strip() for c in m.group(0).strip("()").split(",")}
    m = re.search(r'select_cols = \[([^\]]+)\]', src)
    cols |= {c.strip().strip('"') for c in m.group(1).split(",")}
    return cols


class AiSchemaInit(unittest.TestCase):
    def setUp(self):
        self.sql = read(SQL)
        self.table = re.search(r"CREATE TABLE IF NOT EXISTS rag\.document_chunk\s*\((.*?)\n\);", self.sql, re.S | re.I)

    def test_localdb_mounts_initdb(self):
        body = read(os.path.join(PORTABLE, "compose.localdb.yaml"))
        self.assertRegex(body, r"\./db/initdb:/docker-entrypoint-initdb\.d:ro")

    def test_extension_and_schema_idempotent(self):
        self.assertRegex(self.sql, r"(?i)CREATE EXTENSION IF NOT EXISTS vector\b")
        self.assertRegex(self.sql, r"(?i)CREATE SCHEMA IF NOT EXISTS rag\b")
        self.assertIsNotNone(self.table, "rag.document_chunk 정의 없음(IF NOT EXISTS 필수)")
        self.assertNotRegex(self.sql, r"(?i)\bDROP\b|\bTRUNCATE\b|\bDELETE\b")   # 기존 데이터 보호

    def test_table_has_every_column_the_code_uses(self):
        defined = {l.strip().split()[0] for l in self.table.group(1).splitlines()
                   if l.strip() and not l.strip().upper().startswith(("UNIQUE", "PRIMARY", "CONSTRAINT", "--"))}
        missing = sorted(code_columns() - defined)
        self.assertEqual(missing, [], "pgvector_service.py 가 쓰는 컬럼이 DDL 에 없음")

    def test_embedding_dim_matches_fastapi_config(self):
        env = read(os.path.join(PORTABLE, "config", "fastapi.env.example"))
        dim = re.search(r"(?m)^EMBEDDING_DIM=(\d+)", env).group(1)
        self.assertRegex(self.table.group(1), rf"embedding\s+vector\({dim}\)\s+NOT NULL")

    def test_cosine_index_matches_query_operator(self):
        # 코드는 <=>(cosine distance) 로 정렬한다 → vector_cosine_ops 인덱스여야 ANN 이 쓰인다
        self.assertIn("<=>", read(PGVEC))
        self.assertRegex(self.sql, r"(?i)USING hnsw \(embedding vector_cosine_ops\)")


if __name__ == "__main__":
    unittest.main()
