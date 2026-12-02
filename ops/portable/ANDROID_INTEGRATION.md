# StudyBridge Portable — Android 통합 연동 보고서 (2026-12-01)

목표: AWS(EC2·RDS·S3)·ai07 없이 독립 Docker 서버 하나에서 **웹과 Android 앱이 같은 Spring Boot REST API** 를 쓰도록 통합하고, 2027년 인수자가 패키지만으로 복원할 수 있게 한다.
환경: Windows 11, Docker Desktop 29.4.0(WSL2 VM 7.47GiB), RTX 3050 8GB, Android 에뮬레이터 Pixel_10(API 36.1, `-read-only`). 실기기 없음.
증빙: `state/android-integration-20261201/`(gitignore) — `logs/<단계>.log`(명령·종료코드·마스킹된 출력), `reports/*.json`, `screenshots/*.png`.

## 1. 결론

* Spring Boot 가 웹·Android 공통 API 서버로 동작하고, PostgreSQL·Redis·FastAPI(×2)·Ollama(×2)·MinIO 가 Docker 내부 이름으로 연결된다. 외부 공개 포트는 `127.0.0.1:8088`(로컬 웹)과 HTTPS `SB_PUBLIC_HOST:8443` 둘뿐.
* AWS S3 를 MinIO 로 대체(Spring 소스 3파일 + 새 로컬 이미지 태그). 파일 업로드·다운로드·삭제·권한·재시작 후 유지가 웹 API 와 **실제 APK** 양쪽에서 통과.
* Android Portable APK(`kr.co.studybridge.app.portable`)가 사설 CA 를 **서버 호스트에만** 신뢰하는 NSC 로 HTTPS 연결 — 운영 앱·서명·CI 경로는 변하지 않음(회귀 확인).
* 오프라인 이미지 패키지(12개, 8.3GB)로 레지스트리 없이 격리 스택을 띄우고, SQL 덤프 + 파일 이전으로 기존 사용자 데이터를 복원(SHA-256 일치)했다.
* **qwen3:14b·비전 모델은 이 PC 에 설치돼 있지 않다**(이전 세션 승인 삭제). 지시대로 다운로드·추론하지 않았다 → AI 답변 계열은 NOT TESTED.

## 2. 아키텍처

### 현재(운영, 변경하지 않음)
```
웹 브라우저 ─┐                                    ┌─ RDS PostgreSQL(pgvector)
Android 앱 ──┼─ https://studybridge.co.kr ─ EC2 nginx ─ Spring(:8080) ─┼─ Redis(EC2 컨테이너)
(VITE_API_BASE_URL)                                 ├─ AWS S3 (presigned URL → 브라우저/앱이 S3 에서 직접 다운로드)
                                                    ├─ OpenVidu/coturn(EC2 공인 IP)
                                                    └─ ai07 FastAPI ← SSH 역터널 5개 → Ollama qwen3:14b / qwen3-vl (GPU 16GB)
```

### 목표(Portable, 이번 구성)
```
웹 브라우저 ─┐  https://SB_PUBLIC_HOST:8443 (사설 CA 또는 공인 인증서)
Android 앱 ──┘           │
 (.portable, NSC)   ┌────▼──────── tls-proxy (nginx) ───────────────┐
                    │ /studybridge-materials/*  (Host 보존, SigV4) │──► minio:9000 ─ [minio_data]
                    │ 그 밖                                          │──► frontend:80 (SPA, /api, /ws-group)
                    └───────────────────────────────────────────────┘           │
                                                                     spring:8080 ◄┘ (REST·SSE·STOMP)
                     127.0.0.1:8088 ─► frontend (로컬 웹, 선택)          │
           ┌──────────────┬──────────────┬───────────────┬──────────────┤
       postgres:5432   redis:6379   minio:9000(내부 S3)  fastapi-primary/secondary:8000
       [postgres_data] [redis_data]  [minio_data]          │  (boto3 AWS_ENDPOINT_URL_S3)
                                                        ollama:11434 [ollama_models]  ollama-vision:11434 [ollama_vision_models]
                                                        (GPU 패스스루, 모델 가중치는 볼륨 — 이미지에 없음)
```
presigned URL 은 Spring 이 `AWS_S3_PUBLIC_ENDPOINT=https://SB_PUBLIC_HOST:8443` 로 서명 → 웹·앱이 같은 주소로 내려받는다(내부명 `minio` 노출 없음, 서명 후 URL 변경 없음).

