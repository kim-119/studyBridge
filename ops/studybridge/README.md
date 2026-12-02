# StudyBridge 통합 배포 패키지

Docker Desktop(또는 Docker Engine)만 있으면 StudyBridge 전체 서비스를 한 PC·서버에서 실행합니다.
Docker Desktop 에는 **`studybridge`** 라는 Compose 프로젝트 하나로 표시됩니다.

```
studybridge                       이미지: 단일 Private 저장소 kimdohyen/studybridge 의 서비스·버전 태그
 ├─ fastapi      AI 서버 애플리케이션(멀티에이전트·RAG·비전·SSE)      kimdohyen/studybridge:fastapi-4db38372
 ├─ spring       REST·JWT·JPA·WebSocket 백엔드                        kimdohyen/studybridge:spring-11a5adff
 ├─ database     PostgreSQL 16 + pgvector 0.8.2 + 초기화 SQL(데이터 없음) kimdohyen/studybridge:database-r20261202
 ├─ frontend     React 프로덕션 빌드 + nginx(SPA·/api·SSE·WebSocket)   kimdohyen/studybridge:frontend-4db38372 (레지스트리 게시 보류)
 ├─ app          Android APK 배포·다운로드 서버(nginx, APK 는 마운트)  kimdohyen/studybridge:app-r20261202
 ├─ redis        세션·캐시(기기별 로그인 세션)                         redis:7.4.9-alpine
 ├─ minio        S3 호환 파일 저장소(AWS S3 대체)                      Chainguard MinIO(digest 고정)
 ├─ minio-init   버킷·권한·APK 메타데이터 1회 초기화(실행 후 종료)
 └─ tls-proxy    HTTPS 단일 진입점(웹·Android·파일·APK)                nginx:1.27-alpine
   (선택) openvidu · coturn — 그룹 화상, Linux + 공인 IP 서버 전용(--profile media)
```

> **이 패키지에는 AI 모델 가중치(Qwen3 14B, Qwen3-VL, E5 등)와 Ollama 가 들어 있지 않습니다.**
> AI 답변·요약·퀴즈 생성·비전 분석은 별도 AI 서버를 연결해야 동작합니다(§5). 그 밖의 기능(회원·자료·플래너·게시판·그룹·리포트 등)은 바로 동작합니다.

## 1. 요구사항
| 항목 | 내용 |
|---|---|
| OS | Windows 10/11(Docker Desktop, WSL2) 또는 Linux(Docker Engine 24+ / compose v2) |
| 메모리 | Docker 에 6GB 이상 권장(실측 사용량 약 2GB: fastapi ~0.9GB, spring ~0.7GB, 나머지 ~0.3GB) |
| 디스크 | 이미지 약 4.5GB(풀린 크기) + 데이터 |
| 포트 | 8443(HTTPS), 8088(웹 HTTP, 이 PC 전용), 8089(APK HTTP, 이 PC 전용) — `.env` 에서 변경 |
| 그 밖 | 다른 도구 불필요(인증서는 이미지 안의 openssl 로 만든다). 인터넷은 온라인 설치에만 필요 |

## 2. 설치(최소 명령)
**Windows** — 압축을 푼 폴더에서 PowerShell:
```powershell
Set-ExecutionPolicy -Scope Process Bypass     # 이 창에서만 스크립트 실행 허용
.\install.ps1                                 # 오프라인 설치(images\*.tar 사용, 인터넷 불필요)
.\verify.ps1                                  # 점검(PASS / FAIL / NOT TESTED)
```
**Linux**:
```bash
chmod +x *.sh scripts/*.sh && ./install.sh && ./verify.sh
```
* 온라인 설치(Docker Hub 에서 받기): 먼저 `docker login -u kimdohyen`(Private 저장소 — 읽기 전용 액세스 토큰 권장) → `.\install.ps1 -Online` / `./install.sh --online`.
  fastapi·spring·database·app 은 `kimdohyen/studybridge` 에서 digest 고정으로 받고, redis·minio·nginx 는 공식 저장소에서 받는다.
  frontend 는 TURN 자격증명 문제로 레지스트리 게시를 보류했으므로 **온라인 모드에서도 패키지의 `images/` tar 를 자동으로 쓴다**(`images.lock.tsv` 의 원천이 `-`).
* 서버 주소 지정: `-PublicHost 192.168.0.10`(기본: 이 PC 의 LAN IPv4 자동 선택). 웹·Android·파일 URL 이 모두 이 주소를 쓴다.
* install 이 하는 일: Docker 점검 → `.env` 생성(비밀값 **새로** 랜덤 생성, 기존 값 유지) → 이미지 준비 후 **이미지 ID 대조**(`images/images.lock.tsv`)
  → 사설 CA·서버 인증서(`tls/`) → `docker compose up`(프로젝트 `studybridge`) → healthy 대기. 여러 번 실행해도 안전(멱등).

