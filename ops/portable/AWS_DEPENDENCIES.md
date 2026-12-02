# AWS·운영 서버 잔여 의존성 보고서 (2026-12-01)

조사: 소스 전수 감사(backend 4db38372, fastapi, frontend web, Android main 0e626b26) + Portable 스택 실행 검증.
표기: ✅ Portable 에서 대체·실검증 / ⚠️ 설정으로 해결 가능하나 이 PC 에서 미검증 / ❌ 대체 불가(외부 서비스 필요)

## 1. 요약

| 의존성 | 운영 | Portable(이번 구성) | 상태 | 증빙 |
|---|---|---|---|---|
| EC2(웹·Spring·Redis 호스트) | AWS EC2 | Docker Compose 한 서버(Windows Docker Desktop / Linux) | ✅ | P5-03, P10-01 |
| RDS PostgreSQL 16 + pgvector | AWS RDS | `postgres`(pgvector 0.8.2-pg16) + SQL 덤프 복원 | ✅ | P2-14, P11(덤프 복원) |
| ai07(FastAPI·Ollama) + SSH 터널 5개 | 학교 GPU 서버 | `fastapi-primary/secondary` + `ollama`·`ollama-vision` 컨테이너, 터널 없음 | ✅ 연결 / ❌ 모델 미설치 | P2-11~14 |
| **S3(자료·프로필·PDF·배너·APK)** | AWS S3 | **MinIO(Chainguard) + presigned URL(HTTPS tls-proxy)** | ✅ | B01~B05·C02·E01·R02~R05, W07~W10 |
| S3(학습일지 SSE) | SSE-S3 | `STUDY_JOURNAL_S3_SSE_MODE=NONE` | ⚠️ 코드·단위 테스트만(학습일지 저장은 FastAPI 검증 경유 — LLM 경로 미실행) | P3-S3-05 |
| S3(FastAPI 그룹 퀴즈 PDF 로드) | boto3 → S3 | boto3 `AWS_ENDPOINT_URL_S3=http://minio:9000` | ✅ 연결(head_bucket 200) / 퀴즈 생성은 LLM 필요 | P2-14 |
| studybridge.co.kr 도메인·공인 TLS | Let's Encrypt | 사설 CA + `SB_PUBLIC_HOST`(IP/도메인) | ✅ | A01, W02 |
| Android 앱 API 주소 | 빌드 시 `https://studybridge.co.kr` | 빌드 시 `VITE_API_BASE_URL=https://<서버>:8443`(portable 프로파일) | ✅ | P6-10·11, W00~W15 |
| Android 자체 업데이트(APK 배포) | S3 `android/latest/version.json` | 메타 없음 → `/api/app/version` 404 NO_RELEASE(앱은 차단 안 함) | ⚠️ 동작 영향 없음, 배포 기능은 미구성 | W02 |
| OpenVidu + coturn(화상·화면공유) | EC2 공인 IP | `--profile media`(Linux+공인 IP 필요) | ❌ Windows 불가 | D05 BLOCKED |
| TURN 주소(local-main: 웹·모바일 모두 빌드 변수 `VITE_TURN_HOST`·`VITE_TURN_USERNAME`·`VITE_TURN_CREDENTIAL`, 하드코딩 제거) | EC2 | 코드 수정 필요 | ❌ 미변경 | 감사 |
| OpenAI(`OPENAI_API_KEY`) | 외부 | 비어 있으면 일부 강등, 화면공유 AI 답변 불가 | ❌ 외부 서비스 | 감사 |
| Tavily(`TAVILY_API_KEY`) | 외부 | 비어 있으면 웹 근거 생략(Wikipedia·OpenAlex 로 진행) | ⚠️ | 감사 |
| Gmail SMTP(비밀번호 찾기) | 외부 | 비어 있으면 503 MAIL_NOT_CONFIGURED. 아무 SMTP 서버로 대체 가능 | ⚠️ 설정만 | 감사 |
| 메인 배너 원본(googleusercontent) | 외부 URL | 기동 시 내려받아 MinIO 에 저장, 실패해도 무시 | ⚠️ 오프라인이면 배너 없음 | P5-12(banners/main 객체 생성) |

## 2. S3 → MinIO 수정 범위(실제 변경)

| 파일 | 변경 | 운영 영향 |
|---|---|---|
| `backend/.../config/S3Config.java` | endpoint override·path-style·presign 공개 엔드포인트, 잘못된 URL 은 기동 실패 | 새 변수가 비면 기존과 동일(단위 테스트 `defaultsKeepProductionAwsBehaviour`) |
| `backend/.../service/StudyJournalS3Service.java` | `NONE` SSE 모드 | 기본 `S3` 그대로(회귀 테스트) |
| `backend/src/main/resources/application.yml` | `cloud.aws.s3.{endpoint,public-endpoint,path-style-access}` | 기본값 빈 값/false |
| `backend/src/test/.../S3ConfigTest.java`, `StudyJournalS3ServiceTest.java` | 신규 8 테스트 | — |
| DB 스키마 | **변경 없음** — 모든 파일 컬럼이 이미 객체 키(아래 3) | — |

## 3. 파일 메타데이터(PostgreSQL) — 재사용

| 테이블.컬럼 | 키 형식(실측) |
|---|---|
| `materials.s3_file_url` | `materials/user_<id>/<uuid>/<파일명>` (컬럼명과 달리 URL 아님) |
| `planners.s3_key` | `planners/downloads/user_<id>/<plannerId>.pdf`, `planner/generated/…` |
| `review_notes.s3_key` | `wrong-notes/<userId>/<materialId>/<quizId>/<uuid>/wrong-note.pdf` |
| `study_journals.s3_key` | `study-journals/user-<id>/material-<id>/yyyy/MM/dd/<uuid>.json` |
| `blogs.pdf_s3_key`, `blogs.image_s3_key` | `blogs/user_<id>/<uuid>.<ext>` |
| `group_studies.cover_image_key` | `study-images/user_<id>/<uuid>.<ext>` |
| `group_study_materials.s3key` | (실제 컬럼명에 밑줄 없음) |
| `users.photo_url` | 키(`blogs/user_<id>/…`) 또는 `http…` 외부 URL(그대로 둠) |

`bytea`/`oid` 컬럼 0개 — 파일 바이너리는 DB 에 없다(P5-12).

## 4. 기존 운영 파일 이전

* **SQL 덤프만으로는 파일이 복원되지 않는다.** 격리 테스트에서 덤프 복원 직후 `check-db-keys.sh` 가 참조 키 전부를 누락으로 보고(P11).
* `scripts/minio/migrate-from-s3.sh`: 운영 S3 → MinIO `mc mirror`(원본 읽기 전용, `--remove`·`--overwrite` 없음, 키 그대로) → `mc diff` → `check-db-keys.sh`.
  - 이 PC 에서는 운영 AWS 자격이 없고 운영 S3 접근이 금지라 **실제 S3 이전은 NOT TESTED**. 같은 스크립트를 MinIO 의 모의 원본 버킷으로 실행해 로직만 검증(P11).
  - 이전이 불가능하면: 기존 파일은 `missing.txt` 목록의 항목만 열리지 않고, **신규 업로드·다운로드는 정상**(B01·W07).
