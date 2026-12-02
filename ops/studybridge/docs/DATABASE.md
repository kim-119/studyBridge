# 데이터베이스(PostgreSQL 16 + pgvector 0.8.2)

## 1. 구성
* 이미지: `kimdohyen/studybridge:database-r20261202` = 공식 `pgvector/pgvector:0.8.2-pg16`(digest 고정) + 초기화 SQL(`/docker-entrypoint-initdb.d`) + 코드 호환 패치(`/sb-patches`). 운영 데이터·비밀번호는 없다(비밀번호는 실행 시 환경변수). 빌드 `docker/database.Dockerfile`(ADR-0004 D3·D13).
* 데이터베이스 `studybridge`, 인코딩 UTF8 / 로캘 C.UTF-8, 시간대 Asia/Seoul.
* 역할(DCL): `sb_admin`(POSTGRES_USER, 슈퍼유저 — 백업·복원·점검용), `studybridge_app`(앱 전용 로그인, 슈퍼유저 아님, 스키마 객체 소유자), `studybridge_readonly`(조회 전용 그룹, NOLOGIN).

## 2. 초기화 순서(새 볼륨 최초 기동 때 1회 — 공식 엔트리포인트)
| 파일 | 분류 | 내용 |
|---|---|---|
| `00-roles.sh` | DCL | studybridge_app(비밀번호 = .env DB_APP_PASSWORD), studybridge_readonly 생성, DB·public 스키마 소유권 → 앱 역할 |
| `01-extensions.sql` | DDL | `CREATE EXTENSION vector`(슈퍼유저) |
| `02-schema.sql` | DDL | 스키마 public·ai·rag, **테이블 54**, PK 54, FK 48, UNIQUE 19, CHECK 18, 시퀀스 48, 인덱스 98(HNSW 벡터 인덱스 포함). VIEW·함수·트리거는 운영에도 0개 |
| `03-seed.sql` | DML | 필수 기준 데이터 없음(실측) — DB 주석만 기록. 관리자는 Spring 이 .env 값으로 최초 1회 생성 |
| `04-dcl.sql` | DCL | PUBLIC 의 DB 권한 회수, CONNECT 부여, public 스키마 CREATE 회수, 조회 역할 SELECT + 앞으로 생길 테이블 기본 권한 |

## 3. 스키마 원천과 검증
* 원천: 운영 RDS PostgreSQL 16.14 의 **구조만** 덤프(2026-11-25, 읽기 전용 `pg_dump --schema-only`, 행 데이터·개인정보 없음 — StudyBridge_DB_MultiRDBMS 산출물의 `schema.sql`). 생성기 `tools/gen_schema_sql.py`(저장소).
* 제외: `materials_backup_planner_pollution_20260623`(운영 장애 대응 때 만든 1회성 데이터 사본, 코드 미사용).
* **코드 호환 패치 2건**(운영 구조가 배포 코드보다 좁아 기능이 실패하는 곳):
  1. `materials.material_type` CHECK 에 `MINDMAP` 추가 — 패치 전 실측: 마인드맵 저장 500(`materials_material_type_check` 위반). 코드 enum `MaterialType` 에는 MINDMAP 이 있다.
  2. `roadmap_steps.description` varchar(255) → text — 엔티티 `@Column(columnDefinition="TEXT")`(코드 주석: 255자 초과 시 500).
  운영 RDS 에도 같은 차이가 있을 수 있다(구조 덤프 기준). **운영 DB 는 변경하지 않았다** — 적용 여부는 운영 담당자 판단(`database/patches/001-code-compat.sql`, 멱등).
* 실측 검증(2026-12-01):
  * 초기화 SQL 만 적용한 DB 와 Spring(ddl-auto=update) 기동 후 DB 의 `pg_dump --schema-only` 가 **완전히 동일**(무작위 \restrict 토큰 2줄 제외) → Spring 이 추가로 바꾸는 스키마 없음.
  * 운영 구조 vs 코드 생성 구조 비교: 운영 쪽이 컬럼 상위 집합(nullable 추가 컬럼 17개), 테이블 9개 추가(ai.* 6, rag.rag_query_log, socratic_review_sessions, 백업 사본), CHECK 차이는 위 1건 + `timers.end_reason`(운영에 없음, 무해).

