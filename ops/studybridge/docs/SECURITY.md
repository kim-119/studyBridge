# 보안 점검 결과와 제약 사항

> **판정: 이 패키지의 이미지들은 "운영 배포 적합" 판정을 받은 상태가 아니다.** 운영(ai07·EC2)과 같은 버전으로 고정해 이관 기준점을 남긴 것이며,
> 알려진 취약점이 남아 있다. 인터넷에 직접 공개하는 운영 서비스로 쓰려면 아래 §4 의 갱신·재검증이 먼저 필요하다.

## 1. 이미지 취약점(docker scout, 2026-12-01)
| 이미지 | Critical | High | Medium | Low | 비고 |
|---|---|---|---|---|---|
| kimdohyen/studybridge-fastapi:4db38372 | **24** | **171** | 166 | 160 | 베이스 python:3.12.3-slim(2024-05)이 C14/H87. pillow 12.2.0(→13.0.0), certifi, anyio, sentence-transformers 등 |
| kimdohyen/studybridge-backend:11a5adff | **14** | **57** | 81 | 18 | 베이스 eclipse-temurin:21-jre 는 C0/H0 — 대부분 Java 의존성(운영과 같은 버전) |
| kimdohyen/studybridge-frontend:4db38372 | 18 | 68 | 83 | 25 | 전부 베이스 nginx(1.27-alpine) 패키지 |
| nginx:1.27-alpine (app·tls-proxy) | 18 | 68 | 83 | 25 | 공식 이미지 고정 digest |
| pgvector/pgvector:0.8.2-pg16 | 11 | 83 | 72 | 78 | 베이스 postgres:16-bookworm |
| redis:7.4.9-alpine | 4 | 11 | 8 | 5 | 베이스 alpine:3.21 |
| Chainguard MinIO / mc | — | High 2 · Medium 1(이전 분석) | | | 영향 분석상 도달 불가(콘솔 off, etcd 미구성) — 상위 수정 빌드 대기 |
SBOM(SPDX): 보고서 자료 `10_SBOM/`. FastAPI 이미지 비밀 스캔(평탄화 + 레이어 12개) 위반 0, 백엔드 9 레이어 위반 0.

## 2. 이 패키지가 적용한 보안 조치(실측 확인)
* 비밀값은 설치 PC 에서 **새로 생성**(`.env`), 패키지·이미지·저장소에 비밀 없음 — 패키지 빌드 시 `.env`·`*.key`·`tls/`·개인키 문자열 검사(위반 시 중단)
* 공개 포트 3개뿐(HTTPS 진입점, 그리고 기본 127.0.0.1 의 HTTP 두 개). DB·Redis·MinIO·Spring·FastAPI 는 호스트에 공개하지 않음
* `sb-internal` 네트워크는 `internal: true`(DB·Redis·MinIO 에서 외부로 나가는 경로 없음)
* DB: 앱은 슈퍼유저가 아닌 `studybridge_app` 으로 접속, PUBLIC 권한 회수, 조회 전용 역할 분리(DCL)
* MinIO: 버킷 익명 접근 차단, 앱 전용 사용자는 이 버킷만, 콘솔 비활성, 파일은 만료되는 presigned URL 로만
* 이미지 무결성: 모든 이미지를 ID(digest)로 고정·대조(`images.lock.tsv`), 로컬 전용 이름(`sb.local/*`)은 실수로 pull 해도 실패(공급망 혼입 방지), compose `pull_policy: never`
* FastAPI 임베딩 모델 자동 다운로드 차단(`HF_HUB_OFFLINE=1`), 모델 가중치·Ollama 미포함
* 백엔드 11a5adff 보안 수정: 관리자 비밀번호 하드코딩·로그 출력 제거, `/api/test/**` 기본 비활성, JWT access/refresh 유형 분리·발급자 검증, 기기별 refresh 세션
* 복원은 단일 트랜잭션(실패 시 원상 유지), 백업 SHA-256 검증

