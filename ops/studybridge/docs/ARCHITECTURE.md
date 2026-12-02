# StudyBridge 통합 배포 아키텍처

## 1. Docker Compose 구성도(프로젝트 `studybridge`)
```mermaid
flowchart LR
  subgraph Clients[사용자]
    B[웹 브라우저]
    A[Android 앱<br/>Capacitor WebView<br/>origin https://localhost]
  end
  subgraph Host[Docker 호스트 · 공개 포트 3개]
    direction LR
    subgraph EDGE[sb-edge 네트워크]
      T[tls-proxy<br/>nginx :443<br/>호스트 8443]
      F[frontend<br/>React build + nginx :80<br/>호스트 127.0.0.1:8088]
      P[app<br/>APK 배포 nginx :80<br/>호스트 127.0.0.1:8089]
    end
    subgraph INT[sb-internal 네트워크 · internal: 외부로 나가는 경로 없음]
      S[spring<br/>:8080]
      FA[fastapi<br/>:8000]
      D[(database<br/>PostgreSQL 16<br/>+ pgvector)]
      R[(redis :6379)]
      M[(minio :9000)]
      MI[minio-init<br/>1회 실행]
    end
    subgraph AI[sb-ai 네트워크]
      FA
    end
  end
  X[(외부 AI 서버<br/>Ollama 호환 API<br/>선택)]
  O[(OpenAI · Tavily · SMTP<br/>선택)]
  B -- HTTPS --> T
  A -- HTTPS(사설 CA 신뢰) --> T
  T -- "/ , /api, /ws-group" --> F
  T -- "/downloads/android/" --> P
  T -- "/studybridge-materials/ (presigned)" --> M
  F -- "/api (REST·SSE), /ws-group (STOMP)" --> S
  S --> D
  S --> R
  S --> M
  S -- "내부 키 Bearer" --> FA
  FA --> D
  FA --> R
  FA --> M
  MI --> M
  FA -.-> X
  FA -.-> O
  S -.-> O
```
spring 과 minio 는 sb-internal·sb-edge 양쪽에 붙는다(frontend → spring, tls-proxy → minio). fastapi 는 sb-internal + sb-ai(외부 AI 로 나가는 유일한 경로).

## 2. 컨테이너별 역할·포트
| 서비스 | 이미지(태그·ID 는 images/images.lock.tsv) | 내부 포트 | 호스트 공개 | 역할 | 헬스체크 | 재시작 |
|---|---|---|---|---|---|---|
| fastapi | kimdohyen/studybridge:fastapi-4db38372 | 8000 | 없음 | AI 서버 앱(hotfix_main:app, OpenAPI 79 경로) | GET /health | unless-stopped |
| spring | kimdohyen/studybridge:spring-11a5adff | 8080 | 없음 | REST·JWT·JPA·STOMP·SSE 중계·파일 presign | /api/app/version 응답 <500 | unless-stopped |
| database | kimdohyen/studybridge:database-r20261202(pgvector + 초기화 SQL) | 5432 | 없음 | 관계형 DB + 벡터 검색(rag) | pg_isready(TCP) | unless-stopped |
| frontend | kimdohyen/studybridge:frontend-4db38372(게시 보류) | 80 | `SB_HTTP_BIND:SB_HTTP_PORT`(127.0.0.1:8088) | SPA, /api·/ws-group·/openvidu 프록시 | GET / | unless-stopped |
| app | kimdohyen/studybridge:app-r20261202(nginx + 안내 페이지, APK 마운트) | 80 | `SB_APP_BIND:SB_APP_PORT`(127.0.0.1:8089) | APK·version.json·SHA256SUMS·CA 인증서 배포 | GET /healthz | unless-stopped |
| tls-proxy | nginx:1.27-alpine + config/nginx/tls-proxy.conf.template | 443 | `SB_HTTPS_BIND:SB_HTTPS_PORT`(서버IP:8443) | HTTPS 단일 진입점 | 127.0.0.1:8081/healthz | unless-stopped |
| redis | redis:7.4.9-alpine | 6379 | 없음 | 기기별 refresh 세션·캐시(RDB 스냅샷) | redis-cli ping | unless-stopped |
| minio | Chainguard MinIO RELEASE.2026-11-23 | 9000 | 없음(콘솔 off) | S3 호환 저장소(버킷 비공개) | mc ready local | unless-stopped |
| minio-init | Chainguard mc RELEASE.2025-08-13 | — | 없음 | 버킷·정책·앱 사용자·APK 메타데이터 게시 | 종료코드 0 | no |
| openvidu / coturn | profile media | 4443 / 3478·49160-49200 | coturn host network | 그룹 화상(Linux 전용) | — | on-failure / unless-stopped |

## 3. 서비스 이름 기반 연결(IP 고정 없음)
| 출발 | 도착 | 주소 | 설정 위치 |
|---|---|---|---|
| spring | database | jdbc:postgresql://database:5432/studybridge (역할 studybridge_app) | compose `SPRING_DATASOURCE_URL` |
| spring | redis | redis:6379 | `SPRING_DATA_REDIS_HOST` |
| spring | minio | http://minio:9000 (presign 은 https://<서버>:8443 로 서명) | `AWS_S3_ENDPOINT`, `AWS_S3_PUBLIC_ENDPOINT` |
| spring | fastapi | http://fastapi:8000 | `FASTAPI_BASE_URL` 등 |
| fastapi | database / redis / minio | postgresql://…@database:5432 · redis://redis:6379/0 · http://minio:9000 | `AI_DATABASE_URL`, `REDIS_URL`, `AWS_ENDPOINT_URL_S3` |
| fastapi | 외부 AI | `.env` AI_TEXT_BASE_URL / AI_VISION_BASE_URL | `OLLAMA_BASE_URL`, `VISION_OLLAMA_BASE_URL` |
| frontend | spring | spring:8080 | `SPRING_UPSTREAM` |
| tls-proxy | frontend / app / minio | frontend:80 · app:80 · minio:9000 | 템플릿 환경변수 |

## 4. 볼륨(영속 데이터)
| 볼륨 | 마운트 | 내용 |
|---|---|---|
| studybridge_database_data | database:/var/lib/postgresql/data | 전체 DB |
| studybridge_storage_data | minio:/data | 자료·프로필·PDF·APK 메타데이터 객체 |
| studybridge_cache_data | redis:/data | 세션 RDB 스냅샷 |
| studybridge_fastapi_models | fastapi:/models/hf | 임베딩 모델 캐시(기본 비어 있음, 다운로드 차단) |
이 PC 에 이미 있던 옛 `studybridge_postgres_data`·`studybridge_redis_data`·`studybridge_ollama_data` 와 이름이 겹치지 않게 정했다(건드리지 않음).

## 5. 요청 흐름 예(로그인 → 자료 업로드 → 다운로드)
1. 브라우저/앱 → `https://서버:8443/api/users/login` → tls-proxy → frontend nginx → spring → DB(BCrypt) → JWT(access 30분 + 기기별 refresh 세션 Redis)
2. 업로드 `POST /api/materials/...` → spring 이 MinIO 에 저장(앱 전용 사용자, 버킷 비공개) → DB 행
3. 다운로드 → spring 이 `https://서버:8443/studybridge-materials/...?X-Amz-Signature=…` presigned URL 발급 → tls-proxy 가 Host 를 유지한 채 minio 로 전달(서명 검증)
4. 학습메이트 → spring `/api/...stream`(SSE) → fastapi(내부 키) → 외부 AI 서버(설정 시). nginx 두 단계 모두 버퍼링 off.
