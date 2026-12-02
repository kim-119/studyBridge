# 테스트 결과서 — StudyBridge 통합 배포(2026-12-01, Windows 11 + Docker Desktop 29.4.0, Windows PowerShell 5.1 / PowerShell 7.7)

판정: **PASS**(실행해 기대 결과 확인) / **FAIL** / **NOT TESTED**(지시·자원으로 미실행) / **BLOCKED**(환경상 실행 불가).
"PASS" 는 아래 '근거'의 명령을 실제로 실행한 결과만 적었다. 실행 로그는 보고서 자료 `08_테스트결과서/logs/`.

## 0. 요약 — 검증된 것과 아닌 것
| 구분 | 내용 |
|---|---|
| 실행 검증(PASS) | API 통합 검사 **25 PASS / 0 FAIL**(회원·JWT·CORS·SSE 경로·파일·플래너·마인드맵·그룹·WSS 채팅·게시판·리포트 — 오프라인 설치·온라인 설치 각각 실측), verify 11~12 PASS, 컨테이너 재생성 후 영속 5/5, 최종 zip 신규 설치 + 백업 복원 5/5, Private 저장소 온라인 설치, 외부 AI **연결 설정**(스텁) |
| NOT TESTED | **AI 실제 추론**(학습메이트 답변·퀴즈·요약·비전·RAG), **Android 실기기·통합 스택 대상 실제 APK E2E**, **Linux 서버 실설치** |
| BLOCKED | **그룹 화상(OpenVidu/coturn)** — Windows Docker Desktop host network 미지원 + 운영 TURN 하드코딩 문제 |
API 통합 검사의 NOT TESTED 3(A08·C04·D04)은 모두 AI 추론이 필요한 항목, BLOCKED 1(D05)은 화상이다.

## 1. 실행 환경과 전제
* 이 PC 에는 다른 작업의 `studybridge-portable` 스택이 8443·8088 을 쓰고 있어(중지 권한 없음) 통합 스택을 **HTTPS 9443 / HTTP 9088 / APK 9089** 로 실행했다(.env 의 포트만 다름).
* AI 모델·Ollama 는 설치하지 않았다(지시). 모든 AI 추론 항목은 NOT TESTED.
* 테스트 1차 설치본(iter1)은 이 패키지와 같은 템플릿에서 조립했고, 결함 수정분(아래 §4)은 템플릿에 반영 후 재검증했다.