## 3. 단계별 결과와 발견·수정 사항

| 단계 | 결과 | 발견한 문제 → 조치 |
|---|---|---|
| 1 분석 | Android 소스는 portable 브랜치(4db38372)가 아니라 `studyBridge-readme`(main 0e626b26)에 있음. main 과의 백엔드 차이 3파일(STOMP heartbeat, 채팅 id) — 앱은 없어도 동작(D02·W13) | API 주소는 기존 `VITE_API_BASE_URL`(기본 운영, https 강제). 하드코딩: 웹 TURN EC2 IP, 모바일 TURN 기본값(화상 전용) → AWS_DEPENDENCIES.md |
| 2 백엔드 통합 | 11개 서비스 healthy, 서비스명 통신, 비공개 포트 확인(P5-02), 재생성 후 데이터 유지(P5-20·21) | Ollama 모델 미설치(MODEL_RESTORE.md). `compose.yaml` 이 `AWS_S3_BUCKET` 빈 값으로 기본값을 덮던 문제 → MinIO 오버레이가 버킷 지정 |
| S3 → MinIO | TDD RED 6 → GREEN 8/8, Linux 전체 702 tests 0 fail. 새 태그 `4db38372-s3compat` | MinIO 공식 이미지 pull 불가 → Chainguard(digest·서명 검증). 이미지에 grep 없음·minio-client 에 sh 없음 → mc/bash 만 사용. `group_study_materials.s3key` 실제 컬럼명(밑줄 없음) |
| 3 Android API | HTTPS+사설 CA(SAN), NSC 호스트 한정 신뢰, CORS(`*`)·MinIO CORS(`https://localhost`) | Windows curl(Schannel)은 사설 CA CRL 없음으로 실패 → `--ssl-no-revoke` 안내. refresh JWT 가 같은 초 안에서 동일 문자열(jti 없음) — 기존 동작, 테스트 보정 |
| 4 APK | `assemblePortable` 생성·검사(P6-11), ~~재빌드 SHA-256 동일(재현 가능)~~ **정정(2026-12-01 S4)**: P6-40 은 `cmd //c` 가 실행되지 않아 이전 APK 를 복사한 것이었다(재현성 미검증). 수정 후 APK 내용(API 주소·NSC 호스트) 검증 가드 추가, 운영 `app-debug.apk` 경로·패키지·NSC 무변화(P6-33) | 빌드 스크립트가 `gradlew` 줄바꿈을 바꾸던 문제 → `gradlew.bat` 사용으로 소스 무수정 |
| 5 품질 | API 22 PASS, 재시작 5 PASS, 앱 E2E 16 PASS, 오프라인 복원 5+22 PASS(아래 표) | 테스트 드라이버 HashRouter 오판·초 경계 문제는 원인 규명 후 테스트 쪽 수정(제품 결함 아님) |
| 6 패키지 | 이미지 백업·로드·ID 대조, start/stop/healthcheck/backup/restore(+ps1), S3 이전·키 대조, RECOVERY·MODEL_RESTORE | `images.sh load` 는 같은 레이어가 있어도 Ollama 1개당 약 5분 |

## 4. 기능 검증 결과(요청 17항목)

