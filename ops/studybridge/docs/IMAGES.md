# Docker 이미지·Digest 목록

compose 가 쓰는 이름과 기대 이미지 ID 는 `images/images.lock.tsv` 가 단일 출처다(install 이 대조, verify V03 이 재확인).
앱 이미지는 **단일 Private 저장소 `kimdohyen/studybridge`** 에 서비스·버전 태그(`<서비스>-<버전>`)와 서비스 별칭 태그(`<서비스>`)로 둔다
(Docker Hub 무료 Private 저장소 1개 제한 — ADR-0004 D13). redis·minio·nginx 는 공식 이미지를 재패키징하지 않는다.

| 서비스 | 버전 태그(compose 기본값) | 별칭 태그 | 이미지 ID = 레지스트리 digest | 레지스트리(2026-12-02) |
|---|---|---|---|---|
| fastapi | kimdohyen/studybridge:fastapi-4db38372 | fastapi | `sha256:8354e8b66acf1f9bc2d39cd46f708f7cee5996fc9942d18db160b3de08b402af` | **Private 저장소에 게시**(버전·별칭 태그 digest 일치, 익명 manifest 401) — 2026-12-02T02:03Z |
| spring | kimdohyen/studybridge:spring-11a5adff | spring | `sha256:1ae39b8bd906592680fc7235ab69c295720f3db70a95a6c68d88e9b7a185aed0` | **Private 저장소에 게시**(버전·별칭 태그 digest 일치, 익명 manifest 401) — 2026-12-02T02:03Z |
| database | kimdohyen/studybridge:database-r20261202 | database | `sha256:a1d949df373276c6302bfeeb1a64976e867b0c43ad80fa6b6aa6ada2d33b0ad9` | **Private 저장소에 게시**(버전·별칭 태그 digest 일치, 익명 manifest 401) — 2026-12-02T02:03Z |
| app | kimdohyen/studybridge:app-r20261202 | app | `sha256:515447b56aa10f39ac89699cdead029a62f6d70c6db276f0368072571ae11774` | **Private 저장소에 게시**(버전·별칭 태그 digest 일치, 익명 manifest 401) — 2026-12-02T02:03Z |
| frontend | kimdohyen/studybridge:frontend-4db38372 | (없음) | `sha256:4b9d2fca34303a294311eabfe5e27a0069c58e6ee543601f13937a7b04bf4eac` | **게시 보류**(TURN 자격증명 — release_gate FAIL). 오프라인 tar 로만 설치 |
| redis | redis:7.4.9-alpine | — | `sha256:6ab0b6e7381779332f97b8ca76193e45b0756f38d4c0dcda72dbb3c32061ab99` | 공식 Docker Hub |
| tls-proxy | nginx:1.27-alpine | — | `sha256:65645c7bb6a0661892a8b03b89d0743208a18dd2f3f17a54ef4b76fb8e2f2a10` | 공식 Docker Hub |
| minio | sb.local/minio:RELEASE.2026-11-23T00-10-37Z | — | `sha256:fdbc0d5b977a24ad86a8525f49c6bec64fe869742f92b9009957e67f80729ae4` | cgr.dev/chainguard/minio(digest) |
| minio-init | sb.local/minio-client:RELEASE.2025-08-13T08-35-41Z | — | `sha256:955cfc89a3fb595fa4424fbcbc667a3852a49d445c4ce7c67c0bd4a6ac60530e` | cgr.dev/chainguard/minio-client(digest) |
| openvidu·coturn (media) | 공식 digest 고정 | — | — | 온라인 전용(선택) |

익명 확인: Hub API `/v2/repositories/kimdohyen/studybridge/` 404, 익명 `tags/list` 401(로그: U07). 저장소에 이미 있던 `kimdohyen/studybridge:fastapi-latest`(`sha256:dbbe8187…`, 2026-11-18 — push 후에도 같은 digest 확인)와 개별 저장소(studybridge-fastapi/-backend/-frontend, Public)는 **삭제·덮어쓰기 하지 않았다** — Private 전환은 소유자가 Docker Hub 웹에서 결정.

## 소스 버전
| 이미지 | 라벨 revision / version | 앱 소스 | 확인 |
|---|---|---|---|
| fastapi | 4db38372 | 운영 4db38372 | `/app` 407 파일 git 바이트 일치(이전 검증) |
| spring | 11a5adff | 4db38372 + 보안 수정(feature/portable-docker) | 라벨 = 태그 |
| frontend | e7573f8d(빌드 구성 커밋) | frontend/ 는 4db38372 와 동일 | 태그 = 앱 소스 |
| database | r20261202 | pgvector 0.8.2-pg16 + `database/init`·`patches`(docker/database.Dockerfile) | 데이터·비밀번호 없음 |
| app | r20261202 | nginx 1.27-alpine + `config/nginx/app.conf`·`app/www`(docker/app.Dockerfile) | APK 미포함(마운트) |

## 오프라인 tar(images/)
| 파일 | 크기 |
|---|---|
| studybridge-offline_fastapi_4db38372.tar | 709MB |
| studybridge-offline_backend_11a5adff.tar | 184MB |
| studybridge_database-r20261202.tar | 149MB |
| studybridge-offline_minio_RELEASE.2026-11-23T00-10-37Z.tar | 61MB |
| studybridge-offline_frontend_4db38372.tar | 32MB |
| studybridge-offline_minio-client_….tar | 22MB |
| studybridge-offline_nginx_1.27-alpine.tar | 21MB |
| studybridge_app-r20261202.tar | 20MB |
| studybridge-offline_redis_7.4.9-alpine.tar | 16MB |
tar 의 SHA-256 은 패키지 루트 `SHA256SUMS`. 기존 tar 는 이전 작업의 검증된 백업을 원본 SHA256SUMS 대조 후 복사만 했다(재빌드 없음). database·app tar 는 2026-12-02 새로 만든 이미지의 docker save.

### backend 11a5adff push 전 검사(2026-12-02)
| 검사 | 결과 |
|---|---|
| 레이어 비밀 스캔(docker save, 9 레이어, whiteout 포함) | 위반 0 |
| 이미지 ENV | PATH·JAVA·LANG·TZ·SB_GIT_SHA 만 — 비밀 없음 |
| 빌드 history | 비밀 없음(ARG SB_GIT_SHA 만) |
| TURN 자격증명 | backend 소스 0건, app.jar 항목 0건 |
| jar 안 application.yml 기본값 | `DB_PASSWORD`·`EXHIBIT_INITIAL_PASSWORD` = 숫자 4자리 개발용 리터럴(Public GitHub 와 동일). 내부 API 키는 리터럴 기본값 없음(환경변수 또는 빈 값) |
| 취약점(docker scout) | Critical 14 / High 57 / Medium 81 / Low 18 — 베이스 JRE 는 0/0, 대부분 Java 의존성(운영과 같은 버전) |
| 소스 반출 권한 | 학교 캡스톤 프로젝트 코드의 컴파일 결과물 — **사용자(저장소 소유자) 판단 필요** |