설치가 끝나면 화면에 접속 주소가 나옵니다.
| 용도 | 주소 |
|---|---|
| 웹(HTTPS, LAN 공용) | `https://<서버주소>:8443` — 사설 CA 라 브라우저 경고가 나면 `app\release\studybridge-ca.crt` 를 신뢰 저장소에 설치 |
| 웹(이 PC, HTTP) | `http://127.0.0.1:8088` |
| Android APK | `https://<서버주소>:8443/downloads/android/` (또는 `http://127.0.0.1:8089/`) |
| 관리자 | `ADMIN_EMAIL`(기본 admin@studybridge.com) / 비밀번호 = `.env` 의 `ADMIN_INITIAL_PASSWORD` → 첫 로그인 후 변경 |

## 3. 일상 운영
| 작업 | Windows | Linux |
|---|---|---|
| 시작 | `.\start.ps1` | `./start.sh` |
| 중지(컨테이너 유지) | `.\stop.ps1` | `./stop.sh` |
| 컨테이너 제거(데이터 유지) | `.\stop.ps1 -Remove` | `./stop.sh --remove` |
| 점검 / 전체 API 점검 | `.\verify.ps1` / `.\verify.ps1 -Full` | `./verify.sh` / `./verify.sh --full` |
| 백업(DB + 파일) | `.\scripts\backup.ps1` → `backups\<시각>\` | `scripts/backup.sh` |
| 복원 | `.\scripts\restore.ps1 -From backups\<시각>` | `scripts/restore.sh --from backups/<시각>` |
| 시연용 합성 데이터 적재 | `.\scripts\restore.ps1 -From database\sample` | `scripts/restore.sh --from database/sample` |
| 로그 | `docker compose -p studybridge logs -f spring` | 같음 |

* **데이터는 Docker 볼륨에 남습니다**: `studybridge_database_data`(DB), `studybridge_storage_data`(파일), `studybridge_cache_data`(Redis), `studybridge_fastapi_models`(임베딩 캐시).
  stop/start/컨테이너 재생성에도 유지됩니다. 볼륨을 지우는 명령(`down -v`, `volume prune`)은 이 패키지의 어떤 스크립트도 쓰지 않습니다.
* 복원은 단일 트랜잭션입니다 — 실패하면 DB 는 복원 전 상태 그대로입니다. 복원 후 코드 호환 패치(`database/patches/`)와 권한(DCL)을 다시 적용합니다.

## 4. 폴더
| 경로 | 내용 |
|---|---|
| `compose.yaml` | 전체 서비스 정의(프로젝트 `studybridge`, 내부 네트워크·헬스체크·재시작 정책·볼륨). 비밀 없음 |
| `.env.example` | 환경변수 양식. install 이 `.env` 로 복사하고 비밀을 생성(`.env` 는 외부 반출 금지) |
| `images/` | 오프라인 이미지 9개(`docker save`) + `images.lock.tsv`(서비스·버전 태그·이미지 ID·digest·온라인 원천 고정표) |
| `database/init/` | 초기화 SQL 원본(같은 파일이 database 이미지 안에 들어 있다): `00-roles.sh`(DCL 역할) → `01-extensions.sql` → `02-schema.sql`(DDL 54 테이블) → `03-seed.sql`(DML) → `04-dcl.sql`(권한) |
| `database/patches/` | 기존 DB·운영 덤프용 코드 호환 패치(멱등) |
| `database/sample/` | **합성** 시연 데이터(테스트 계정 @portable.test 만) — DB 덤프·DML(`sample-data.sql`)·첨부 파일 |
| `app/` | `release/`(APK·version.json·SHA256SUMS·build-info), `www/`(다운로드 안내 페이지). Android 소스는 넣지 않았다(docs/ANDROID_APP.md §4) |
| `config/` | nginx 설정(tls-proxy·app), FastAPI 운영 튜닝 값(비밀 없음) |
| `scripts/` | 백업·복원·APK 교체·인증서 생성·MinIO 초기화·API 통합 검사 |
| `docs/` | 아키텍처·DB·Android·외부 AI·AWS 독립·보안·테스트 결과·ADR |
| `SHA256SUMS` | 패키지 전체 파일 무결성 — `sha256sum -c SHA256SUMS` (Windows: `Get-FileHash`) |

## 5. 외부 AI 서버 연결(선택)
`.env` 에서 설정 후 `.\start.ps1`:
```
AI_TEXT_BASE_URL=http://<AI 서버>:11434        # Ollama 호환 API (같은 PC 면 http://host.docker.internal:11434)
AI_TEXT_MODEL=qwen3:14b
AI_VISION_BASE_URL=http://<AI 서버>:11434
AI_VISION_MODEL=qwen3-vl:4b-instruct
OPENAI_API_KEY=                                # 선택: 2·3차 에이전트·비전 답변
```
`.\verify.ps1` 의 V12 가 AI 서버 도달·모델 등록 여부를 확인합니다(추론은 하지 않음). 자세한 내용: `docs/AI_EXTERNAL.md`.
임베딩(RAG)은 기본값 `SB_HF_HUB_OFFLINE=1` 로 **모델 자동 다운로드를 막아 둡니다** — 캐시 볼륨에 모델을 직접 복원한 경우에만 동작합니다.

## 6. Android 앱
> local-main 저장소와 GitHub Release 에는 APK 가 없습니다. 아래 참고용 APK 는 학교 내부 인수인계 패키지에만 있고, **운영 TURN 자격증명이 들어 있어 공개 배포하지 않습니다**. 각 서버에서 개별 빌드하세요(루트 README 19·20장).

`app/release/StudyBridge-latest.apk` 는 **`https://10.30.4.163:8443` 서버와 그 서버의 사설 CA 로 빌드된 참고용 APK** 입니다.
다른 주소·인증서로 설치한 서버에서는 앱이 접속하지 못합니다 → `docs/ANDROID_APP.md` 의 재빌드 절차 후 `.\scripts\update-apk.ps1` 로 교체하세요.
웹의 "앱 다운로드" 화면과 Spring `/api/app/version` 은 `app/release/version.json` 을 그대로 보여 줍니다.