| # | 항목 | 결과 | 근거 |
|---|---|---|---|
| 1 | 회원가입 | **PASS** | API A03(중복 400), 앱 화면 W04 |
| 2 | 로그인·로그아웃 | **PASS** | A04(오비번 401·무토큰 401), A09, 앱 W05 |
| 3 | JWT Refresh | **PASS** | A05(회전·이전 토큰 401), 앱 Keystore 보관·재시작 자동 로그인 W06 |
| 4 | 학습메이트 AI 채팅 | **NOT TESTED** | 모델 미설치·추론 금지. 방 생성·라우팅·FastAPI→Ollama 연결(P2-14)만 확인. 기존 증빙에도 Portable 추론 기록 없음(FASTAPI_IMAGE.md §4) |
| 5 | SSE 스트리밍 | **PASS**(경로) / LLM 토큰 스트림 NOT TESTED | `text/event-stream` route_message→all_complete→done, TLS→nginx×2→Spring(A07), 앱 fetch 스트림(W12). 타임아웃: nginx 3600s·Spring async 1800s·idle 180s(설정 확인) |
| 6 | 자료보관함 | **PASS** | 폴더·업로드·목록·상세·PDF 미리보기(B01, W07~W09, 스크린샷 06·07) |
| 7 | 파일 업로드·다운로드 | **PASS** | MinIO 객체·SHA-256·변조 서명 403·타인 403·삭제 후 404(B01~B05, C02, E01, W07, W10) |
| 8 | 마인드맵 | **PASS**(저장·조회) / 시맨틱 그래프 NOT TESTED | C05 / LLM 필요 |
| 9 | 학습 플래너 | **PASS** | CRUD·PDF 생성·다운로드(C01·C02), 앱 생성→화면(W11, 스크린샷 09) |
| 10 | 오답노트 | **PASS**(목록) / 생성·PDF **NOT TESTED** | C03 / 퀴즈 생성이 LLM 필요(C04) |
| 11 | 그룹스터디 | **PASS** / 화상 **BLOCKED** | 생성·참여·커버 이미지·STOMP WSS 채팅(D01·D02·W13) / Windows coturn 미지원(D05) |
| 12 | 그룹퀴즈 | **PASS**(조회) / 생성·진행 **NOT TESTED** | D03 / D04(LLM) |
| 13 | 게시판 | **PASS** | 작성·PDF 첨부·댓글·목록(E01), 웹 글→앱 화면(W15) |
| 14 | 학습리포트 | **PASS** | 타이머·집계(E02), 앱 화면(W14) |
| 15 | 웹↔앱 동기화 | **PASS**(주의 사항 있음) | 앱 생성→웹 조회, 웹 생성→앱 화면(W15). 계정당 refresh 1개라 웹 로그인 시 앱은 30분 후 재로그인(기존 동작, A06) |
| 16 | 컨테이너 재시작 후 | **PASS** | down/up 후 R01~R05, 격리 스택 복원 P11-17 |
| 17 | AWS 운영 서버 없이 실행 | **PASS**(위 범위) | AWS 자격 없음·MinIO·로컬 DB·사설 TLS. 오프라인 이미지로 격리 기동(P11-11). 외부 서비스 의존(OpenAI·SMTP·OpenVidu)은 AWS_DEPENDENCIES.md |

추가: Android 에뮬레이터 네트워크 **PASS**(LAN IP 경유, W00~W15) · 실기기 LAN **NOT TESTED**(기기 없음, Windows 방화벽 인바운드 미변경) · Development 프로파일(10.0.2.2) 빌드·실행 **NOT TESTED** · TLS/NSC/평문 차단 **PASS**(W02·W03) · WebSocket **PASS** · OpenVidu **BLOCKED**.

## 5. 변경 파일

