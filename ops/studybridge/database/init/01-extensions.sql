-- [DDL] 확장 — 슈퍼유저(POSTGRES_USER)로 실행. 운영 RDS 와 같은 pgvector 0.8.2(public 스키마).
-- rag.document_chunk.embedding / rag.rag_query_log.query_embedding = vector(768), HNSW 인덱스가 쓴다.
\set ON_ERROR_STOP on
CREATE EXTENSION IF NOT EXISTS vector WITH SCHEMA public;
COMMENT ON EXTENSION vector IS 'vector data type and ivfflat and hnsw access methods';
