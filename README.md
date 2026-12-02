<div align="center">

<img src="frontend/public/studybridge-main-logo.png" alt="StudyBridge" width="320" />

**AI 기반 통합 학습 플랫폼 — AWS 없이 내 PC · 학교 서버의 Docker 로 실행하는 인수인계판**

2026학년도 캡스톤디자인 2조 「별이다섯개」 · Web + Android · 브랜치 `local-main`

</div>

## 1. StudyBridge Local Edition

> AWS 운영 버전은 [`main`](https://github.com/kim-119/studyBridge/tree/main) 브랜치입니다. 이 문서의 설치 명령은 깨끗한 clone 에서 실제로 실행해 확인했습니다([검증 완료 기능](#22-검증-완료-기능)).
>
> 배포 자료: [Release local-v1.0.1](https://github.com/kim-119/studyBridge/releases/tag/local-v1.0.1) — 합성 샘플 DB 덤프 · 환경변수 템플릿 · AI 서버 연결용 nginx 템플릿 · SHA256SUMS. Release 태그는 고정 커밋이고, 문서·스크립트의 최신 내용은 이 브랜치의 HEAD 에 있습니다. APK 와 Docker 이미지는 Release 에 없으며 각자 소스에서 빌드합니다.

---

## 목차

1. [StudyBridge Local Edition](#1-studybridge-local-edition)
2. [프로젝트 소개](#2-프로젝트-소개)
3. [Quick Start](#3-quick-start)
4. [최소 및 권장 하드웨어](#4-최소-및-권장-하드웨어)
5. [필수 소프트웨어](#5-필수-소프트웨어)
6. [Windows 설치](#6-windows-설치)
7. [Linux 설치](#7-linux-설치)
8. [Git Clone](#8-git-clone)
9. [Docker 설치](#9-docker-설치)
10. [환경변수 설정](#10-환경변수-설정)
11. [Docker Compose 실행](#11-docker-compose-실행)
12. [PostgreSQL 초기화 및 복원](#12-postgresql-초기화-및-복원)
13. [AI 서버 구성](#13-ai-서버-구성)
14. [Ollama 및 AI 모델 설치](#14-ollama-및-ai-모델-설치)
15. [AI 서버 URL 변경](#15-ai-서버-url-변경)
16. [LAN 연결](#16-lan-연결)
17. [웹 서비스 실행](#17-웹-서비스-실행)
18. [Android APK 개별 빌드](#18-android-apk-개별-빌드)
19. [인증서 생성 및 설치](#19-인증서-생성-및-설치)
20. [로컬 시스템 아키텍처](#20-로컬-시스템-아키텍처)
21. [Android 요청 시퀀스](#21-android-요청-시퀀스)
22. [검증 완료 기능](#22-검증-완료-기능)
23. [실행 및 설치 필수 조건](#23-실행-및-설치-필수-조건)
24. [유지보수](#24-유지보수)
25. [종료 및 재시작](#25-종료-및-재시작)
26. [기술문서](#26-기술문서)
27. [프로젝트 디렉터리](#27-프로젝트-디렉터리)
28. [개발팀](#28-개발팀)

---

## 2. 프로젝트 소개
StudyBridge 는 **업로드한 학습 자료(PDF) 하나를 중심으로** 학습 흐름을 이어 주는 통합 학습 플랫폼입니다. 자료를 올리면 요약·퀴즈·오답노트·학습 플래너로 이어지고, 그룹스터디에서 함께 공부할 수 있습니다.

| 영역 | 기능 |
|---|---|
| 자료보관함 | PDF 업로드 · 다운로드 · 폴더 · 권한 |
| AI 학습메이트 | 교수 페르소나 멀티에이전트 Q&A, SSE 스트리밍 |
| 퀴즈 · 오답노트 · 요약 | PDF 기반 자동 생성(AI 모델 필요) |
| 학습 플래너 | 계획 관리 · PDF 내보내기 |
| 그룹스터디 | 그룹 · 채팅(STOMP/WSS) · 공유 퀴즈 · 화상 |
| 게시판 · 리포트 | 게시글 · 첨부 · 댓글, 학습 시간 집계 |
| 회원 | 가입 · 로그인 · JWT · 기기별 세션 |

구성: React 18(Vite) · Spring Boot 3.2(Java 21) · FastAPI(Python 3.12) · PostgreSQL 16 + pgvector 0.8.2 · Redis 7.4 · MinIO(S3 호환) · Ollama · Android(Capacitor 8).

### AWS 운영 버전과의 차이

| 항목 | `main` (AWS 운영) | `local-main` (이 브랜치) |
|---|---|---|
| 웹·백엔드 서버 | AWS EC2 | 내 PC / 학교 서버의 Docker |
| DB | AWS RDS PostgreSQL | Docker `pgvector/pgvector:0.8.2-pg16` (볼륨 `postgres_data`) |
| 파일 저장 | AWS S3 | **MinIO**(S3 호환, 볼륨 `minio_data`) |
| AI 서버 | 학교 AI07 GPU(SSH 터널) | Compose 안 Ollama **또는** `.env` 로 지정한 어떤 AI 서버(내 PC·GPU PC·LAN 서버) |
| HTTPS | 공인 인증서 | 설치 때 만드는 **사설 CA**(`ops/portable/tls/`) |
| Android 앱 | 운영 APK(`kr.co.studybridge.app`) | Portable APK(`kr.co.studybridge.app.portable`, 서버별 재빌드) |
| 그룹 화상(OpenVidu/TURN) | 운영 EC2 coturn | 기본 꺼짐. Linux + 공인 IP 서버에서만(`--media`) |
| 비밀번호 찾기 메일 | Gmail SMTP | `.env` 에 SMTP 를 넣어야 동작 |

### AWS 운영 버전의 구성
아래 그림은 Cisco Packet Tracer 로 그린 **AWS 운영 환경**의 네트워크 구성도입니다. Local 버전이 "무엇을 대신하는지" 이해하려면 먼저 이 구조를 보는 것이 좋습니다.

![StudyBridge AWS 운영 네트워크 구성도: 웹·앱 사용자, EC2(Nginx·React·Spring Boot·Redis·OpenVidu), RDS·S3, 역방향 SSH 터널로 연결되는 학교 AI07 GPU 서버, 장애 시 보조 FastAPI·OpenAI](docs/images/aws-production-network-topology.svg)

모바일에서는 이미지를 누르면 원본 크기로 볼 수 있습니다.

**요청 흐름**
1. 사용자(웹·앱)가 HTTPS 로 `studybridge.co.kr` 에 접속합니다.
2. EC2 의 Nginx 가 React 화면을 내려 주고, `/api` 요청은 Spring Boot API 로 넘깁니다.
3. Spring Boot 는 RDS(pgvector)에서 데이터를 읽고 쓰고, Redis 로 세션·캐시를 관리하며, 파일은 S3 에 저장합니다.
4. 그룹스터디는 WebSocket(STOMP)으로 채팅·퀴즈를 주고받고, 화상은 OpenVidu 와 coturn(WebRTC)을 씁니다.
5. AI 요청은 Spring → EC2 `:18000` → Reverse SSH 터널 → AI07 순서로 전달됩니다. 학교 NAT 가 inbound 를 막기 때문에, AI07 이 **먼저 바깥(EC2)으로 연결을 열어 두는** 방식입니다.
6. AI07 은 pgvector RAG 로 관련 자료를 찾은 뒤 Ollama `qwen3:14b` 로 답변을 생성합니다.
7. AI07 에 장애가 나면 Secondary FastAPI(EC2 `:8000`)나 OpenAI 로 대체(fallback)합니다.

**Local 버전에서는 이 구성이 이렇게 바뀝니다**

| 운영(그림) | Local(`local-main`) |
|---|---|
| EC2 Nginx + React + Spring Boot | 한 PC 의 Docker 컨테이너 `tls-proxy` + `frontend` + `spring` |
| RDS PostgreSQL + pgvector | 컨테이너 `postgres`(pgvector 0.8.2) |
| Redis / S3 | 컨테이너 `redis` / **MinIO**(S3 호환) |
| AI07 + Reverse SSH 터널(:18000) | 터널 없이 Docker 네트워크로 바로 `fastapi-primary` → `ollama` 연결. 또는 `.env` 의 `OLLAMA_BASE_URL` 로 LAN 의 GPU PC 를 직접 지정([15장](#15-ai-서버-url-변경)) |
| OpenVidu + coturn | 기본 꺼짐(Windows 는 BLOCKED, Linux + 공인 IP 에서만 `--media`) |
| 공인 도메인 인증서 | 설치 때 만드는 사설 CA |
Local 구성 전체 그림은 [20장](#20-로컬-시스템-아키텍처)에 있습니다.

이 브랜치에서 하는 어떤 작업도 AWS 운영 환경(EC2·RDS·S3·AI07)에 접속하거나 변경하지 않습니다. install/restore 스크립트는 운영 서버에서 실행되면 스스로 거부합니다(`refuse_on_production`).

### 브랜치 안내

| 브랜치 | 역할 |
|---|---|
| `local-main` | 로컬 Docker 독립 실행 환경 · 인수인계 (이 브랜치) |
| `main` | 전체 통합 프로젝트 · AWS 운영 버전 (기본 브랜치) |
| `frontend` · `backend` · `fastapi` · `android-main` | 기술 스택별 개발 브랜치 |

`local-main` 은 `main` 과 이력을 공유하지 않는 독립 브랜치로, 검증된 최종 소스 트리만 담고 있습니다([ADR-0005](docs/adr/0005-local-main-baseline.md), [ADR-0006](docs/adr/0006-local-main-orphan-history.md)). 그래서 두 브랜치 사이에는 merge 나 PR 을 하지 않고, 필요한 수정은 파일 단위로 옮깁니다. 이 브랜치에는 AWS 배포 워크플로가 없으므로 운영 서버에 배포되지 않습니다.

## 3. Quick Start
필요한 것: **Windows 10/11 + Docker Desktop**(또는 Linux + Docker Engine), **Git**, 디스크 20GB 이상, 메모리 16GB 권장.
아래 명령은 PowerShell 에서 **한 줄씩** 실행합니다. Windows 의 `.sh` 스크립트는 Git 설치 시 함께 깔리는 **Git Bash** 에서 실행합니다.

```powershell
# 1) 소스 받기 (아무 폴더에서)
git clone -b local-main --single-branch https://github.com/kim-119/studyBridge.git
cd studyBridge

# 2) 배포 도구 폴더로 이동
cd ops\portable

# 3) 이 PC 에서만 쓰는 HTTPS 주소 127.0.0.1 로 설치 (소스에서 이미지 빌드 — 처음은 10~30분)
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\install.ps1 -Mode standalone -LocalDb -Build -PublicHost 127.0.0.1 -HttpsBind 127.0.0.1
```

Linux 또는 Git Bash 라면 3)을 다음 명령으로 대신합니다.
```bash
scripts/install.sh --mode standalone --localdb --build --public-host 127.0.0.1 --https-bind 127.0.0.1
```

**정상 판정**: 마지막에 `헬스체크 통과` 가 나오고, 다음 주소가 열리면 성공입니다.

| 주소 | 용도 |
|---|---|
| `http://127.0.0.1:8088/` | 웹(이 PC 전용, HTTP) |
| `https://127.0.0.1:8443/` | 웹·Android 공용 HTTPS. 처음엔 브라우저가 경고를 띄웁니다 → [19장](#19-인증서-생성-및-설치)의 CA 설치 |

* **관리자 계정**은 `admin@studybridge.com`, 비밀번호는 `ops/portable/.env` 의 `ADMIN_INITIAL_PASSWORD` 값입니다(설치 때 랜덤 생성). 로그인 후 꼭 바꾸세요.
* 이때 `모델 없음 qwen3:14b` 경고가 나오는 것은 **정상**입니다. AI 답변이 필요하면 [14장](#14-ollama-및-ai-모델-설치)에서 모델을 설치하거나, [15장](#15-ai-서버-url-변경)처럼 다른 AI 서버를 연결합니다.
* `포트 8088 … 사용 중` 이 나오면 `ops/portable/.env` 의 `SB_HTTP_PORT`·`SB_HTTPS_PORT` 를 비어 있는 포트(예: 18088·18443)로 바꾸고 3)을 다시 실행합니다. install 은 여러 번 실행해도 데이터가 지워지지 않습니다.

---

## 4. 최소 및 권장 하드웨어

| 구분 | 최소(AI 모델 없이 / 외부 AI 서버 사용) | 권장(이 PC 에서 AI 모델까지 실행) |
|---|---|---|
| CPU | 4코어 | 8코어 이상 |
| 메모리 | 8GB(Docker 에 6GB) | 32GB 이상 |
| 디스크 | 20GB 여유(설치 스크립트가 검사) | 60GB 이상(모델 약 12.6GB 포함) |
| GPU | 필요 없음 | NVIDIA VRAM 16GB 이상(qwen3:14b) |
| OS | Windows 10/11(WSL2) 또는 Ubuntu 22.04+ | 같음 |

## 5. 필수 소프트웨어

| 소프트웨어 | 용도 | 필요한 경우 |
|---|---|---|
| Docker Desktop(Windows, WSL2) 또는 Docker Engine 24+ · Compose v2(Linux) | 전체 서비스 실행 | 항상 |
| Git (Windows 는 Git Bash 포함) | 저장소 받기, `.sh` 스크립트 실행 | 항상 |
| PowerShell 7 | Windows 설치 스크립트(`install.ps1`) | Windows |
| Python 3.8+ | 설치 후 점검 스크립트(`portable_api_check.py`) | 점검 시 |
| Android Studio(JDK 21 내장) · Android SDK · Node.js 20 | APK 개별 빌드 | Android 앱 사용 시 |
| NVIDIA 드라이버 · NVIDIA Container Toolkit | GPU 로 AI 모델 실행 | GPU 사용 시 |

## 6. Windows 설치
1. [8장](#8-git-clone) Git, [9장](#9-docker-설치) Docker Desktop 을 설치합니다.
2. PowerShell 을 열고 Quick Start 의 1)~3)을 실행합니다.
3. **LAN 의 스마트폰·다른 PC 에서도 접속하려면** 서버 LAN IP 로 설치합니다.
   ```powershell
   ipconfig        # "IPv4 주소" 확인 → 예: 192.168.0.10
   .\scripts\install.ps1 -Mode standalone -LocalDb -Build -PublicHost 192.168.0.10 -HttpsBind 192.168.0.10
   ```
4. Windows 방화벽에서 8443 포트 인바운드를 허용합니다. 스크립트는 방화벽을 바꾸지 않으므로 **관리자 PowerShell** 에서 직접 실행합니다.
   ```powershell
   New-NetFirewallRule -DisplayName "StudyBridge HTTPS 8443" -Direction Inbound -Protocol TCP -LocalPort 8443 -Action Allow -Profile Private
   ```
* 그룹 화상(coturn)은 Docker Desktop 에서 동작하지 않습니다(BLOCKED, [23장](#23-실행-및-설치-필수-조건)).

## 7. Linux 설치
```bash
# Ubuntu 22.04/24.04 예시 — Docker Engine + Compose v2
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER && newgrp docker
docker compose version            # v2.x 가 나오면 정상

git clone -b local-main --single-branch https://github.com/kim-119/studyBridge.git
cd studyBridge/ops/portable
ip -4 addr | grep inet             # 서버 LAN IP 확인 (예: 192.168.0.10)
scripts/install.sh --mode standalone --localdb --build --public-host 192.168.0.10 --https-bind 192.168.0.10
sudo ufw allow 8443/tcp            # ufw 사용 시(스크립트는 방화벽을 바꾸지 않음)
```
NVIDIA GPU 서버는 NVIDIA Container Toolkit 을 설치한 뒤 `--gpu` 를 붙입니다(`docker run --rm --gpus all ubuntu nvidia-smi` 로 먼저 확인). GPU 오버레이는 이번 검증에서 실행하지 않았습니다(NOT TESTED).

## 8. Git Clone
* Windows: <https://git-scm.com/download/win> 에서 설치합니다. 설치 옵션은 기본값으로 두면 Git Bash 도 함께 깔립니다. 설치 후 `git --version` 으로 확인합니다.
* Linux: `sudo apt-get install -y git`
* 줄바꿈: 이 저장소는 `.gitattributes` 로 셸 스크립트를 LF 로 고정합니다. clone 한 뒤 다른 브랜치에서 파일을 복사해 오지 마세요(CRLF 가 섞이면 컨테이너 스크립트가 실패합니다).
```powershell
git clone -b local-main --single-branch https://github.com/kim-119/studyBridge.git
cd studyBridge
git log -1 --oneline       # 최신 커밋이 보이면 정상
```

## 9. Docker 설치
* Windows: Docker Desktop(<https://www.docker.com/products/docker-desktop/>)을 설치하고 **WSL2 백엔드**를 선택합니다. 설치 후 Docker Desktop 을 실행해 둡니다.
* 확인 명령(PowerShell): `docker version`, `docker compose version`. Server 버전과 Compose v2 가 나와야 합니다.
* Docker Desktop → Settings → Resources 에서 메모리를 6GB 이상으로 둡니다.
* Docker Hub 로그인은 **필요 없습니다.** 소스 빌드(`-Build`)에 쓰는 기반 이미지(eclipse-temurin, node, python, nginx, pgvector, redis, ollama, Chainguard MinIO)는 모두 익명으로 받을 수 있습니다(2026-12-02 확인).

## 10. 환경변수 설정
실제 설정 파일은 **`ops/portable/.env`** 입니다. 처음 install 할 때 `ops/portable/.env.example` 을 복사해 만들고, JWT·DB·MinIO·관리자 비밀번호 같은 비밀은 **랜덤으로 새로 생성**합니다. `.env` 는 Git 에 올라가지 않습니다(.gitignore).
값을 바꾼 뒤에는 `scripts/start.sh`(Windows: `.\scripts\start.ps1`)를 실행하면 반영됩니다.

| 분류 | 변수(실제 코드가 읽는 이름) | 기본/설명 |
|---|---|---|
| DB | `DB_HOST` `DB_PORT` `DB_NAME` `DB_USER` `DB_PASSWORD` `AI_DATABASE_URL` | `postgres` / 5432 / `postgres` / `capstone` / 랜덤 |
| Redis | (Compose 가 `redis:6379` 로 고정 주입) | 외부 Redis 는 지원 범위 밖 |
| 인증 | `JWT_SECRET`, `AI_SERVER_API_KEY` | 랜덤 생성 |
| AI 서버 | `OLLAMA_BASE_URL`, `VISION_OLLAMA_BASE_URL`, `SB_HOST_AI` | 비우면 Compose 안 `ollama`·`ollama-vision` 사용([15장](#15-ai-서버-url-변경)) |
| 모델 | `OLLAMA_MODEL`, `VISION_MODEL`, `EMBEDDING_MODEL_NAME` | `qwen3:14b`, `qwen3-vl:4b-instruct`, `intfloat/multilingual-e5-base` |
| 외부 LLM(선택) | `OPENAI_API_KEY`, `TAVILY_API_KEY` | 비어 있으면 해당 2·3차 에이전트·웹 근거 기능 꺼짐 |
| 주소·포트 | `SB_PUBLIC_HOST`, `SB_HTTPS_PORT`, `SB_HTTPS_BIND`, `SB_HTTP_PORT`, `SB_HTTP_BIND` | 웹·Android·파일 URL 공통 주소 |
| 파일 저장(S3 호환) | `SB_MINIO`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_S3_BUCKET`, `AWS_REGION`, `MINIO_ROOT_USER`, `MINIO_ROOT_PASSWORD` | MinIO 모드에서 `AWS_*` 는 **MinIO 앱 계정**입니다 |
| 메일(선택) | `SMTP_HOST` `SMTP_PORT` `SMTP_USERNAME` `SMTP_PASSWORD` `SMTP_FROM` | 비어 있으면 비밀번호 찾기만 503 |
| 화상(선택) | `OPENVIDU_SECRET` `OPENVIDU_PUBLICURL` `TURN_*`, 프론트·APK 빌드 시 `VITE_TURN_HOST`(형식 `호스트:포트`, 예 `192.168.0.10:3478`) `VITE_TURN_USERNAME` `VITE_TURN_CREDENTIAL` — 웹·Android 공통, 셋 다 있을 때만 TURN. Portable `-Build` 이미지에는 전달되지 않아 STUN 만 씀 | Linux + 공인 IP 전용 |
| 인증서 | `SB_TLS`(1=HTTPS 진입점) | 인증서 파일은 `ops/portable/tls/` |
| 관리자 | `ADMIN_EMAIL`, `ADMIN_INITIAL_PASSWORD` | 최초 1회 생성 |
| 이미지 | `SB_REGISTRY_NAMESPACE`, `SB_*_TAG` | `-Build` 를 쓰면 자동으로 `studybridge-local/*:local` 이 됩니다 |
| Compose | `COMPOSE_PROJECT_NAME`(선택) | 같은 PC 에서 두 벌을 띄울 때 프로젝트 이름을 다르게 합니다 |

루트의 `.env.example` 은 `main`(AWS)용 `docker-compose.yml` 의 양식입니다. Local 설치에는 쓰지 않습니다.

## 11. Docker Compose 실행
스크립트는 상황에 맞는 Compose 파일을 골라 줍니다. 직접 실행하려면 아래 조합을 씁니다(`ops/portable` 에서 실행).
```bash
docker compose --project-directory . --env-file .env \
  -f compose.yaml -f compose.standalone.yaml -f compose.localdb.yaml -f compose.minio.yaml -f compose.tls.yaml \
  config -q && echo "config OK"
```

| 파일 | 역할 |
|---|---|
| `compose.yaml` | frontend · spring · redis (+ profile media) |
| `compose.standalone.yaml` | fastapi · ollama · ollama-vision |
| `compose.localdb.yaml` | PostgreSQL 16 + pgvector (RDS 대체) |
| `compose.minio.yaml` | MinIO + 버킷 초기화 (S3 대체) |
| `compose.tls.yaml` | HTTPS 진입점 tls-proxy |
| `compose.gpu.yaml` | NVIDIA GPU (`--gpu`) |
| `compose.host-ai.yaml` | 호스트 PC 의 Ollama 사용(`SB_HOST_AI=1`) |
| `compose.offline.yaml` | 인터넷 없는 PC 에서 tar 이미지로 설치(`--offline`) |

* 헬스체크와 시작 순서: postgres·redis·minio 가 `healthy` 가 된 뒤 spring·fastapi 가 시작되고, 그 뒤에 frontend·tls-proxy 가 뜹니다(`depends_on: condition: service_healthy`).
* 로그 보기: `docker compose -p studybridge-portable logs -f spring` (서비스 이름은 fastapi-primary, postgres 등으로 바꿔서)
* **오프라인 설치**: 인터넷 없는 PC 는 학교 내부로 전달된 인수인계 패키지의 `images/*.tar` 로 설치합니다(`--offline <패키지>/images`). tar 파일은 크기(8.5GB)와 보안 문제로 GitHub 에 올리지 않습니다.
* 이미지 대신 다른 설치 방식이 필요하면 `ops/studybridge/`(단일 Compose 통합 패키지, Private 이미지 또는 tar 필요)를 봅니다: [ops/studybridge/README.md](ops/studybridge/README.md).

## 12. PostgreSQL 초기화 및 복원
PostgreSQL 을 따로 설치할 필요는 없습니다. `--localdb` 로 설치하면 `pgvector/pgvector:0.8.2-pg16` 컨테이너와 볼륨 `studybridge-portable_postgres_data` 가 생깁니다.

`scripts/restore.sh db <덤프>` 가 하는 일:
1. `.env` 가 로컬 DB 모드(`SB_LOCALDB=1`, `DB_HOST=postgres`)인지 확인합니다. RDS 같은 외부 DB 로는 복원하지 않습니다.
2. 대상 DB 를 확인합니다. 관리자 1명만 있는 **새 설치 DB** 면 spring·fastapi 를 멈추고 스키마를 비웁니다. 사용자 데이터가 하나라도 있으면 **중단**합니다.
3. `pg_restore --single-transaction` 으로 복원합니다. 실패하면 전체가 되돌려집니다.
4. `start.sh` 로 서비스를 다시 시작합니다. 관리자가 없으면 Spring 이 `.env` 의 `ADMIN_EMAIL`·`ADMIN_INITIAL_PASSWORD` 로 만듭니다.

덤프를 받았다면 복원 전에 `sha256sum -c SHA256SUMS` 로 무결성을 먼저 확인하세요.

| 작업 | 명령(`ops/portable` 에서) |
|---|---|
| psql 접속 | `docker compose -p studybridge-portable exec postgres psql -U capstone -d postgres` |
| pgvector 확인 | `select extversion from pg_extension where extname='vector';` → `0.8.2` |
| 테이블 개수 | `select table_schema, count(*) from information_schema.tables where table_schema in ('public','ai','rag') and table_type='BASE TABLE' group by 1;` |
| 덤프 형식 확인 | `pg_restore -l <파일> \| head` (Format: CUSTOM 이면 `pg_restore`, 평문 SQL 이면 `psql -f`) |
| 덤프 복원 | `scripts/restore.sh db <덤프파일>` — **데이터 없는 새 설치 로컬 DB 에만** 씁니다(데이터가 있으면 거부). RDS 로의 복원은 스크립트가 거부합니다 |
| 합성 샘플 데이터 | [Release `local-v1.0.1`](https://github.com/kim-119/studyBridge/releases/tag/local-v1.0.1) 의 `studybridge-sample-synthetic.dump`(테스트 계정 @portable.test 14개, 토큰·관리자 행 제거) — 아래 13.1 |
| 표준 스키마 SQL | `ops/studybridge/database/init/*.sql` (DDL 54테이블·DCL·Seed, 데이터 없음) |

### 합성 샘플 덤프 받기 · 복원
```bash
cd ops/portable
curl -LO https://github.com/kim-119/studyBridge/releases/download/local-v1.0.1/studybridge-sample-synthetic.dump
curl -LO https://github.com/kim-119/studyBridge/releases/download/local-v1.0.1/SHA256SUMS
sha256sum -c SHA256SUMS --ignore-missing          # studybridge-sample-synthetic.dump: OK
scripts/restore.sh db studybridge-sample-synthetic.dump   # 새로 설치한(빈) DB 에만
```
PowerShell 에서는 `curl.exe -LO …` 를 쓰고, 체크섬은 `Get-FileHash .\studybridge-sample-synthetic.dump -Algorithm SHA256` 으로 `SHA256SUMS` 와 비교합니다.
`restore.sh db` 는 **새로 설치해 데이터가 없는 DB**(관리자 1명만 있는 상태)를 알아보고, 앱을 멈춘 뒤 스키마를 비우고 복원한 다음 다시 시작합니다. 사용자 데이터가 하나라도 있는 DB 는 덮어쓰지 않고 거부합니다(2026-12-02 실측: 정상 복원 PASS, 데이터 있는 DB 거부 PASS).
덤프에는 관리자 행이 없습니다. 복원 후 Spring 이 다시 시작될 때 `.env` 의 `ADMIN_EMAIL`·`ADMIN_INITIAL_PASSWORD` 로 관리자를 만듭니다(실측: 로그인 200). 시연 계정(@portable.test)의 비밀번호는 공개하지 않으며, 관리자 화면에서 재설정해 씁니다.

**스키마 기준 수치와 차이**(2026-12-02 빈 볼륨에서 실측. 자세한 내용은 [docs/handover/DEPLOYMENT_VALIDATION.md](docs/handover/DEPLOYMENT_VALIDATION.md))

| 출처 | 스키마 | 테이블 | 컬럼 |
|---|---|---|---|
| 기존 ERD 명세서(운영 RDS 2026-11-17) | 3 | 55 | 595 |
| `ops/studybridge/database/init` 적용 DB | 3 | **54** | **576** |
| portable 스택(Spring JPA 가 생성) | 2(public, rag) | **46** | — |

* 55→54: 운영 장애 때 만든 백업 사본 테이블 `materials_backup_planner_pollution_20260623` 을 제외했기 때문입니다(컬럼 19개 차이와 정확히 일치).
* 54→46: portable 스택은 Spring 이 쓰는 테이블만 만듭니다. `ai.*` 6개, `rag.rag_query_log`, `socratic_review_sessions` 는 생기지 않으며, 이 테이블을 쓰는 FastAPI 학습 데이터 수집 기능은 동작하지 않을 수 있습니다([23장](#23-실행-및-설치-필수-조건)).
* **테이블은 있는데 행이 0~1개인 경우**: 새 설치 DB 에는 관리자 1명만 있는 것이 정상입니다(Seed 없음). 데이터가 필요하면 샘플 덤프나 백업을 복원합니다. 복원했는데도 0행이면 ① 덤프를 `pg_restore -l` 로 열어 `TABLE DATA` 항목이 있는지 ② 다른 DB 이름으로 복원하지 않았는지(`DB_NAME`) ③ spring 이 먼저 떠서 빈 테이블을 만든 것은 아닌지(restore 는 spring 을 멈춘 뒤 실행) 확인합니다.

### 백업과 복원
```bash
scripts/backup.sh db                       # backups/<UTC시각>/db-postgres.dump (pg_dump -Fc) + SHA256SUMS
scripts/backup.sh storage                  # backups/<UTC시각>/storage/<버킷>/ (MinIO 파일)
scripts/backup.sh config                   # .env 등 설정(권한 600, 외부 반출 금지)
scripts/restore.sh verify-backup backups/<시각>     # SHA-256 검증만
# 새 서버(비어 있는 DB·버킷)에 복원
scripts/restore.sh db backups/<시각>/db-postgres.dump
scripts/restore.sh storage backups/<시각>
scripts/minio/check-db-keys.sh             # DB 가 가리키는 파일이 MinIO 에 모두 있는지
```
2026-12-02 실측: `backup.sh db`·`storage`·`verify-backup` 이 PASS 했고, 백업 덤프를 새 DB 에 복원했을 때 테이블 12개의 행 수가 원본과 일치했습니다.
`restore.sh db` 는 **데이터가 없는 새 설치 DB** 에만 복원합니다(관리자 1명뿐인 상태는 허용). 이미 데이터가 있는 DB 에 복원하려고 기존 볼륨을 지우는 일은 하지 마세요. 새 서버에 설치한 뒤 복원하는 것이 원칙입니다.
`backups/` 는 Git 에 올라가지 않습니다. 실사용자 데이터가 든 백업은 외부에 공유하지 마세요.

## 13. AI 서버 구성
AI 서버는 FastAPI(`fastapi-primary`)와 Ollama 로 이루어집니다. 기본 설치에 이미 들어 있으며, 따로 할 일은 **모델 설치**(14장) 뿐입니다.
* FastAPI 소스는 `fastapi/`, 이미지 정의는 `ops/portable/docker/fastapi.Dockerfile`, 의존성 고정은 `ops/portable/fastapi/requirements.lock`(CPU torch) 입니다.
* 상태 확인: `scripts/verify.sh deps` (Redis·PostgreSQL/pgvector·Ollama·임베딩 캐시·API 키를 FastAPI 컨테이너 안에서 점검)

## 14. Ollama 및 AI 모델 설치
모델 가중치(qwen3:14b 9.28GB, qwen3-vl:4b-instruct 3.34GB)는 저장소에 들어 있지 않습니다.
```bash
scripts/restore.sh models --pull     # 공식 Ollama 레지스트리에서 받기(인터넷 필요)
scripts/verify.sh models             # digest 가 MODEL_MANIFEST.json 과 같으면 OK
```
Windows 에서는 `.\scripts\restore-models.ps1` 을 씁니다. 오프라인 백업 복원은 [ops/portable/MODEL_RESTORE.md](ops/portable/MODEL_RESTORE.md) 를 봅니다.
GPU 가 없으면 CPU 로 추론하므로 매우 느립니다. 이때는 16장처럼 GPU PC 를 AI 서버로 쓰는 것을 권장합니다.

## 15. AI 서버 URL 변경
FastAPI 가 사용할 Ollama 주소는 `ops/portable/.env` 의 두 변수로 바꿉니다. 학교 AI07 주소는 코드에 고정되어 있지 않습니다.
```dotenv
# 비우면 같은 Compose 의 ollama / ollama-vision 컨테이너(기본)
OLLAMA_BASE_URL=http://192.168.0.20:11434          # 외부 GPU PC · LAN AI 서버
VISION_OLLAMA_BASE_URL=http://192.168.0.20:11434
SB_HOST_AI=0                                       # 이 PC 에 직접 설치한 Ollama 를 쓸 때만 1 + http://host.docker.internal:11434
```
```bash
scripts/start.sh                                   # 반영(Windows: .\scripts\start.ps1)
docker compose -p studybridge-portable exec fastapi-primary python -c "import os,urllib.request;u=os.environ['OLLAMA_BASE_URL'];print(u,urllib.request.urlopen(u+'/api/version',timeout=5).read())"
```
**정상 판정**: 바꾼 주소와 `{"version":"…"}` 가 출력되면 정상입니다. 2026-12-02 실측에서는 LAN IP 와 `host.docker.internal` 두 경로 모두 PASS 했습니다.

## 16. LAN 연결
GPU PC(AI 서버)에서 할 일은 다음과 같습니다.
1. Ollama 를 설치합니다(<https://ollama.com/download>).
2. **다른 PC 에서 접속할 수 있도록 바인딩합니다.** 기본값은 127.0.0.1 이라 외부에서 접속할 수 없습니다.
   * Windows: 시스템 환경변수 `OLLAMA_HOST=0.0.0.0:11434` 를 추가하고 Ollama 를 다시 시작합니다.
   * Linux(systemd): `sudo systemctl edit ollama` → `[Service]` 아래에 `Environment="OLLAMA_HOST=0.0.0.0:11434"` → `sudo systemctl restart ollama`
3. 모델을 받습니다: `ollama pull qwen3:14b` · `ollama pull qwen3-vl:4b-instruct`
4. 방화벽에서 11434 포트를 엽니다. **같은 LAN 안에서만** 허용하세요(Ollama 에는 인증이 없습니다).
   * Windows: `New-NetFirewallRule -DisplayName "Ollama 11434" -Direction Inbound -Protocol TCP -LocalPort 11434 -Action Allow -Profile Private`
   * Linux: `sudo ufw allow from 192.168.0.0/24 to any port 11434 proto tcp`
5. LAN IP 를 확인합니다(`ipconfig` / `ip -4 addr`).

StudyBridge 서버 PC 에서 할 일은 다음과 같습니다.
1. 접속을 확인합니다: `curl http://<GPU PC IP>:11434/api/version` (PowerShell: `curl.exe ...`)
2. `.env` 에 `OLLAMA_BASE_URL`·`VISION_OLLAMA_BASE_URL` 을 넣고 `scripts/start.sh` 를 실행합니다(15장).
3. 같은 Wi-Fi/LAN 인지 확인합니다. 학교망에서는 클라이언트 격리(AP isolation)로 PC 끼리 통신이 막혀 있을 수 있습니다.

**권장(보안 강화)**: Ollama 를 LAN 에 그대로 열지 말고, GPU PC 에 nginx 를 두어 **StudyBridge 서버 IP 하나만**, **추론에 필요한 API 만** 허용하세요.
템플릿은 [ops/portable/config/ai-lan-proxy/studybridge-ai-lan.conf.example](ops/portable/config/ai-lan-proxy/studybridge-ai-lan.conf.example) 입니다(텍스트 :21434 → Ollama 11434, 비전 :21435 → 11435). 이때 `.env` 는 `OLLAMA_BASE_URL=http://<GPU PC IP>:21434`, `VISION_OLLAMA_BASE_URL=http://<GPU PC IP>:21435` 로 둡니다.
2026-12-02 실측: 허용 IP 의 `/api/version`·`/api/tags` 는 200, `/api/pull`·`/` 는 403, 허용되지 않은 IP 는 403 이었습니다([evidence](docs/handover/evidence/lan-proxy-test.log)).

## 17. 웹 서비스 실행
* 이 PC: `http://127.0.0.1:8088/` 또는 `https://127.0.0.1:8443/`
* LAN 의 다른 PC: `https://<서버 LAN IP>:8443/` (`-PublicHost`·`-HttpsBind` 를 LAN IP 로 설치했을 때. 같은 주소여야 파일 다운로드 URL 이 맞습니다)
* 처음 접속하면 회원가입하거나 관리자 계정(Quick Start 참고)으로 로그인합니다.

## 18. Android APK 개별 빌드
**Local APK 는 서버마다 다시 빌드해야 합니다.** Portable APK 는 빌드할 때 ① 서버 주소(`apiBaseUrl`)와 ② 그 서버의 사설 CA 를 앱 안에 고정합니다(`android/app/build.gradle` 의 portable 빌드 타입, 2026-12-02 APK 분해로 확인). 앱 안에서 서버 주소를 바꾸는 기능은 없습니다. 따라서 미리 만든 APK 는 다른 사람의 서버에서 동작하지 않으며, GitHub Release 에도 APK 를 올리지 않았습니다.

| APK | 용도 | 구분 방법 |
|---|---|---|
| 운영 APK(`kr.co.studybridge.app`) | AWS 운영 서버 전용 | 운영 사이트 `/app` 에서 배포 |
| Portable APK(`kr.co.studybridge.app.portable`) | 내 서버 전용, 디버그 서명 | 이름 끝 `-portable`, 운영 앱과 나란히 설치 가능 |

설치(USB 디버깅을 켠 기기):
```bash
adb install -r ops/portable/dist/android/StudyBridge-portable-<커밋>.apk
```
또는 APK 파일을 폰으로 옮긴 뒤 "출처를 알 수 없는 앱 설치"를 허용하고 설치합니다.

### 소스 수정과 재빌드
* 소스 위치: `android/`(Capacitor 네이티브 프로젝트), 화면 코드는 `frontend/src/mobile/`(웹과 같은 React 프로젝트)
* 필요한 것: Android Studio(JDK 21 내장 `jbr`), Android SDK, Node.js 20
* 한 번에 재빌드(서버 주소·CA 를 `.env` 와 `tls/ca.crt` 에서 읽음):
  ```bash
  # Git Bash. ANDROID_HOME 과 JAVA_HOME 을 지정합니다.
  export ANDROID_HOME="$LOCALAPPDATA/Android/Sdk" JAVA_HOME="C:/Program Files/Android/Android Studio/jbr"
  cd ops/portable
  android/build-apk.sh --source ../.. --profile portable          # 실기기·LAN (https://SB_PUBLIC_HOST:SB_HTTPS_PORT)
  android/build-apk.sh --source ../.. --profile development       # 에뮬레이터(10.0.2.2 = 개발 PC)
  ```
  결과물은 `ops/portable/dist/android/StudyBridge-portable-<커밋>.apk` 와 `.build-info.json`(apiBaseUrl·CA 지문·SHA-256) 입니다.
  Windows 에서는 `.\scripts\rebuild-android.ps1` 도 쓸 수 있습니다.
* 내부적으로 하는 일: `npm ci` → 모바일 번들(`VITE_API_BASE_URL`) → `npx cap sync android` → `gradlew assemblePortable`
* 서버 주소가 바뀌면 `scripts/server-host.sh <새 IP>`(인증서 재발급) → APK 재빌드 → 재설치 순서로 진행합니다([ops/portable/RECOVERY.md](ops/portable/RECOVERY.md)).
* **HTTP(cleartext)**: Portable 빌드는 HTTPS 만 씁니다. 사설 CA 는 지정한 호스트에만 신뢰하도록 network security config 를 자동 생성합니다.
* **서명 키**: Portable 과 Development 는 디버그 서명입니다. 운영 릴리스 키(`key.properties`, keystore)는 저장소에 없고, 넣어서도 안 됩니다.
* 실제 스마트폰은 서버와 **같은 Wi-Fi** 에 있어야 하고, 서버를 LAN IP 로 설치해야 합니다(127.0.0.1 로 만든 APK 는 폰에서 동작하지 않습니다).

## 19. 인증서 생성 및 설치
* install 이 `ops/portable/tls/` 에 사설 CA(`ca.crt`, `ca.key`)와 서버 인증서를 만듭니다. SAN 에는 `SB_PUBLIC_HOST`, localhost, 127.0.0.1, 10.0.2.2 가 들어갑니다. 다시 실행해도 CA 는 재사용합니다(설치된 APK 의 신뢰가 깨지지 않게).
* 인증서만 다시 만들 때: `scripts/tls-init.sh` (Windows `.\scripts\tls-init.ps1`)
* 브라우저 경고 없애기(Windows): `ops/portable/tls/ca.crt` 를 더블클릭 → 인증서 설치 → 로컬 컴퓨터 → "신뢰할 수 있는 루트 인증 기관"
* `ca.key`·`server.key` 는 개인키입니다. Git·메신저로 보내지 마세요(.gitignore 처리됨).
* HTTP 로만 개발하려면 `--no-tls`(`-NoTls`)로 설치합니다. 이 경우 Android Portable APK 와 파일 presigned URL 은 쓸 수 없습니다.

## 20. 로컬 시스템 아키텍처
![StudyBridge 로컬 Docker 아키텍처: 브라우저·Android 가 HTTPS 8443 으로 tls-proxy 에 접속하고, frontend·Spring Boot·FastAPI·Ollama 와 MinIO·PostgreSQL(pgvector)·Redis 가 Docker 볼륨에 데이터를 저장하며, AI 는 선택적으로 LAN 의 GPU PC 를 사용하는 구조](docs/images/local-docker-architecture.svg)

모바일에서는 이미지를 누르면 원본 크기로 볼 수 있습니다.

고해상도 PNG: [docs/images/local-docker-architecture.png](docs/images/local-docker-architecture.png) (3840 px)

### 서비스별 포트와 네트워크
Compose 프로젝트 이름은 `studybridge-portable`, 내부 네트워크 이름은 `studybridge-portable_default` 입니다(2026-12-02 `docker compose config` 실측).

| 서비스 | 컨테이너 내부 포트 | 호스트에 공개 | 재시작 정책 |
|---|---|---|---|
| tls-proxy | 443 | `${SB_HTTPS_BIND}:${SB_HTTPS_PORT}` (기본 127.0.0.1:8443) | unless-stopped |
| frontend | 80 | `${SB_HTTP_BIND}:${SB_HTTP_PORT}` (기본 127.0.0.1:8088) | unless-stopped |
| spring | 8080 | 공개 안 함 | unless-stopped |
| fastapi-primary | 8000 | 공개 안 함 | unless-stopped |
| postgres | 5432 | 공개 안 함 | unless-stopped |
| redis | 6379 | 공개 안 함 | unless-stopped |
| minio | 9000 | 공개 안 함(tls-proxy 경유) | unless-stopped |
| minio-init | — | 1회 실행 후 종료 | no |
| ollama / ollama-vision | 11434 | 공개 안 함 | unless-stopped |


**`localhost` 가 가리키는 곳이 위치마다 다릅니다.** 가장 흔한 실수이니 꼭 구분하세요.

| 어디에서 | `localhost` / `127.0.0.1` 의 뜻 | 다른 서비스에 접속하는 법 |
|---|---|---|
| 컨테이너 안(예: fastapi) | **그 컨테이너 자신** | Docker 서비스 이름: `http://ollama:11434`, `postgres:5432` |
| 호스트 PC | 호스트 PC 자신 | 공개된 포트: `http://127.0.0.1:8088` |
| 컨테이너 → 호스트 PC 의 프로그램 | (사용 불가) | `http://host.docker.internal:<포트>` (Linux 는 `SB_HOST_AI=1` 필요) |
| Android 에뮬레이터 | 에뮬레이터 자신 | `10.0.2.2` = 개발 PC |
| 실제 스마트폰·다른 PC | 그 기기 자신 | 서버의 **LAN IP**(예: `192.168.0.10`) |

## 21. Android 요청 시퀀스
![Android 요청 시퀀스: 앱이 사설 CA 로 검증한 HTTPS 로 tls-proxy 와 frontend nginx 를 거쳐 Spring Boot 의 API·SSE·WebSocket 을 쓰고, 발급받은 presigned URL 로 tls-proxy 를 거쳐 MinIO 파일을 받는 순서](docs/images/android-request-sequence.svg)

모바일에서는 이미지를 누르면 원본 크기로 볼 수 있습니다.

| 단계 | 내용 |
|---|---|
| ① ② | 앱이 HTTPS 로 tls-proxy 에 접속하고, 빌드할 때 넣은 사설 CA 로 서버 인증서를 검증합니다. |
| ③ ④ | tls-proxy 가 요청을 frontend nginx 로 넘기고, nginx 가 `/api` · SSE · `/ws-group`(STOMP) 을 Spring Boot 로 전달합니다. |
| ⑤ | Spring Boot 가 JSON · SSE 스트림 · WebSocket 메시지로 응답합니다. |
| ⑥ | 파일을 받을 때는 먼저 API 로 presigned URL 을 받습니다. URL 은 `https://<서버>:8443/<버킷>/…` 형태입니다. |
| ⑦ ⑧ ⑨ | 앱이 그 URL 로 요청하면 tls-proxy 가 `/<버킷>/` 경로를 MinIO 로 넘기고, 파일이 응답으로 돌아옵니다. |

## 22. 검증 완료 기능
2026-12-02 깨끗한 GitHub clone 에서 실제로 실행해 통과(PASS)한 항목만 적었습니다. 근거와 로그: [docs/handover/DEPLOYMENT_VALIDATION.md](docs/handover/DEPLOYMENT_VALIDATION.md)

| 기능 | 설명 | 검증 결과 |
|---|---|---|
| Docker 설치 및 실행 | `install.ps1` · `install.sh` 로 소스 빌드 → 컨테이너 10개 healthy | PASS |
| 웹 서비스 | HTTPS(사설 CA 검증) · 웹 화면 · Android WebView 오리진 CORS | PASS |
| 사용자 인증 | 회원가입 · 로그인 · JWT 갱신 · 로그아웃 · 웹/앱 동시 로그인 | PASS |
| 자료보관함 | PDF 업로드 · 다운로드(MinIO) · presigned URL 서명 · 권한 · 삭제 · 프로필 사진 | PASS |
| 학습 기능 | 학습 플래너 · 플래너 PDF · 오답노트 목록 · 마인드맵 저장 · 게시판(첨부) · 학습 리포트 | PASS |
| 그룹스터디 | 그룹 생성 · 참여 · 채팅(STOMP over WSS) · 그룹 퀴즈 조회 | PASS |
| 학습메이트 스트리밍 경로 | SSE 응답 경로(모델 추론 없이 경로만 확인) | PASS |
| AI 서버 연결 | `OLLAMA_BASE_URL` 로 LAN 서버 · 호스트 Ollama 연결 전환 | PASS |
| PostgreSQL 초기화 · 복원 | 스키마 생성(pgvector) · 합성 덤프 복원 · 데이터 있는 DB 복원 거부 | PASS |
| 백업 · 재시작 | DB · 파일 백업과 무결성 확인 · 재시작 후 데이터 유지 | PASS |
| Android 빌드 | Portable APK 빌드 · 모바일 번들 빌드 · 모바일 단위 테스트 438/438 | PASS |

Android 빌드는 APK 생성까지를 뜻합니다. 실제 스마트폰 설치, AI 모델의 실제 답변 품질, 그룹 화상 연결은 이 표의 검증 범위에 들어 있지 않습니다.

## 23. 실행 및 설치 필수 조건

| 항목 | 조건 |
|---|---|
| AI 답변 · 퀴즈 · 요약 · 비전 | AI 모델(qwen3:14b, qwen3-vl:4b-instruct)을 설치하거나 다른 AI 서버를 연결해야 합니다. GPU 가 없으면 답변이 매우 느립니다([14장](#14-ollama-및-ai-모델-설치), [15장](#15-ai-서버-url-변경)). |
| Android 앱 | APK 는 서버 주소와 그 서버의 사설 CA 를 넣어 서버마다 개별 빌드합니다. 미리 만든 범용 APK 는 없습니다([18장](#18-android-apk-개별-빌드)). |
| 스마트폰 · 다른 PC 접속 | 서버를 LAN IP 로 설치하고 방화벽에서 8443 을 열어야 합니다. 폰은 같은 Wi-Fi 에 있어야 합니다([16장](#16-lan-연결)). |
| 서버 주소 변경 | `scripts/server-host.sh <새 IP>` 로 인증서를 다시 만든 뒤 APK 를 다시 빌드합니다. |
| DB 복원 | 데이터가 없는 새 설치 DB 에만 복원됩니다. 데이터가 있는 DB 는 덮어쓰지 않습니다([12장](#12-postgresql-초기화-및-복원)). |
| 인증서 | 브라우저 경고를 없애려면 `ops/portable/tls/ca.crt` 를 신뢰 저장소에 설치합니다([19장](#19-인증서-생성-및-설치)). |
| 관리자 계정 | 설치 때 만들어지는 `ADMIN_INITIAL_PASSWORD`(`ops/portable/.env`)로 처음 로그인한 뒤 비밀번호를 바꿉니다. |
| 그룹 화상 | Linux + 공인 IP 서버에서 `--media` 로 실행하고, 프론트 · APK 를 `VITE_TURN_HOST` · `VITE_TURN_USERNAME` · `VITE_TURN_CREDENTIAL` 로 빌드해야 합니다. Windows Docker Desktop 에서는 동작하지 않습니다. |
| 비밀번호 찾기 메일 | `.env` 의 `SMTP_*` 를 설정해야 합니다. |
| 2·3차 에이전트 · 웹 근거 | `OPENAI_API_KEY` · `TAVILY_API_KEY` 와 인터넷 연결이 필요합니다(선택). |

## 24. 유지보수
### 정상 동작 확인
```bash
cd ops/portable
scripts/healthcheck.sh                     # 컨테이너 health + Spring→FastAPI/MinIO/DB/Redis 연결
scripts/verify.sh deps                     # FastAPI 컨테이너 안 의존성
python -I tests/integration/portable_api_check.py --base https://127.0.0.1:8443 --ca tls/ca.crt --state state/api.json --phase full
```
**정상 판정**: `헬스체크 통과`, `deps` 가 모두 OK, API 검사가 `SUMMARY {"PASS": 25, "NOT TESTED": 3, "BLOCKED": 1}`(AI 모델 없는 Windows 기준)이면 정상입니다.
정적 계약 테스트(빌드 불필요): `scripts/verify.sh static` → 101개 통과.

### 장애 대응

| 증상 | 원인 | 해결 |
|---|---|---|
| `port is already allocated` / `포트 … 사용 중` | 다른 프로그램·다른 StudyBridge 스택이 같은 포트 사용 | `.env` 의 `SB_HTTP_PORT`·`SB_HTTPS_PORT` 변경 후 install/start 다시 실행 |
| `pull 실패 — private 저장소면 로그인` | `-Build` 없이 설치해 `kimdohyen/*` 백엔드 이미지를 받으려 함(공개 안 됨) | `-Build` 를 붙여 다시 실행 |
| 학습메이트 503 / 답변 없음 | 모델 미설치 또는 AI 서버 URL 오류 | `scripts/verify.sh deps`·`models`, 15·16장. `.\scripts\install.ps1 -Diagnose` |
| 브라우저 "안전하지 않음" | 사설 CA 미신뢰 | 19장 CA 설치 |
| Android "네트워크 오류" | APK 의 서버 주소/CA 가 지금 서버와 다름, 폰이 다른 Wi-Fi | build-info.json 의 `apiBaseUrl` 확인 → 18장 재빌드 |
| 파일 다운로드 실패(앱/다른 PC) | `SB_HTTPS_BIND=127.0.0.1` 이라 외부에서 접속 불가 | LAN IP 로 다시 install, 방화벽 허용 |
| 컨테이너 `unhealthy` | 시작 지연·설정 오류 | `docker compose -p studybridge-portable logs --tail 200 <서비스>`, `scripts/diagnose.sh` |
| 셸 스크립트 `\r: command not found` | CRLF 체크아웃 | 저장소를 새로 clone(.gitattributes 적용) |
| DB 초기화 실패 | 볼륨에 이전 다른 버전 데이터 | 볼륨을 지우지 말고 `scripts/backup.sh db` 를 먼저 실행한 뒤 [ops/portable/RECOVERY.md](ops/portable/RECOVERY.md) 를 따릅니다 |
자세한 복구 절차: [ops/portable/RECOVERY.md](ops/portable/RECOVERY.md), [docs/handover/KNOWN_LIMITATIONS.md](docs/handover/KNOWN_LIMITATIONS.md).

### 버전 업데이트
```bash
git pull                                   # local-main 최신화
cd ops/portable && scripts/install.sh --mode standalone --localdb --build --public-host <주소> --https-bind <주소>
```
install 은 멱등입니다. 기존 `.env` 비밀·DB·파일·모델 볼륨은 그대로 두고 이미지만 새로 빌드해 교체합니다. 업데이트 전에 `scripts/backup.sh db` 와 `scripts/backup.sh storage` 를 먼저 실행하세요.

## 25. 종료 및 재시작

| 작업 | Linux/Git Bash | Windows PowerShell |
|---|---|---|
| 시작/설정 반영 | `scripts/start.sh` | `.\scripts\start.ps1` |
| 중지(데이터 유지) | `scripts/stop.sh` | `.\scripts\stop.ps1` |
| 재시작 | `scripts/restart.sh` | `.\scripts\restart.ps1` |
2026-12-02 실측에서 stop → start 후 회원·파일·플래너 PDF·프로필 사진·채팅·게시글·마인드맵이 모두 유지됐습니다(R01~R05 PASS).
주의: `docker compose down -v`, `docker volume prune` 은 **DB·파일을 영구 삭제**합니다. 이 저장소의 스크립트는 이 명령을 쓰지 않습니다(정적 테스트로 강제).

## 26. 기술문서

| 문서 | 내용 |
|---|---|
| [ops/portable/INSTALL_MANUAL_NOTES.md](ops/portable/INSTALL_MANUAL_NOTES.md) | 설치 매뉴얼 자료 |
| [ops/portable/USER_MANUAL_NOTES.md](ops/portable/USER_MANUAL_NOTES.md) | 사용 설명서 자료 |
| [ops/portable/ANDROID_INTEGRATION.md](ops/portable/ANDROID_INTEGRATION.md) | Android 연동 상세 |
| [ops/portable/ARCHITECTURE.md](ops/portable/ARCHITECTURE.md) · [ops/portable/AWS_DEPENDENCIES.md](ops/portable/AWS_DEPENDENCIES.md) | 구조·AWS 의존성 |
| [ops/studybridge/docs/DATABASE.md](ops/studybridge/docs/DATABASE.md) | DB 구조·DDL/DML/DCL |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) · [docs/ai-contracts/](docs/ai-contracts/) | 전체 아키텍처·AI API 계약 |
| [docs/handover/](docs/handover/) | 최종 인수인계 보고서 · 설치 검증 결과 · 제약사항 |
| [GitHub Release `local-v1.0.1`](https://github.com/kim-119/studyBridge/releases/tag/local-v1.0.1) | 합성 샘플 DB 덤프·설정 템플릿·SHA256SUMS |
| [docs/adr/](docs/adr/) · [ops/studybridge/docs/adr/](ops/studybridge/docs/adr/) | 아키텍처 결정 기록 |

설치·사용 매뉴얼 PDF, 소스코드 설명서(hwpx), ERD 원본, 홍보 영상 같은 대용량·제출용 산출물은 학교 내부 인수인계 자료로만 전달합니다.

## 27. 프로젝트 디렉터리
기존 빌드 경로(Gradle·Vite·Capacitor·FastAPI)를 깨지 않도록 원래 구조를 유지합니다.
```text
studyBridge/  (local-main)
├── frontend/            React 18 + Vite (웹 + 모바일 화면, Capacitor 번들)
├── backend/             Spring Boot 3.2 (Gradle)
├── fastapi/             AI 서버 FastAPI (멀티에이전트·RAG·비전)
├── android/             Capacitor Android 프로젝트 (portable 빌드 타입 포함)
├── ops/
│   ├── portable/        Local 설치 도구: compose*.yaml · scripts/(install·start·stop·backup·restore·verify) · docker/ · tls/ · android/ · tests/
│   ├── studybridge/     단일 Compose 통합 패키지 + database/init(DDL·DCL·Seed) · patches · docs/adr
│   ├── nginx/, systemd/, … (main 의 운영용 파일, Local 에서는 사용 안 함)
├── docs/
│   ├── handover/        최종 보고·브랜치 감사·검증·보안·제약·릴리스
│   ├── adr/             ADR-0005(local-main 기반)
│   └── ARCHITECTURE.md, DEPLOYMENT.md, SETUP.md, ai-contracts/ …
├── scripts/             CI·운영 보조 스크립트(main 계열)
├── .github/workflows/   CI(ci.yml·android-ci.yml — local-main 에서는 트리거되지 않음, AWS 배포 워크플로는 제거)
├── docker-compose.yml   main(AWS) 개발용 compose — Local 설치에는 ops/portable 사용
└── README.md
```

## 28. 개발팀

| 이름 | 주요 담당 영역 |
|---|---|
| 김도현 | AI 서버(FastAPI)·멀티에이전트, CI/CD·배포, 그룹스터디 화상(OpenVidu), 브랜치 관리 |
| 김재현 | 백엔드(Spring), 인증, 자료보관함, 인프라, AI 연동 |
| 강영준 | 프론트엔드, 자료보관함·관리자 화면 |
| 장재홍 | 프론트엔드, 멀티에이전트·그룹스터디·타이머 화면 |
| 고병준 | 백엔드, 관리자·신고·문의, 그룹스터디·타이머 |

**지도교수**: 김기종 교수 · **PM교수**: 김동신 교수

**라이선스**: 저장소에 별도 LICENSE 파일이 없습니다(2026-12-02 확인). 라이선스는 팀과 학교가 정해야 할 사항이라 임의로 추가하지 않았습니다. 제3자 구성요소의 라이선스는 [ops/portable/licenses/](ops/portable/licenses/) 에 있습니다.
