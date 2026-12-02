-- StudyBridge portable — 로컬(테스트) PostgreSQL 의 AI 스키마 (ADR-0002 D7)
-- compose.localdb.yaml 이 /docker-entrypoint-initdb.d 로 마운트 → postgres 볼륨이 '처음' 만들어질 때 1회 실행.
-- 이미 초기화된 볼륨에는 수동 적용(멱등): docker compose exec -T postgres psql -U <DB_USER> -d <DB_NAME> -f - < db/initdb/10-ai-schema.sql
--
-- 운영 RDS 에는 수동으로 만들어져 있고 저장소에 DDL 이 없다. 컬럼은 fastapi/app/services/pgvector_service.py 가
-- 읽고 쓰는 것만 정의했다(정적 테스트 test_ai_schema.py 가 코드와 대조). 운영과 완전히 같은 정의가 필요하면
-- RDS 에서 읽기 전용 `pg_dump --schema-only -n rag` 로 받은 DDL 로 교체한다.
-- ai.* 학습 테이블(training_candidate 등)은 asyncpg 경로라 운영(ai07)에서도 asyncpg 미설치로 비활성 → 만들지 않는다.

CREATE EXTENSION IF NOT EXISTS vector;
CREATE SCHEMA IF NOT EXISTS rag;

CREATE TABLE IF NOT EXISTS rag.document_chunk (
    id              BIGSERIAL    PRIMARY KEY,
    material_id     BIGINT       NOT NULL,
    document_title  TEXT,
    chunk_index     INTEGER      NOT NULL,
    content         TEXT         NOT NULL,
    embedding       vector(768)  NOT NULL,
    metadata        JSONB,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT now(),
    UNIQUE (material_id, chunk_index)
);

CREATE INDEX IF NOT EXISTS idx_document_chunk_material ON rag.document_chunk (material_id);
CREATE INDEX IF NOT EXISTS idx_document_chunk_embedding_hnsw
    ON rag.document_chunk USING hnsw (embedding vector_cosine_ops) WITH (m = 16, ef_construction = 64);