**portable 저장소**(`feature/portable-docker`, 미커밋)
* 백엔드: `backend/src/main/java/.../config/S3Config.java`, `.../service/StudyJournalS3Service.java`, `backend/src/main/resources/application.yml`, 테스트 `S3ConfigTest.java`·`StudyJournalS3ServiceTest.java`
* Compose: `compose.yaml`(EXHIBIT 전달), 신규 `compose.minio.yaml`, `compose.tls.yaml`, `compose.offline.yaml`, `docker/nginx/tls-proxy.conf.template`
* 스크립트: `install.sh/.ps1`, `backup.sh`, `restore.sh`, `lib/common.sh` 수정 / 신규 `start`·`stop`·`healthcheck`·`images`·`tls-init`(.sh+.ps1), `backup.ps1`·`restore.ps1`, `tls/gen-certs.sh`, `minio/{minio-init,migrate-from-s3,check-db-keys}.sh`, `lib/evidence.sh`
* Android: `android/build-apk.sh`, `android/profiles/{production,portable,development}.env`
* 테스트: `tests/static/test_storage_tls_contract.py`(12), `tests/integration/portable_api_check.py`, `tests/android/webview_e2e.mjs`
* 문서: 이 파일, `AWS_DEPENDENCIES.md`, `MODEL_RESTORE.md`, `RECOVERY.md`, `licenses/README.md`, `docs/adr/0003-*.md`, `.env.example`, `.gitignore`(tls/ dist/ images/)

**Android 소스**(`C:\Users\YJU\studyBridge-readme` 의 worktree `C:\Users\YJU\studyBridge-android-portable`, 브랜치 `feature/android-portable` ← main 0e626b26, 미커밋·미푸시)
* `android/app/build.gradle`(portable 빌드 타입 + NSC 생성 태스크), 신규 `android/app/src/portable/{AndroidManifest.xml,res/values/strings.xml}`

**이미지**: 새 로컬 태그 `kimdohyen/studybridge-backend:4db38372-s3compat`(`sha256:00aa291d…`). 기존 태그·digest 덮어쓰기 없음, push 없음.

## 6. 신규 PC 설치(표준 Portable)
```powershell
# Windows(PowerShell 7) — 사전: Docker Desktop, Git for Windows. 패키지 폴더의 ops\portable 에서
.\scripts\install.ps1 -Mode standalone -LocalDb -PublicHost <서버IP> -HttpsBind <서버IP> -Offline ..\..\images   # 또는 -Gpu
.\scripts\restore.ps1 db <백업>\db-postgres.dump          # (기존 데이터) 데이터 없는 새 설치 DB 에만(사용자 데이터가 있으면 거부)
.\scripts\restore.ps1 storage <백업>                      # (기존 파일) 빈 버킷에만
bash scripts/minio/check-db-keys.sh                       # DB 참조 파일 누락 확인
.\scripts\healthcheck.ps1
```
```bash
# Linux
scripts/install.sh --mode standalone --localdb --gpu --public-host <서버IP> --https-bind <서버IP> --offline ../../images
```

## 7. Android 빌드·설치
```bash
# 사전: Node 22+, JDK 21, Android SDK(platform 36), Git Bash(Windows). Android 소스 = feature/android-portable 체크아웃
#      Windows 클론은 git config core.autocrlf false 권장(cap sync 가 생성 파일을 LF 로 다시 씀)
ops/portable/android/build-apk.sh --source <android 소스> --profile portable      # → ops/portable/dist/android/StudyBridge-portable-<커밋>.apk + build-info.json + SHA256SUMS
adb install -r ops/portable/dist/android/StudyBridge-portable-<커밋>.apk           # 에뮬레이터/USB 기기
# 프로파일: production(운영 URL, 비교용 debug) | portable(SB_PUBLIC_HOST) | development(에뮬레이터 10.0.2.2)
```
서버 IP·포트·CA 가 바뀌면 APK 를 다시 빌드해야 한다(API 주소·신뢰 호스트가 APK 에 들어간다).