## 4. 덤프·복원
| 작업 | 명령 | 비고 |
|---|---|---|
| 백업 | `scripts/backup.ps1|sh` | `pg_dump -Fc --no-owner`(컨테이너 안에서 실행 후 docker cp) + 버킷 객체 `mc mirror` + SHA256SUMS |
| 복원 | `scripts/restore.ps1 -From <백업>` | SHA-256 확인 → spring·fastapi 중지 → `pg_restore --clean --if-exists --role=studybridge_app --single-transaction`(vector 확장 항목은 목록에서 제외) → 코드 호환 패치 → DCL 재적용 → 파일 mirror → 기동 |
| 합성 샘플 | `scripts/restore.ps1 -From database\sample` | 테스트 계정 4개(@portable.test)·자료 5·플래너 2·게시글 2·그룹 2 등 DML 31행 + 첨부 11개 |
| DML 직접 보기 | `database/sample/sample-data.sql` | INSERT 31 + 시퀀스 setval 48(관리자·토큰 행 제외) |
운영 덤프(실사용자 개인정보)는 이 패키지에 없다. 운영 데이터를 옮길 때는 운영 담당 승인 후 `pg_dump -Fc` → `restore -Db`(패치 자동 적용).

## 5. ERD
* 보고서 자료 `04_데이터베이스_ERD_스키마/` 에 배포 DB 실측 ERD(`ERD_studybridge.mmd`, 54 엔터티·48 관계)·테이블/컬럼/제약/FK/인덱스/시퀀스 CSV 와, 운영 구조 기준 ERD 그림(SVG/PNG/DBML, 백업 테이블 포함 55개)이 있다.
* DataGrip/DBeaver 로 보려면: 조회 전용 계정을 만들고(04-dcl.sql 주석) DB 포트를 잠시 열거나, `docker compose -p studybridge exec database psql -U sb_admin -d studybridge`.

## 6. 최종 스키마 통계(배포 DB 실측, 2026-12-01)와 기존 보고서 대비
| 항목 | 배포 DB(이 패키지) | 기존 ERD 명세서(운영 RDS 2026-11-17) | 차이 원인 |
|---|---|---|---|
| 테이블 | **54**(public 46·ai 6·rag 2) | 55(public 47·ai 6·rag 2) | 운영 장애 대응 백업 사본 `materials_backup_planner_pollution_20260623` 제외(코드 미사용, 운영 데이터 사본) |
| 컬럼 | **576** | 595 | 같은 백업 테이블의 컬럼 19개 |
| PK | **54** | 55 | 같은 백업 테이블 PK 1개 |
| FK | **48** | 48 | 없음 |
| UNIQUE | **19** | 19 | 없음 |
| CHECK | **18** | 20 | 같은 백업 테이블의 CHECK 2개(materials 와 같은 이름의 사본 제약). materials 의 CHECK 는 개수 그대로, 내용만 MINDMAP 추가(패치) |
| 인덱스 | **98** | 99 | 같은 백업 테이블 PK 인덱스 1개 |
| 시퀀스 | **48** | 48 | 없음 |
| VIEW·함수·트리거 | 0 | 0 | 없음 |
근거: 원본 구조 덤프에서 백업 테이블 블록을 세면 컬럼 19·CHECK 2·PK 1·추가 인덱스 0 — 차이와 정확히 일치. 실측 CSV: 보고서 자료 04 폴더.

## 7. DDL·DML·DCL 산출물 구분(실제 파일)
| 분류 | 파일 | 내용 | 실행 시점 |
|---|---|---|---|
| DCL | `database/init/00-roles.sh` | 앱 역할 `studybridge_app`(비슈퍼유저)·조회 역할 `studybridge_readonly` 생성, DB·public 소유권 이전 | 새 볼륨 최초 1회 |
| DDL | `database/init/01-extensions.sql` | `CREATE EXTENSION vector`(슈퍼유저) | 최초 1회 |
| DDL | `database/init/02-schema.sql` | 스키마 3·테이블 54·PK·FK·UNIQUE·CHECK·인덱스·시퀀스(운영 구조 덤프 + 코드 호환 패치 2건) | 최초 1회 |
| DML | `database/init/03-seed.sql` | 필수 기준 데이터 없음(실측) — DB 주석만 기록 | 최초 1회 |
| DCL | `database/init/04-dcl.sql` | PUBLIC 권한 회수, CONNECT/TEMP 부여, 조회 역할 SELECT + 기본 권한 | 최초 1회, 복원 후 재적용 |
| DDL(패치) | `database/patches/001-code-compat.sql` | **배포용 DB 패치**: materials CHECK 에 MINDMAP 추가, roadmap_steps.description → text(멱등) | 기존 DB·운영 덤프 복원 후(restore 가 자동 실행) |
| DML(샘플) | `database/sample/sample-data.sql` | 합성 시연 데이터 INSERT 31 + setval 48(테스트 계정만) | 선택(`restore -From database\sample`) |
**운영 RDS 에는 어떤 패치도 적용하지 않았다.** 마인드맵 CHECK 수정은 이 배포(컨테이너 DB)용이며, 운영 적용 여부는 운영 담당자가 운영 DB 를 직접 확인한 뒤 결정한다.
