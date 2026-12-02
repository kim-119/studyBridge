# ADR-0004: 단일 Compose 프로젝트 `studybridge` 통합 배포 패키지

**Date**: 2026-12-01
**Status**: accepted(사용자 지시 항목) / proposed(Claude 설계 항목 — 표에 표기)
**Deciders**: 사용자(kimdohyen), Claude Code(Windows 세션)
**Relates to**: ops/portable ADR-0001(이식형 Docker 기준선)·ADR-0002(Windows 실검증·FastAPI 이미지)·ADR-0003(MinIO·HTTPS·Android·오프라인) — 이 ADR 은 그 결과물을 재사용해 하나의 배포 단위로 묶는다

## Context
ops/portable(f576bc72)은 compose 오버레이 7개(standalone·localdb·minio·tls·gpu·offline·remote)와 bash 중심 스크립트로 구성되어 있었고,
프로젝트 이름 `studybridge-portable`, 서비스 이름 `postgres`·`fastapi-primary/secondary`, Ollama 컨테이너 포함 구성이었다.
사용자는 Docker Desktop 에 `studybridge` 하나로 fastapi·spring·database·frontend·app 이 보이고, Docker Desktop 설치 후 최소 명령으로
다른 PC 에 설치되는 최종 패키지를 요구했다(모델·Ollama 제외, 외부 AI 연결).

## Decision
| # | 결정 | 상태 |
|---|---|---|
| D1 | 단일 `compose.yaml`(`name: studybridge`), 서비스 이름 fastapi·spring·database·frontend·app + redis·minio·minio-init·tls-proxy, 화상은 `--profile media` | accepted(지시) |
| D2 | Ollama·모델 제외. FastAPI 는 `.env` AI_TEXT_BASE_URL/AI_VISION_BASE_URL 로 외부 AI 연결, `HF_HUB_OFFLINE=1` 기본(임베딩 자동 다운로드 차단) | accepted(지시) + proposed(차단 기본값) |
| D3 | DB 초기화 SQL(00 역할 → 01 확장 → 02 운영 구조 DDL → 03 DML → 04 DCL). 처음에는 공식 이미지 + 마운트였으나 D13 에 따라 pgvector 기반 배포용 이미지(`database-r20261202`)에 포함 | accepted(사용자 지시, 2026-12-02 변경) |
| D4 | DDL 원천 = 운영 RDS 구조 덤프(데이터 없음) + 코드 호환 패치 2건(MINDMAP CHECK, roadmap_steps.description text). 운영 DB 는 미변경 | proposed |
| D5 | 앱은 비슈퍼유저 `studybridge_app`, 조회 전용 역할 분리(DCL) | proposed |
| D6 | app = nginx 정적 APK 배포 서버. 이미지(`app-r20261202`)에는 nginx 설정·안내 페이지만 넣고 APK 는 app/release 마운트(서버별 주소·CA, 현재 APK 는 TURN 자격증명 포함). APK 메타데이터는 minio-init 이 MinIO 에 게시해 기존 Spring /api/app/version·웹 앱 다운로드 화면 계약 유지 | accepted(2026-12-02) |
| D7 | 이미지 준비는 install 이 담당(오프라인 tar 적재 또는 digest pull) 후 ID 대조, compose 는 `pull_policy: never`. 3rd-party 로컬 이름은 `sb.local/*` | proposed |
| D8 | 네트워크 3개: sb-internal(internal), sb-edge, sb-ai(FastAPI 외부 AI 전용). 공개 포트 3개 | proposed |
| D9 | 스크립트는 PowerShell 5.1/7 네이티브(.ps1) + bash(.sh) 이중 구현 — Windows 는 Docker Desktop 외 도구 불필요(Git Bash 불필요) | proposed |
| D10 | 파일 백업·복원은 버킷 단위 `mc mirror`(볼륨 tar 아님 — .minio.sys 는 설치마다 다름), DB 복원은 단일 트랜잭션 + vector 확장 항목 제외 | proposed(실측 결함 수정) |
| D11 | 볼륨 이름 database_data·storage_data·cache_data·fastapi_models — 이 PC 의 옛 studybridge_postgres_data·redis_data·ollama_data 와 충돌 회피 | proposed |
| D12 | (D13 으로 대체) 개별 저장소(studybridge-fastapi/-backend/-frontend) 방식 | superseded by D13 |
| D13 | Docker Hub 무료 Private 저장소 1개 제한 → **단일 Private 저장소 `kimdohyen/studybridge`** 에 서비스·버전 태그(`<서비스>-<버전>`)와 서비스 별칭 태그(`<서비스>`). 기존 이미지는 재빌드 없이 docker tag. 보안 검사 통과 + 사용자 승인(지도교수 지시의 인수인계 목적) 후 fastapi·spring·database·app push, frontend 는 TURN 해결 전 보류. 공식 이미지(redis·minio·nginx)는 재패키징하지 않음. 기존 fastapi-latest·개별 저장소 이미지는 삭제·덮어쓰기 안 함 | accepted(사용자 지시, 2026-12-02) |

## Alternatives Considered
### A1: 기존 ops/portable 오버레이 구조를 그대로 패키징
- **Pros**: 이미 검증됨  **Cons**: 프로젝트 이름·서비스 이름이 요구와 다름, Windows 에서 Git Bash 필요, Ollama 포함
- **Why not**: 요구한 Docker Desktop 표시 구조와 최소 명령 설치를 만족하지 못한다(검증된 구성 요소는 재사용)
### A2: Spring JPA ddl-auto 로만 스키마 생성(초기화 DDL 없음)
- **Pros**: 코드와 항상 일치  **Cons**: ai.*·rag.rag_query_log 등 운영 테이블 9개 누락, CHECK·인덱스가 운영과 다름, DDL 산출물 없음
- **Why not**: "전체 테이블 스키마·제약·인덱스·시퀀스" 요구와 운영 동일성
### A3: APK 를 굽는 커스텀 app 이미지
- **Why not**: APK 는 서버 주소·CA 가 박혀 서버마다 다르다 → 이미지에 넣으면 서버마다 이미지 재빌드가 필요
### A4: MinIO 볼륨 통째 tar 백업
- **Why not**: 다른 설치(다른 루트 계정)에 복원하면 IAM 메타가 충돌할 수 있다 → 객체만 논리 복사

## Consequences
### Positive
- `.\install.ps1` 한 번으로 오프라인 설치, Docker Desktop 에 `studybridge` 하나로 표시(실측)
- 스키마 운영 동일성 + 코드 호환을 실측으로 확인(Spring 기동 전후 스키마 동일)
### Negative
- 패키지 APK 는 빌드 서버 주소·CA 전용 — 다른 서버는 재빌드 필요
- 이미지 CVE(FastAPI C24/H171 등)는 그대로 — 운영 적합 아님
### Risks
- 운영 RDS 에도 MINDMAP CHECK 누락이 있을 수 있다(구조 덤프 기준) → 운영 담당 확인 필요(패치 SQL 제공, 미적용)
- 이 PC 에서는 기존 studybridge-portable 스택이 8443·8088 을 쓰고 있어 통합 스택을 9443·9088·9089 로 실행(중지 권한 없음)