## 3. 제약·주의
| 항목 | 내용 |
|---|---|
| Docker Hub 공개 상태 | 2026-12-01·12-02 확인 시 `kimdohyen/studybridge-fastapi`·`-backend`·`-frontend` 저장소가 **Public**(익명 조회 `is_private=false`). Private 전환은 Docker Hub 웹에서 소유자가 직접 해야 한다(이 작업에서 변경하지 않음) |
| 사설 CA | HTTPS 는 설치 PC 가 만든 사설 CA. 브라우저·기기에 CA 설치 필요. `tls/ca.key` 는 그 서버의 신뢰 근원 — 외부 반출 금지 |
| APK | 디버그 서명(debug-portable). 운영 배포용 서명 아님 |
| HTTP 포트 | frontend 8088·app 8089 는 평문 — 기본 127.0.0.1 바인딩. LAN 에 열면 APK 는 SHA-256 으로 확인 |
| network_guard | FastAPI 는 사설망(RFC1918) 출발지를 신뢰 — 8000 포트를 절대 호스트에 공개하지 말 것(이 compose 는 공개하지 않음) |
| 화상 | OpenVidu dev 이미지(openvidu-dev)는 개발용 — 운영은 OpenVidu 운영 배포 절차 필요 |
| STOMP 인증(기존 구조) | `/ws-group/**` 는 인증 없이 열려 있고 STOMP 메시지 단계 인증 인터셉터가 없다(Spring 코드 정적 조사). 그룹 채팅 이력 API 는 JWT 필요. 운영 적합화 시 `ChannelInterceptor` 로 CONNECT 인증 권장 |
| **TURN 자격증명 하드코딩(기존 결함)** | 웹 소스(StudyRoom.jsx·iceServers.js)·APK·frontend 이미지에 운영 coturn 고정 자격증명(48자) 포함. GitHub 저장소가 **Public** 이라 2026-06-24 부터 공개 상태 — **Docker Hub Private 전환만으로는 해결되지 않는다**. 영향 범위·개선안(서버 발급 시한부 자격증명): `TURN_CREDENTIAL_REMEDIATION.md`. frontend 이미지·APK 신규 외부 업로드 보류. 이 패키지는 소스 아카이브를 넣지 않았다 |
| 약한 개발용 기본값(기존 코드, **운영 배포용 보안 개선 대상**) | Spring `application.yml` 의 `DB_PASSWORD`·`EXHIBIT_INITIAL_PASSWORD` 에 숫자 4자리 리터럴 기본값(Public 저장소·backend jar 포함). 내부 API 키(`AI_SERVER_API_KEY`)는 **리터럴 기본값 없음**(환경변수 없으면 빈 값 — 2026-12-02 정정: 처음에 `${AI_SERVER_API_KEY:` 구문을 기본값으로 오인). 이 배포 실측(U04): 키 없으면 compose 기동 거부, Spring·FastAPI 실효 키 = 랜덤 64자, 무인증·잘못된 키 401. 남는 위험: FastAPI 는 키 미설정 시 인증 생략(개발 모드) → 운영은 반드시 설정 |
| GitHub 저장소 공개 | kim-119/studyBridge 는 Public(2026-12-02 확인). 소스에 들어간 값은 모두 공개된 것으로 간주해야 한다 |

## 4. 운영 적합화를 위한 다음 단계(미수행)
1. 베이스 이미지 최신 패치 + 취약 의존성 상향으로 **별도 태그**(예: `4db38372-sec1`) 빌드 → 회귀 테스트 → CVE 재측정. pillow 12→13 같은 메이저 상향은 기능 회귀 위험이 있어 이관 기준 이미지와 분리.
2. 공인 도메인 인증서(tls/server.crt·key 교체), 운영 서명 APK.
3. Docker Hub 저장소 Private 전환, 접근 토큰 최소 권한(Read-only PAT).