## 2. 요구 항목별 결과
| # | 검증 항목 | 결과 | 근거(로그) |
|---|---|---|---|
| 1 | Docker Compose 프로젝트 이름 `studybridge`, 서비스 fastapi·spring·database·frontend·app + 지원 서비스 | **PASS** | verify V01(T03·T05·T11·T12), `docker compose ls` |
| 2 | FastAPI 컨테이너 기동(재빌드 없이 Hub 이미지 ID 8354e8b6… 재사용) | **PASS** | V02·V03·V07: healthy, OpenAPI 79 경로 |
| 3 | Spring Boot 컨테이너 기동(RDS·EC2 없이 컨테이너 DB) | **PASS** | V02, healthy ~1분 |
| 4 | PostgreSQL 초기화(역할·확장·DDL·DML·DCL) | **PASS** | init 로그 00~04 실행, V04: 테이블 54·FK 48·PK 54·vector 0.8.2·앱 역할 비슈퍼유저 |
| 5 | 전체 DB 테이블·관계 생성 + 앱 코드 일치 | **PASS** | T04: 초기화 직후 vs Spring 기동 후 스키마 덤프 동일(무변경). 운영 구조 대비 코드 호환 패치 2건(§4) |
| 6 | Frontend 접속(HTTPS 진입점·SPA 라우팅·HTTP 포트) | **PASS** | V08(사설 CA 검증 OK, /planner 200)·V11 |
| 7 | 회원가입·로그인 | **PASS** | -Full A03·A04(중복 거부 400, 오비밀번호 401) |
| 8 | JWT refresh·유형 분리·로그아웃·기기별 세션 | **PASS** | A05·A06·A09·A10·A11 |
| 9 | 웹과 Android 앱의 API 호환성(Android WebView 오리진 CORS·같은 API 계약) | **PASS**(API 수준) | A02(CORS https://localhost)·A06·D02(WSS STOMP)·B02(presigned CORS) |
| 9-1 | 실제 APK 를 통합 스택에 설치한 E2E | **NOT TESTED** | 에뮬레이터 미실행. 이전 작업에서 같은 이미지의 portable 스택 대상 E2E 16/16 PASS(참고) |
| 10 | APK 다운로드(HTTPS·HTTP 포트·SHA-256·MIME) | **PASS** | V10·V11 |
| 10-1 | Spring /api/app/version 과 웹 앱 다운로드 연동 | **PASS** | V09(versionName 1.0, downloadUrl = https://<서버>/downloads/android/…) |
| 11 | Redis 연결 | **PASS** | V05 PING, A06(기기별 세션 Redis) |
| 12 | MinIO 파일 저장(업로드·다운로드·서명 변조 차단·권한·삭제·프로필·PDF) | **PASS** | B01~B05, C02, E01, V06(버킷 비공개) |
| 13 | SSE 스트리밍 경로(TLS→nginx×2→Spring) | **PASS** | A07(text/event-stream, LLM 미호출 로컬 라우팅) |
| 14 | WebSocket(그룹 채팅 STOMP over WSS) | **PASS** | D02 |
| 15 | 학습 기능(플래너·오답노트 목록·마인드맵·그룹·게시판·리포트) | **PASS** | C01~C03·C05·D01·D03·E01·E02 |
| 16 | DB·파일 데이터 영속성 + 컨테이너 재생성 | **PASS** | T07 `stop -Remove`(컨테이너 0개) → `start` → T08 persist R01~R05 5/5 |
| 17 | 백업(DB + 파일) | **PASS** | T10: pg_dump + mc mirror 15객체, SHA256SUMS 검증 |
| 18 | 신규 설치 환경 복원(최종 zip → 새 설치 → 백업 복원 → 데이터 확인) | **PASS** | §3 Z01~Z05 |
| 19 | 외부 AI 모델 연결 설정 | **PASS**(설정·도달) | T13: `/api/tags` 스텁으로 V12 PASS. 스텁은 모델이 아님 |
| 20 | AI 실제 추론(학습메이트 답변·퀴즈·요약·비전·RAG) | **NOT TESTED** | 모델 다운로드·추론 금지(지시). A08·C04·D04 |
| 21 | 그룹 화상(OpenVidu/coturn) | **BLOCKED** | Windows Docker Desktop 은 coturn host network 미지원(D05) |
| 22 | Linux 스크립트(.sh) | **PASS**(Git Bash 에서 verify.sh 실행) / Linux 서버 설치 **NOT TESTED** | T11 — Linux 호스트 실설치는 미실행 |
| 23 | PowerShell 5.1 / 7 호환 | **PASS** | 파서 검사 0 오류(5.1·7), install(5.1)·verify(5.1·7) 실행 |
| 24 | 온라인 설치(Private 저장소 kimdohyen/studybridge pull) | **PASS** | §3-4 O01~O02: 앱 이미지 4개·공식 4개 digest 고정 pull, frontend(게시 보류)는 tar — 새 볼륨 + API 25 PASS / 0 FAIL |

API 통합 검사(-Full) 최종: **PASS 25 / FAIL 0 / NOT TESTED 3 / BLOCKED 1**(T06). verify 기본 점검: **PASS 11 / NOT TESTED 3**(AI 미설정 상태의 정상값).

## 3. 최종 패키지 zip 설치·복원 검증(신규 설치 환경 복원)
최종 zip(v1 — 최종본과 차이는 문서 2개·restore.ps1 변수명 수정·Android 소스 제외, 아래 F8)을 Windows `Expand-Archive` 로 새 폴더에 풀어
별도 프로젝트 `studybridge-restoretest`(포트 9543/9188/9189, 비밀값·CA 모두 새로 생성)로 설치 → 1차 설치본 백업을 복원 → 데이터 확인.

| 단계 | 결과 | 근거 |
|---|---|---|
| zip 해제 + 패키지 전체 SHA256SUMS(74개) | **PASS** | Z01: 불일치 0 |
| 오프라인 설치(install.ps1, PowerShell 5.1) | **PASS** | Z02: 이미지 ID 8개 일치, 새 CA·인증서, 8개 healthy |
| verify | **PASS** 11 / NOT TESTED 3 | Z03 |
| 백업 복원(restore.ps1 -From, DB + 파일 15객체) | **PASS** | Z04: SHA-256 확인 → 단일 트랜잭션 복원 → 코드 호환 패치·DCL → mc mirror → 기동 |
| 복원 데이터 확인(다른 DB 비밀번호·MinIO 계정·JWT 키·CA 환경) | **PASS** 5/5 | Z05: 로그인·자료 파일(SHA-256)·플래너 PDF·프로필 사진·채팅·게시글·마인드맵 |
| 테스트 정리 | 완료 | Z06: 테스트 프로젝트 컨테이너 제거, 테스트 볼륨 4개 삭제(이 테스트가 만든 것만) |

### 3-2. 이 PC 의 최종 실행 인스턴스(최종 zip 에서 설치)
최종 zip 을 `C:/Users/YJU/StudyBridge-Final-20261201/run/StudyBridge` 에 풀어(73개 SHA-256 일치) 1차 설치본의 `.env`(같은 데이터 볼륨)와
기존 APK 가 신뢰하는 CA(지문 39:09:4B:D0…)를 이어 받아 설치 → 1차 설치본 컨테이너는 제거(볼륨 유지).

| 단계 | 결과 | 근거 |
|---|---|---|
| zip 해제·무결성 | **PASS**(73/73) | Z09 |
| install.ps1(기존 CA 재사용, 서버 인증서 재발급) | **PASS**(F11 수정 후) | Z11 |
| verify | **PASS** 11 / NOT TESTED 3 | Z12 |
| 데이터 연속성(1차 설치본 데이터) | **PASS** 5/5 | Z13 |
| 실행 폴더 파일 = 최종 zip 내용 | 일치(불일치 0) | 빌드 후 대조 |

## 3-3. 단일 Private 저장소 통합(2026-12-02)
| 단계 | 결과 | 근거 |
|---|---|---|
| 새 이미지 빌드: database-r20261202(pgvector+초기화 SQL), app-r20261202(nginx+안내 페이지, APK 미포함) — 기존 3개는 재빌드 없이 docker tag | 완료 | ID a1d949df… / 515447b5… |
| 새 이미지 보안 검사(레이어 비밀 스캔·ENV·TURN 값) | **PASS**(지적 2건은 공식 베이스의 공개 CA 인증서, 개인키 0) | 이미지 스캔 |
| backend 11a5adff push 전 검사(레이어 9개·ENV·history·TURN·jar 기본값) | **PASS**(기본값·CVE 는 기록) | IMAGES.md |
| Spring 내부 API 키 강제 주입(이 배포) | **PASS** — 키 없으면 compose 기동 거부, Spring·FastAPI 실효 키 = 랜덤 64자, 무인증·잘못된 키 401. 코드에는 리터럴 기본값 없음(정정) | U04 |
| 실행 인스턴스 통합 태그로 교체(데이터 볼륨 유지) | **PASS** — verify 11 PASS, 이미지 ID 9개 일치, 영속 5/5 | U01~U03 |
| 게시 게이트(release_gate) | frontend·APK **FAIL**(옛 TURN 값 존재 — 게시 보류 근거), database·app **PASS** | U06 |

## 3-4. 온라인 설치(Docker Hub Private 저장소, 2026-12-02)
push: fastapi-4db38372·spring-11a5adff·database-r20261202·app-r20261202 + 별칭 4개(U05) → 레지스트리 digest = 로컬 ID, 별칭 = 버전 태그, 익명 manifest·tags/list 401, Hub API 404(U07).
기존 `fastapi-latest` 그대로. 온라인 테스트는 최종 패키지 구성 폴더에서 별도 프로젝트(`studybridge-onlinetest`, 9543/9188/9189)로 실행.
로컬 이름표(버전 태그)를 떼고 실행해 실제로 레지스트리에서 받는지 확인했다(이미지 데이터·실행 중 스택은 그대로 — 레이어는 로컬 캐시 재사용).

| 단계 | 결과 | 근거 |
|---|---|---|
| install.ps1 -Online | **PASS** — Private 저장소 4개·공식 4개 digest 고정 pull, frontend 는 보류 이미지라 tar 자동 적재, 이미지 ID 9개 일치, 8개 healthy | O01 |
| verify -Full(새 DB 볼륨 = database 이미지 안 초기화 SQL) | **PASS** 12 / NOT TESTED 2, API **25 PASS / 0 FAIL** / NOT TESTED 3 / BLOCKED 1 | O02 |
| 정리 | 테스트 프로젝트 컨테이너 제거, 테스트 볼륨 4개 삭제 | O03 |
온라인 설치의 전제: `docker login -u kimdohyen`(Private 저장소 읽기 권한). 이 PC 는 Docker Desktop 에 이미 로그인된 상태로 실행했다.

## 4. 검증 중 발견·수정한 결함(모두 수정 후 재검증)
| # | 결함 | 원인 | 수정 | 재검증 |
|---|---|---|---|---|
| F1 | PowerShell 5.1 에서 install 이 첫 이미지 확인에서 중단 | EAP=Stop 에서 docker stderr 가 NativeCommandError | 전역 Continue + 종료코드 판정 | T02 PASS |
| F2 | install 이 끝나지 않음(compose up 이 포그라운드) | 고급 함수가 `-d` 를 `-Debug` 로 흡수 | `$args` 전달 함수로 변경 | T02 5초 종료 |
| F3 | 마인드맵 저장 500 | 운영 구조 CHECK 에 MINDMAP 없음 | DDL 코드 호환 패치 + 기존 DB 패치 SQL | T06 C05 PASS |
| F4 | (예방) roadmap_steps.description 255자 제한 | 운영 구조 varchar(255) vs 엔티티 TEXT | 같은 패치 | 스키마 확인 |
| F5 | 복원 시 테이블이 먼저 지워지고 실패 | 덤프의 vector 확장 DROP 을 앱 역할이 못 함 | 확장 항목 제외 + `--single-transaction` | 일회용 DB 복원 PASS |
| F6 | (예방) 파일 볼륨 tar 백업은 다른 설치에 복원 시 IAM 충돌 위험 | .minio.sys 포함 | 버킷 객체 mc mirror | T10 PASS |
| F7 | verify.sh V04 오판 | boolean 문자열 'false' vs 'f' | 비교값 수정 | T11 PASS |
| F8 | 복원 시 덤프 대신 컨테이너 ID 를 복사(복원 실패, DB 무변경) | PowerShell 변수 대소문자 무시: 매개변수 `$Db` 와 컨테이너 `$db` 충돌 | 컨테이너 변수 `$dbCid` | Z04 PASS |
| F9 | Git Bash `sha256sum` 의 `*파일명`(바이너리 표시) 미해석 | 체크섬 파서 | `*` 허용 | Z04 무결성 확인 PASS |
| F11 | 기존 CA 를 tls 폴더에 복사해 넣고 설치하면 인증서 단계 실패 | Windows 바인드 마운트에서 Windows 가 만든 파일 chmod 거부 + set -e | chmod 실패를 경고로 처리(gen-certs.sh) | Z11 PASS |
| F10 | (보안) 배포 패키지에 Android 소스 동봉 시 운영 TURN 자격증명 포함 | 소스 하드코딩(기존 결함) | 소스 아카이브 제외, SECURITY.md 에 교체 권고 | 패키지 검사 |

## 5. 하지 않은 것(범위·권한)
* 모델 다운로드·Ollama 이미지 다운로드·AI 추론 — 하지 않음(지시)
* 기존 `studybridge-portable` 스택 중지 — 시도했으나 권한 정책상 거부되어 그대로 둠(포트 충돌을 피해 9443 계열 사용)
* sbdb-* 컨테이너·볼륨, 옛 studybridge_* 볼륨, EC2·ai07·RDS·S3 — 변경 없음
* Docker Hub: 사용자 승인(지도교수 지시의 인수인계 목적) 후 단일 Private 저장소에 4개 push, frontend 는 TURN 문제로 보류. 개별 저장소(Public)·fastapi-latest 는 변경·삭제하지 않음
* Linux 서버 실설치, 실기기 Android, 실제 APK 를 통합 스택에 연결한 E2E — NOT TESTED