## 7. 알려진 제약(정직한 현재 상태)
* AI 실제 추론(학습메이트 답변·퀴즈·요약·비전)은 이 패키지로 **검증하지 않았습니다**(NOT TESTED). 외부 AI 서버 연결은 설정·도달성만 확인했습니다.
* 이미지 취약점: FastAPI Critical 24 / High 171, 백엔드 Critical 14 / High 57(운영과 같은 버전 고정). **운영 배포 적합 판정을 받은 이미지가 아닙니다** — `docs/SECURITY.md`.
* 그룹 화상(OpenVidu/coturn)은 Windows Docker Desktop 에서 동작하지 않습니다(BLOCKED). Linux + 공인 IP 서버에서 `--profile media`.
* 비밀번호 찾기 메일은 SMTP 설정이 있어야 합니다(없으면 해당 기능만 503).
* FastAPI 의 학습 데이터 수집 경로(`ai.training_*`)는 이미지에 asyncpg 가 없어 동작하지 않을 가능성이 큽니다(운영 ai07 과 같은 구성, 코드 정적 조사 — 미실행).
* 이 패키지의 frontend 이미지와 APK 에는 기존 소스에 하드코딩된 운영 TURN 자격증명이 들어 있습니다 — **패키지를 외부에 공개 업로드하지 마세요**(`docs/TURN_CREDENTIAL_REMEDIATION.md`).
* 테스트 결과 전체: `docs/TEST_RESULTS.md`.

## 8. 포트가 이미 사용 중일 때 · 기존 APK 를 새 서버에 연결할 때
* install/start 가 `port is already allocated` 로 실패하면 `.env` 의 `SB_HTTPS_PORT`·`SB_HTTP_PORT`·`SB_APP_PORT` 를 비어 있는 포트로 바꾸고 `.\start.ps1`.
  예) 개발 PC 에 다른 StudyBridge 스택이 8443·8088 을 쓰는 경우 9443·9088·9089 로 실행(2026-12-01 개발 PC 실제 구성).
* APK 는 빌드 때 정한 **주소·포트·CA** 로만 접속한다. 포함된 APK(`https://10.30.4.163:8443`, CA 지문 39:09:4B:D0…)를 그대로 쓰려면 세 가지가 모두 같아야 한다:
  1. 서버 LAN IP 가 10.30.4.163 이고 `SB_HTTPS_PORT=8443`(그 포트를 쓰는 다른 스택은 먼저 중지)
  2. `tls\ca.crt`·`tls\ca.key` 를 그 APK 를 만든 서버의 CA 로 둔 뒤 install(서버 인증서만 새로 발급) — CA 개인키는 보안 매체로만 옮긴다
  3. `.erify.ps1` 로 HTTPS·CA 검증 확인
  하나라도 다르면 `docs/ANDROID_APP.md` §4 의 재빌드 절차로 그 서버용 APK 를 만든다.