## 8. 설치·사용 매뉴얼에 추가할 내용
* 설치: 패키지 구성(`images/`, `backups/`, `tls/`, `ops/portable`), 표준 설치 명령(§6), 방화벽 인바운드 8443(관리자 수동), PC 를 바꾸거나 IP 가 바뀔 때(RECOVERY #10), 모델 복원(MODEL_RESTORE.md), 사설 CA 를 PC 브라우저에 신뢰 등록하는 법(`tls/ca.crt` — Windows: 인증서 관리자 > 신뢰할 수 있는 루트), 백업 주기(`backup.sh db`·`storage`·`models`·`config` + `tls/ca.key` 보관).
* 사용: 웹 주소 `https://<서버IP>:8443/`, Android "StudyBridge Portable" 설치(출처를 알 수 없는 앱 허용), 운영 앱과 별개 앱·별개 계정 데이터, 웹·앱 동시 로그인 시 재로그인 안내, 화상 스터디·AI 답변 제약(모델·GPU), 파일 크기 50MB 제한.
* 화면 캡처: `state/android-integration-20261201/screenshots/01~12`(회원가입·로그인·홈·자료보관함·PDF 미리보기·마이페이지·플래너·그룹·리포트·게시판).

## 9. 발견된 기존 결함·보안 사항(이번에 수정하지 않음 — 운영과 동일)
| 사항 | 위치 | 권고 |
|---|---|---|
| 관리자 계정 하드코딩 약한 비밀번호 + 기동 로그에 평문 출력 | `AdminInitializer.java` | 환경변수화·로그 제거, 첫 로그인 시 변경 |
| 전시 계정 test1~4 약한 기본 비밀번호 | `ExhibitAccountInitializer`/`application.yml` | Portable 기본 끔(이번 변경), 운영도 행사 후 끄기 |
| `/api/test/**` 인증 없이 공개(성능 시드 10,000행 삽입) | `SecurityConfig.java:49`, `PerformanceTestController` | 운영·Portable 모두 차단 |
| refresh 토큰을 Bearer access 로도 수용(토큰 종류 클레임 없음), refresh JWT 에 jti 없음 | `JwtTokenProvider` | token type 클레임·jti 추가 |
| 계정당 refresh 토큰 1개 | `UserService.refreshToken` | 기기별 세션 저장(웹·앱 동시 사용) |
| Chainguard MinIO/mc Go 의존성 High 2·Medium 1(OS 패키지 0) | ADR-0003 | 새 digest 나오면 교체·재검증 |

## 10. 증빙 색인(`state/android-integration-20261201/logs`)
P2-* 기존 환경·모델·GPU·연결 · P3-S3-* TDD·회귀 · P4-* MinIO 이미지·서명·CVE·TLS·백엔드 빌드 · P5-* 스택 기동·API·재생성 · P6-* APK 빌드·검사·에뮬레이터 E2E·회귀 · P7-* 정적 계약 100 · P8-* 이미지 백업 · P9-* 데이터 백업·키 대조 · P10-* 헬스체크(.sh/.ps1) · P11-* 오프라인 격리 복원.
보고서 JSON: `reports/api-full.json`, `api-persist.json`, `offline-persist.json`, `offline-full.json`, 스크린샷 `screenshots/webview-e2e.json`.

## 11. 남은 일·한계
* qwen3:14b·비전 모델 복원 후(16GB GPU 권장) 학습메이트·퀴즈·오답노트 생성·마인드맵 그래프 E2E(`verify.sh e2e`).
* 실기기 LAN 테스트(같은 Wi-Fi, 방화벽 8443 인바운드), Development 프로파일 실행.
* 실제 운영 S3 → MinIO 이전(읽기 전용 AWS 자격 필요, 운영 담당 승인).
* 커밋·Docker Hub push(사용자 승인 대기). 격리 테스트 볼륨 `studybridge-offline-test_*`(6개)는 남겨 두었다 — 정리는 사용자 결정.
