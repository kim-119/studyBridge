<div align="center">

<img src="frontend/public/studybridge-main-logo.png" alt="StudyBridge" width="320" />

# StudyBridge (스터디브릿지) — Local 버전 (`local-main`)

**AI 기반 통합 학습 플랫폼 · AWS 없이 내 PC/학교 서버에서 실행하는 인수인계 브랜치**

2026학년도 캡스톤디자인 「별이다섯개」 | Web + Android | 이 브랜치: `local-main`

</div>

> **이 브랜치는 `local-main` 입니다.** AWS 운영 버전은 [`main`](https://github.com/kim-119/studyBridge/tree/main) 브랜치를 보세요.
> 이 문서의 모든 명령은 2026-12-02 깨끗한 clone 에서 실제로 실행해 확인했습니다. 결과와 로그는 [docs/handover/DEPLOYMENT_VALIDATION.md](docs/handover/DEPLOYMENT_VALIDATION.md) 에 있습니다.
> 실행해 보지 않은 기능은 "NOT TESTED", 이 환경에서 동작하지 않는 기능은 "BLOCKED" 로 적었습니다([28. 기능별 제약사항](#28-기능별-제약사항)).

---

## ⚡ Quick Start (처음 하는 사람용, 약 20~40분)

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
| `https://127.0.0.1:8443/` | 웹·Android 공용 HTTPS. 처음엔 브라우저가 경고를 띄웁니다 → [21장](#21-인증서-생성-및-https-설정)의 CA 설치 |

* **관리자 계정**은 `admin@studybridge.com`, 비밀번호는 `ops/portable/.env` 의 `ADMIN_INITIAL_PASSWORD` 값입니다(설치 때 랜덤 생성). 로그인 후 꼭 바꾸세요.
* 이때 `모델 없음 qwen3:14b` 경고가 나오는 것은 **정상**입니다. AI 답변이 필요하면 [15장](#15-ollama-및-ai-모델-설치)에서 모델을 설치하거나, [16장](#16-ai-서버-url-변경-방법)처럼 다른 AI 서버를 연결합니다.
* `포트 8088 … 사용 중` 이 나오면 `ops/portable/.env` 의 `SB_HTTP_PORT`·`SB_HTTPS_PORT` 를 비어 있는 포트(예: 18088·18443)로 바꾸고 3)을 다시 실행합니다. install 은 여러 번 실행해도 데이터가 지워지지 않습니다.

---

## 목차
1. [프로젝트 소개](#1-studybridge-프로젝트-소개) · 2. [AWS 운영 버전과 Local 버전의 차이](#2-aws-운영-버전과-local-버전의-차이) · 3. [브랜치 선택](#3-브랜치-선택-및-사용-방법) · 4. [전체 아키텍처](#4-전체-시스템-아키텍처) · 5. [포트·네트워크](#5-서비스별-포트-및-네트워크-구조)
6. [하드웨어 사양](#6-최소-및-권장-하드웨어-사양) · 7. [Windows 설치](#7-windows-설치-방법) · 8. [Linux 설치](#8-linux-설치-방법) · 9. [Git·Clone](#9-git-설치-및-저장소-clone) · 10. [Docker 설치](#10-docker-설치-방법)
11. [환경변수](#11-환경변수-설정-방법) · 12. [Docker Compose 실행](#12-docker-compose-실행-방법) · 13. [PostgreSQL·DB 복원](#13-postgresql-설치-및-db-복원) · 14. [AI 서버 설치](#14-ai-서버-설치-방법) · 15. [Ollama·모델](#15-ollama-및-ai-모델-설치)
16. [AI 서버 URL 변경](#16-ai-서버-url-변경-방법) · 17. [외부 GPU PC 연결](#17-로컬-pc와-외부-gpu-pc-연결-방법) · 18. [웹 접속](#18-웹-서비스-실행-및-접속) · 19. [Local APK](#19-local-apk-확보서버별-개별-빌드-및-설치) · 20. [Android 재빌드](#20-android-소스-수정-및-재빌드)
21. [인증서·HTTPS](#21-인증서-생성-및-https-설정) · 22. [정상 동작 확인](#22-서비스-정상-동작-확인) · 23. [Troubleshooting](#23-장애-대응-및-troubleshooting) · 24. [종료·재시작](#24-서비스-종료-및-재시작) · 25. [백업·복원](#25-db-백업-및-데이터-복원)
26. [버전 업데이트](#26-버전-업데이트-방법) · 27. [매뉴얼](#27-설치-매뉴얼-및-사용-설명서) · 28. [제약사항](#28-기능별-제약사항) · 29. [디렉터리 구조](#29-프로젝트-디렉터리-구조) · 30. [개발팀·라이선스](#30-개발팀-및-라이선스)

---

## 1. StudyBridge 프로젝트 소개
StudyBridge 는 **업로드한 학습 자료(PDF) 하나를 중심으로** 학습 흐름을 이어 주는 통합 학습 플랫폼입니다. 자료를 올리면 요약·퀴즈·오답노트·학습 플래너로 이어지고, 그룹스터디에서 함께 공부할 수 있습니다.

| 영역 | 기능 | Local 버전 동작 |
|---|---|---|
| 자료보관함 | PDF 업로드·다운로드·폴더·권한 | ✅ PASS (MinIO) |
| AI 학습메이트 | 교수 페르소나 멀티에이전트 Q&A, SSE 스트리밍 | SSE 경로 ✅ / AI 답변은 모델 설치 후(NOT TESTED) |
| 퀴즈·오답노트·요약 | PDF 기반 자동 생성 | 생성은 LLM 필요(NOT TESTED), 목록·저장 ✅ |
| 학습 플래너 | CRUD·PDF 내보내기 | ✅ PASS |
| 그룹스터디 | 그룹·채팅(STOMP/WSS)·퀴즈 조회 | ✅ PASS / 화상은 BLOCKED(Windows) |
| 게시판·리포트 | 게시글·첨부·댓글, 타이머 집계 | ✅ PASS |
| 회원 | 가입·로그인·JWT 회전·기기별 세션 | ✅ PASS |

구성: React 18(Vite) · Spring Boot 3.2(Java 21) · FastAPI(Python 3.12) · PostgreSQL 16 + pgvector 0.8.2 · Redis 7.4 · MinIO(S3 호환) · Ollama · Android(Capacitor 8).

## 2. AWS 운영 버전과 Local 버전의 차이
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

### 2.1 AWS 운영 버전(`main`)의 네트워크 구성도
아래 그림은 Cisco Packet Tracer 로 그린 **AWS 운영 환경**의 네트워크 구성도입니다. Local 버전이 "무엇을 대신하는지" 이해하려면 먼저 이 구조를 보는 것이 좋습니다.

![StudyBridge AWS 운영 네트워크 구성도 — 사용자(웹·앱), 인터넷, AWS VPC(EC2·RDS·Redis/S3·OpenVidu), 학교 NAT 뒤의 AI07 GPU 서버와 Reverse SSH 터널](docs/images/aws-production-network-topology.png)

**그림 읽는 법**
* 실선은 같은 네트워크(AWS VPC) 안의 연결입니다. **점선**은 인터넷이나 학교망을 거치는 연결입니다.
* 가운데의 가는 대각선은 **AWS 클라우드(오른쪽)** 와 **사용자·학교 네트워크(왼쪽)** 의 경계를 나타냅니다.
* 빨간 삼각형과 초록 삼각형은 Packet Tracer 의 링크 상태 표시입니다(빨강: 인터넷·WAN 구간, 초록: VPC 내부 구간).

**구성 요소(그림 속 장비 이름 기준)**
| 그림 속 장비 | 실제 역할 |
|---|---|
| `Laptop-PT` Web User (Browser) | 웹 브라우저 사용자. `https://studybridge.co.kr` 로 접속 |
| `SMARTPHONE-PT` Mobile App (Capacitor) | Android 앱(Capacitor WebView). 웹과 같은 API 를 HTTPS 로 호출 |
| `2911` Internet (studybridge.co.kr) | 공용 인터넷과 도메인. 사용자 트래픽이 AWS 로 들어가는 입구 |
| `2960-24TT` AWS VPC | AWS 가상 네트워크(VPC). 아래 서버들이 이 안에서 사설 통신 |
| `Server-PT` AWS EC2 (Nginx/React/Spring Boot/n8n) | 웹 서버 1대. Nginx 가 HTTPS 를 받아 React 정적 파일을 주고 `/api` 를 Spring Boot 로 넘김. n8n 자동화도 같은 EC2 |
| `Server-PT` RDS PostgreSQL + pgvector | 관리형 DB. 회원·자료·플래너 등 업무 데이터와 RAG 벡터(pgvector) 저장 |
| `Server-PT` Redis / S3 | Redis(세션·캐시·랭킹)와 S3(PDF 원본·이미지·배너·APK 파일) |
| `Server-PT` OpenVidu + coturn (WebRTC) | 그룹스터디 화상·화면공유. coturn 이 NAT 뒤 사용자의 미디어를 중계(TURN) |
| `2911` School NAT (no inbound) | 학교 네트워크 출입구. **밖에서 안으로 들어오는 연결(inbound)이 막혀 있음** |
| `Server-PT` AI07 (School GPU) FastAPI:8000 + Ollama qwen3:14b | 학교 GPU 서버. FastAPI(AI API)와 Ollama(qwen3:14b) 로 실제 AI 추론 |
| Reverse SSH 터널 (autossh) | AI07 → EC2 방향으로 터널을 열어 EC2 의 `:18000` 이 AI07 FastAPI 로 이어지게 함(관리용 SSH `:22207`) |

**요청 흐름(그림 오른쪽 위 박스 1~7번)**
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
| AI07 + Reverse SSH 터널(:18000) | 터널 없이 Docker 네트워크로 바로 `fastapi-primary` → `ollama` 연결. 또는 `.env` 의 `OLLAMA_BASE_URL` 로 LAN 의 GPU PC 를 직접 지정([16장](#16-ai-서버-url-변경-방법)) |
| OpenVidu + coturn | 기본 꺼짐(Windows 는 BLOCKED, Linux + 공인 IP 에서만 `--media`) |
| 공인 도메인 인증서 | 설치 때 만드는 사설 CA |
Local 구성 전체 그림은 [4장](#4-전체-시스템-아키텍처)에 있습니다.

이 브랜치에서 하는 어떤 작업도 AWS 운영 환경(EC2·RDS·S3·AI07)에 접속하거나 변경하지 않습니다. install/restore 스크립트는 운영 서버에서 실행되면 스스로 거부합니다(`refuse_on_production`).

## 3. 브랜치 선택 및 사용 방법
| 하고 싶은 일 | 브랜치 |
|---|---|
| 내 PC·학교 서버에서 전체 서비스를 실행/개발/인수인계 | **`local-main`** |
| 실제 운영 중인 AWS 서비스 코드를 보거나 고치기 | `main` (운영 담당만) |

```powershell
git clone -b local-main --single-branch https://github.com/kim-119/studyBridge.git   # local-main 만 받기
git branch --show-current     # 결과: local-main
```
`local-main` 의 기반과 통합 근거: [docs/adr/0005-local-main-baseline.md](docs/adr/0005-local-main-baseline.md).
**`local-main` 은 `main` 과 이력을 공유하지 않는 독립(orphan) 브랜치입니다**([ADR-0006](docs/adr/0006-local-main-orphan-history.md)). `main` 이력에 공개된 인증정보가 남아 있어서, 그 이력을 물려받지 않도록 검증된 최종 소스 트리만 담았습니다. 그래서 `main` ↔ `local-main` 사이의 merge 나 PR 은 하지 않고, 필요한 수정은 파일이나 patch 단위로 옮깁니다.
`local-main` 에는 AWS 배포 워크플로(`cd.yml`, `android-release.yml`)가 없습니다. 이 브랜치에서는 어떤 경로로도 운영 서버에 배포되지 않습니다.

## 4. 전체 시스템 아키텍처
```mermaid
flowchart LR
  subgraph Client["사용자 기기"]
    B["웹 브라우저"]
    A["Android 앱<br/>(Portable APK)"]
  end
  subgraph Host["내 PC / 학교 서버 (Docker Compose: studybridge-portable)"]
    TLS["tls-proxy<br/>nginx :443 → 호스트 :8443"]
    FE["frontend<br/>nginx + React :80 → 호스트 127.0.0.1:8088"]
    SP["spring<br/>Spring Boot :8080"]
    FA["fastapi-primary<br/>FastAPI :8000"]
    PG[("postgres<br/>PostgreSQL16 + pgvector")]
    RD[("redis :6379")]
    MI[("minio :9000<br/>S3 호환")]
    OL["ollama :11434<br/>(텍스트)"]
    OV["ollama-vision :11434<br/>(비전)"]
  end
  EXT["(선택) 외부 AI 서버<br/>GPU PC / LAN 서버의 Ollama"]
  B -->|HTTPS| TLS
  A -->|HTTPS + 사설 CA| TLS
  TLS --> FE
  TLS -->|presigned 파일| MI
  FE -->|/api, SSE, /ws-group| SP
  SP --> PG
  SP --> RD
  SP --> MI
  SP -->|AI 요청| FA
  FA --> PG
  FA --> RD
  FA --> MI
  FA -->|OLLAMA_BASE_URL 기본값| OL
  FA -->|VISION_OLLAMA_BASE_URL 기본값| OV
  FA -.->|.env 로 변경 시| EXT
```

## 5. 서비스별 포트 및 네트워크 구조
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

```mermaid
flowchart TB
  subgraph net["Docker 네트워크 studybridge-portable_default (서비스 이름으로 통신)"]
    tls-proxy --> frontend --> spring
    spring --> postgres & redis & minio & fastapi-primary
    fastapi-primary --> ollama & ollama-vision & postgres & redis & minio
  end
  host["호스트 PC"] -- "127.0.0.1:8088" --> frontend
  host -- "SB_HTTPS_BIND:8443" --> tls-proxy
```

**`localhost` 가 가리키는 곳이 위치마다 다릅니다.** 가장 흔한 실수이니 꼭 구분하세요.
| 어디에서 | `localhost` / `127.0.0.1` 의 뜻 | 다른 서비스에 접속하는 법 |
|---|---|---|
| 컨테이너 안(예: fastapi) | **그 컨테이너 자신** | Docker 서비스 이름: `http://ollama:11434`, `postgres:5432` |
| 호스트 PC | 호스트 PC 자신 | 공개된 포트: `http://127.0.0.1:8088` |
| 컨테이너 → 호스트 PC 의 프로그램 | (사용 불가) | `http://host.docker.internal:<포트>` (Linux 는 `SB_HOST_AI=1` 필요) |
| Android 에뮬레이터 | 에뮬레이터 자신 | `10.0.2.2` = 개발 PC |
| 실제 스마트폰·다른 PC | 그 기기 자신 | 서버의 **LAN IP**(예: `192.168.0.10`) |

## 6. 최소 및 권장 하드웨어 사양
| 구분 | 최소(AI 모델 없이 / 외부 AI 서버 사용) | 권장(이 PC 에서 AI 모델까지 실행) |
|---|---|---|
| CPU | 4코어 | 8코어 이상 |
| 메모리 | 8GB(Docker 에 6GB) | 32GB 이상 |
| 디스크 | 20GB 여유(설치 스크립트가 검사) | 60GB 이상(모델 약 12.6GB 포함) |
| GPU | 필요 없음 | NVIDIA VRAM 16GB 이상(qwen3:14b) |
| OS | Windows 10/11(WSL2) 또는 Ubuntu 22.04+ | 같음 |

## 7. Windows 설치 방법
1. [9장](#9-git-설치-및-저장소-clone) Git, [10장](#10-docker-설치-방법) Docker Desktop 을 설치합니다.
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
* 그룹 화상(coturn)은 Docker Desktop 에서 동작하지 않습니다(BLOCKED, [28장](#28-기능별-제약사항)).

## 8. Linux 설치 방법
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

## 9. Git 설치 및 저장소 Clone
* Windows: <https://git-scm.com/download/win> 에서 설치합니다. 설치 옵션은 기본값으로 두면 Git Bash 도 함께 깔립니다. 설치 후 `git --version` 으로 확인합니다.
* Linux: `sudo apt-get install -y git`
* 줄바꿈: 이 저장소는 `.gitattributes` 로 셸 스크립트를 LF 로 고정합니다. clone 한 뒤 다른 브랜치에서 파일을 복사해 오지 마세요(CRLF 가 섞이면 컨테이너 스크립트가 실패합니다).
```powershell
git clone -b local-main --single-branch https://github.com/kim-119/studyBridge.git
cd studyBridge
git log -1 --oneline       # 최신 커밋이 보이면 정상
```

## 10. Docker 설치 방법
* Windows: Docker Desktop(<https://www.docker.com/products/docker-desktop/>)을 설치하고 **WSL2 백엔드**를 선택합니다. 설치 후 Docker Desktop 을 실행해 둡니다.
* 확인 명령(PowerShell): `docker version`, `docker compose version`. Server 버전과 Compose v2 가 나와야 합니다.
* Docker Desktop → Settings → Resources 에서 메모리를 6GB 이상으로 둡니다.
* Docker Hub 로그인은 **필요 없습니다.** 소스 빌드(`-Build`)에 쓰는 기반 이미지(eclipse-temurin, node, python, nginx, pgvector, redis, ollama, Chainguard MinIO)는 모두 익명으로 받을 수 있습니다(2026-12-02 확인).

## 11. 환경변수 설정 방법
실제 설정 파일은 **`ops/portable/.env`** 입니다. 처음 install 할 때 `ops/portable/.env.example` 을 복사해 만들고, JWT·DB·MinIO·관리자 비밀번호 같은 비밀은 **랜덤으로 새로 생성**합니다. `.env` 는 Git 에 올라가지 않습니다(.gitignore).
값을 바꾼 뒤에는 `scripts/start.sh`(Windows: `.\scripts\start.ps1`)를 실행하면 반영됩니다.

| 분류 | 변수(실제 코드가 읽는 이름) | 기본/설명 |
|---|---|---|
| DB | `DB_HOST` `DB_PORT` `DB_NAME` `DB_USER` `DB_PASSWORD` `AI_DATABASE_URL` | `postgres` / 5432 / `postgres` / `capstone` / 랜덤 |
| Redis | (Compose 가 `redis:6379` 로 고정 주입) | 외부 Redis 는 지원 범위 밖 |
| 인증 | `JWT_SECRET`, `AI_SERVER_API_KEY` | 랜덤 생성 |
| AI 서버 | `OLLAMA_BASE_URL`, `VISION_OLLAMA_BASE_URL`, `SB_HOST_AI` | 비우면 Compose 안 `ollama`·`ollama-vision` 사용([16장](#16-ai-서버-url-변경-방법)) |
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

## 12. Docker Compose 실행 방법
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

## 13. PostgreSQL 설치 및 DB 복원
PostgreSQL 을 따로 설치할 필요는 없습니다. `--localdb` 로 설치하면 `pgvector/pgvector:0.8.2-pg16` 컨테이너와 볼륨 `studybridge-portable_postgres_data` 가 생깁니다.

```mermaid
flowchart LR
  D["덤프 파일<br/>(pg_dump -Fc)"] --> C{"SHA-256 확인"}
  C -->|일치| S["spring·fastapi 중지"]
  S --> E["빈 DB 확인<br/>(덮어쓰기 금지)"]
  E --> R["pg_restore --single-transaction<br/>(vector 확장 항목 제외)"]
  R --> P["코드 호환 패치·권한 재적용"]
  P --> U["서비스 기동·healthcheck"]
  C -->|불일치| X["중단"]
```

| 작업 | 명령(`ops/portable` 에서) |
|---|---|
| psql 접속 | `docker compose -p studybridge-portable exec postgres psql -U capstone -d postgres` |
| pgvector 확인 | `select extversion from pg_extension where extname='vector';` → `0.8.2` |
| 테이블 개수 | `select table_schema, count(*) from information_schema.tables where table_schema in ('public','ai','rag') and table_type='BASE TABLE' group by 1;` |
| 덤프 형식 확인 | `pg_restore -l <파일> \| head` (Format: CUSTOM 이면 `pg_restore`, 평문 SQL 이면 `psql -f`) |
| 덤프 복원 | `scripts/restore.sh db <덤프파일>` — **데이터 없는 새 설치 로컬 DB 에만** 씁니다(데이터가 있으면 거부). RDS 로의 복원은 스크립트가 거부합니다 |
| 합성 샘플 데이터 | [Release `local-v1.0.1`](https://github.com/kim-119/studyBridge/releases/tag/local-v1.0.1) 의 `studybridge-sample-synthetic.dump`(테스트 계정 @portable.test 14개, 토큰·관리자 행 제거) — 아래 13.1 |
| 표준 스키마 SQL | `ops/studybridge/database/init/*.sql` (DDL 54테이블·DCL·Seed, 데이터 없음) |

### 13.1 합성 샘플 덤프 받기·복원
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
* 54→46: portable 스택은 Spring 이 쓰는 테이블만 만듭니다. `ai.*` 6개, `rag.rag_query_log`, `socratic_review_sessions` 는 생기지 않으며, 이 테이블을 쓰는 FastAPI 학습 데이터 수집 기능은 동작하지 않을 수 있습니다([28장](#28-기능별-제약사항)).
* **테이블은 있는데 행이 0~1개인 경우**: 새 설치 DB 에는 관리자 1명만 있는 것이 정상입니다(Seed 없음). 데이터가 필요하면 샘플 덤프나 백업을 복원합니다. 복원했는데도 0행이면 ① 덤프를 `pg_restore -l` 로 열어 `TABLE DATA` 항목이 있는지 ② 다른 DB 이름으로 복원하지 않았는지(`DB_NAME`) ③ spring 이 먼저 떠서 빈 테이블을 만든 것은 아닌지(restore 는 spring 을 멈춘 뒤 실행) 확인합니다.

## 14. AI 서버 설치 방법
AI 서버는 FastAPI(`fastapi-primary`)와 Ollama 로 이루어집니다. 기본 설치에 이미 들어 있으며, 따로 할 일은 **모델 설치**(15장) 뿐입니다.
* FastAPI 소스는 `fastapi/`, 이미지 정의는 `ops/portable/docker/fastapi.Dockerfile`, 의존성 고정은 `ops/portable/fastapi/requirements.lock`(CPU torch) 입니다.
* 상태 확인: `scripts/verify.sh deps` (Redis·PostgreSQL/pgvector·Ollama·임베딩 캐시·API 키를 FastAPI 컨테이너 안에서 점검)

## 15. Ollama 및 AI 모델 설치
모델 가중치(qwen3:14b 9.28GB, qwen3-vl:4b-instruct 3.34GB)는 저장소에 들어 있지 않습니다.
```bash
scripts/restore.sh models --pull     # 공식 Ollama 레지스트리에서 받기(인터넷 필요)
scripts/verify.sh models             # digest 가 MODEL_MANIFEST.json 과 같으면 OK
```
Windows 에서는 `.\scripts\restore-models.ps1` 을 씁니다. 오프라인 백업 복원은 [ops/portable/MODEL_RESTORE.md](ops/portable/MODEL_RESTORE.md) 를 봅니다.
GPU 가 없으면 CPU 로 추론하므로 매우 느립니다. 이때는 17장처럼 GPU PC 를 AI 서버로 쓰는 것을 권장합니다.

## 16. AI 서버 URL 변경 방법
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

```mermaid
flowchart LR
  FA["fastapi-primary 컨테이너"] -->|"기본: http://ollama:11434"| OL["Compose 안 ollama"]
  FA -->|"OLLAMA_BASE_URL=http://&lt;LAN IP&gt;:11434"| GPU["외부 GPU PC Ollama"]
  FA -->|"SB_HOST_AI=1 + host.docker.internal"| HO["이 PC 에 설치한 Ollama"]
```

## 17. 로컬 PC와 외부 GPU PC 연결 방법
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
2. `.env` 에 `OLLAMA_BASE_URL`·`VISION_OLLAMA_BASE_URL` 을 넣고 `scripts/start.sh` 를 실행합니다(16장).
3. 같은 Wi-Fi/LAN 인지 확인합니다. 학교망에서는 클라이언트 격리(AP isolation)로 PC 끼리 통신이 막혀 있을 수 있습니다.

**권장(보안 강화)**: Ollama 를 LAN 에 그대로 열지 말고, GPU PC 에 nginx 를 두어 **StudyBridge 서버 IP 하나만**, **추론에 필요한 API 만** 허용하세요.
템플릿은 [ops/portable/config/ai-lan-proxy/studybridge-ai-lan.conf.example](ops/portable/config/ai-lan-proxy/studybridge-ai-lan.conf.example) 입니다(텍스트 :21434 → Ollama 11434, 비전 :21435 → 11435). 이때 `.env` 는 `OLLAMA_BASE_URL=http://<GPU PC IP>:21434`, `VISION_OLLAMA_BASE_URL=http://<GPU PC IP>:21435` 로 둡니다.
2026-12-02 실측: 허용 IP 의 `/api/version`·`/api/tags` 는 200, `/api/pull`·`/` 는 403, 허용되지 않은 IP 는 403 이었습니다([evidence](docs/handover/evidence/lan-proxy-test.log)).

## 18. 웹 서비스 실행 및 접속
* 이 PC: `http://127.0.0.1:8088/` 또는 `https://127.0.0.1:8443/`
* LAN 의 다른 PC: `https://<서버 LAN IP>:8443/` (`-PublicHost`·`-HttpsBind` 를 LAN IP 로 설치했을 때. 같은 주소여야 파일 다운로드 URL 이 맞습니다)
* 처음 접속하면 회원가입하거나 관리자 계정(Quick Start 참고)으로 로그인합니다.

## 19. Local APK 확보(서버별 개별 빌드) 및 설치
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

```mermaid
sequenceDiagram
  participant App as Android 앱 (WebView, origin https://localhost)
  participant TLS as tls-proxy (https://SB_PUBLIC_HOST:8443)
  participant SP as spring
  participant MI as minio
  App->>TLS: HTTPS (앱에 고정된 사설 CA로 검증)
  TLS->>SP: /api/** · SSE · /ws-group(STOMP)
  SP-->>App: presigned URL (https://SB_PUBLIC_HOST:8443/버킷/…)
  App->>TLS: 파일 GET
  TLS->>MI: 프록시
```

## 20. Android 소스 수정 및 재빌드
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

## 21. 인증서 생성 및 HTTPS 설정
* install 이 `ops/portable/tls/` 에 사설 CA(`ca.crt`, `ca.key`)와 서버 인증서를 만듭니다. SAN 에는 `SB_PUBLIC_HOST`, localhost, 127.0.0.1, 10.0.2.2 가 들어갑니다. 다시 실행해도 CA 는 재사용합니다(설치된 APK 의 신뢰가 깨지지 않게).
* 인증서만 다시 만들 때: `scripts/tls-init.sh` (Windows `.\scripts\tls-init.ps1`)
* 브라우저 경고 없애기(Windows): `ops/portable/tls/ca.crt` 를 더블클릭 → 인증서 설치 → 로컬 컴퓨터 → "신뢰할 수 있는 루트 인증 기관"
* `ca.key`·`server.key` 는 개인키입니다. Git·메신저로 보내지 마세요(.gitignore 처리됨).
* HTTP 로만 개발하려면 `--no-tls`(`-NoTls`)로 설치합니다. 이 경우 Android Portable APK 와 파일 presigned URL 은 쓸 수 없습니다.

## 22. 서비스 정상 동작 확인
```bash
cd ops/portable
scripts/healthcheck.sh                     # 컨테이너 health + Spring→FastAPI/MinIO/DB/Redis 연결
scripts/verify.sh deps                     # FastAPI 컨테이너 안 의존성
python -I tests/integration/portable_api_check.py --base https://127.0.0.1:8443 --ca tls/ca.crt --state state/api.json --phase full
```
**정상 판정**: `헬스체크 통과`, `deps` 가 모두 OK, API 검사가 `SUMMARY {"PASS": 25, "NOT TESTED": 3, "BLOCKED": 1}`(AI 모델 없는 Windows 기준)이면 정상입니다.
정적 계약 테스트(빌드 불필요): `scripts/verify.sh static` → 101개 통과.

## 23. 장애 대응 및 Troubleshooting
| 증상 | 원인 | 해결 |
|---|---|---|
| `port is already allocated` / `포트 … 사용 중` | 다른 프로그램·다른 StudyBridge 스택이 같은 포트 사용 | `.env` 의 `SB_HTTP_PORT`·`SB_HTTPS_PORT` 변경 후 install/start 다시 실행 |
| `pull 실패 — private 저장소면 로그인` | `-Build` 없이 설치해 `kimdohyen/*` 백엔드 이미지를 받으려 함(공개 안 됨) | `-Build` 를 붙여 다시 실행 |
| 학습메이트 503 / 답변 없음 | 모델 미설치 또는 AI 서버 URL 오류 | `scripts/verify.sh deps`·`models`, 16·17장. `.\scripts\install.ps1 -Diagnose` |
| 브라우저 "안전하지 않음" | 사설 CA 미신뢰 | 21장 CA 설치 |
| Android "네트워크 오류" | APK 의 서버 주소/CA 가 지금 서버와 다름, 폰이 다른 Wi-Fi | build-info.json 의 `apiBaseUrl` 확인 → 20장 재빌드 |
| 파일 다운로드 실패(앱/다른 PC) | `SB_HTTPS_BIND=127.0.0.1` 이라 외부에서 접속 불가 | LAN IP 로 다시 install, 방화벽 허용 |
| 컨테이너 `unhealthy` | 시작 지연·설정 오류 | `docker compose -p studybridge-portable logs --tail 200 <서비스>`, `scripts/diagnose.sh` |
| 셸 스크립트 `\r: command not found` | CRLF 체크아웃 | 저장소를 새로 clone(.gitattributes 적용) |
| DB 초기화 실패 | 볼륨에 이전 다른 버전 데이터 | 볼륨을 지우지 말고 `scripts/backup.sh db` 를 먼저 실행한 뒤 [ops/portable/RECOVERY.md](ops/portable/RECOVERY.md) 를 따릅니다 |
자세한 복구 절차: [ops/portable/RECOVERY.md](ops/portable/RECOVERY.md), [docs/handover/KNOWN_LIMITATIONS.md](docs/handover/KNOWN_LIMITATIONS.md).

## 24. 서비스 종료 및 재시작
| 작업 | Linux/Git Bash | Windows PowerShell |
|---|---|---|
| 시작/설정 반영 | `scripts/start.sh` | `.\scripts\start.ps1` |
| 중지(데이터 유지) | `scripts/stop.sh` | `.\scripts\stop.ps1` |
| 재시작 | `scripts/restart.sh` | `.\scripts\restart.ps1` |
2026-12-02 실측에서 stop → start 후 회원·파일·플래너 PDF·프로필 사진·채팅·게시글·마인드맵이 모두 유지됐습니다(R01~R05 PASS).
⚠ `docker compose down -v`, `docker volume prune` 은 **DB·파일을 영구 삭제**합니다. 이 저장소의 스크립트는 이 명령을 쓰지 않습니다(정적 테스트로 강제).

## 25. DB 백업 및 데이터 복원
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

## 26. 버전 업데이트 방법
```bash
git pull                                   # local-main 최신화
cd ops/portable && scripts/install.sh --mode standalone --localdb --build --public-host <주소> --https-bind <주소>
```
install 은 멱등입니다. 기존 `.env` 비밀·DB·파일·모델 볼륨은 그대로 두고 이미지만 새로 빌드해 교체합니다. 업데이트 전에 `scripts/backup.sh db` 와 `scripts/backup.sh storage` 를 먼저 실행하세요.

## 27. 설치 매뉴얼 및 사용 설명서
| 문서 | 내용 |
|---|---|
| [ops/portable/INSTALL_MANUAL_NOTES.md](ops/portable/INSTALL_MANUAL_NOTES.md) | 설치 매뉴얼 자료 |
| [ops/portable/USER_MANUAL_NOTES.md](ops/portable/USER_MANUAL_NOTES.md) | 사용 설명서 자료 |
| [ops/portable/ANDROID_INTEGRATION.md](ops/portable/ANDROID_INTEGRATION.md) | Android 연동 상세 |
| [ops/portable/ARCHITECTURE.md](ops/portable/ARCHITECTURE.md) · [ops/portable/AWS_DEPENDENCIES.md](ops/portable/AWS_DEPENDENCIES.md) | 구조·AWS 의존성 |
| [ops/portable/SECURITY_ROTATION.md](ops/portable/SECURITY_ROTATION.md) | 노출 인증정보 교체 절차 |
| [ops/studybridge/docs/DATABASE.md](ops/studybridge/docs/DATABASE.md) | DB 구조·DDL/DML/DCL |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) · [docs/ai-contracts/](docs/ai-contracts/) | 전체 아키텍처·AI API 계약 |
| [docs/handover/](docs/handover/) | 최종 인수인계 보고서·검증·보안 감사·보안 사고 대응·제약사항 |
| [GitHub Release `local-v1.0.1`](https://github.com/kim-119/studyBridge/releases/tag/local-v1.0.1) | 합성 샘플 DB 덤프·설정 템플릿·SHA256SUMS |
| [docs/adr/](docs/adr/) · [ops/studybridge/docs/adr/](ops/studybridge/docs/adr/) | 아키텍처 결정 기록 |

설치·사용 매뉴얼 PDF, 소스코드 설명서(hwpx), ERD 원본, 홍보 영상 같은 대용량·제출용 산출물은 학교 내부 인수인계 자료로만 전달합니다. 팀 Google Drive 폴더는 공유 범위 검수가 끝날 때까지 이 README 에서 링크하지 않습니다([docs/handover/SECURITY_INCIDENT.md](docs/handover/SECURITY_INCIDENT.md) §2).

## 28. 기능별 제약사항
| 기능 | 상태 | 이유/조건 |
|---|---|---|
| 회원·JWT·자료보관함·플래너·게시판·그룹 채팅·리포트 | ✅ PASS | 2026-12-02 clean clone 실측 |
| 파일 저장(MinIO, S3 대체) | ✅ PASS | 업로드·다운로드·권한·삭제·재시작 영속 |
| 학습메이트 SSE 스트리밍 경로 | ✅ PASS | LLM 없는 로컬 라우팅으로 확인 |
| AI 답변·퀴즈·요약·비전·멀티에이전트 추론 | ⚪ NOT TESTED | 모델 미설치, 검증 PC 에 GPU 추론 없음. 연결 경로(URL 변경)만 PASS |
| AI 서버 URL 환경변수 변경 | ✅ PASS | LAN IP / host.docker.internal |
| Android APK 빌드 | ✅ PASS | clean clone, portable 프로파일 |
| Android 실기기 설치·접속 | ⚪ NOT TESTED | 이번 검증에 실기기 없음(이전 인수인계 때 E2E 16/16 기록 있음) |
| 그룹 화상(OpenVidu/coturn) | ⛔ BLOCKED | Windows Docker Desktop 미지원, Linux + 공인 IP 필요, TURN 설정 필요 |
| 비밀번호 찾기 메일 | 조건부 | `.env` SMTP 설정 시에만(미설정 시 503) |
| OpenAI 2·3차 에이전트, Tavily 웹 근거 | 조건부 | API 키가 있어야 하며 외부 인터넷 필요 |
| FastAPI 학습 데이터 수집(`ai.training_*`) | ⚠ 미동작 가능 | portable DB 에 `ai.*` 테이블이 없음(13장) |
| GPU 오버레이(`--gpu`) | ⚪ NOT TESTED | 검증 PC 에서 미실행 |
| 이미지 취약점 | ⚠ | 운영과 같은 의존성 버전 고정 — 운영 배포 적합 판정 아님([ops/studybridge/docs/SECURITY.md](ops/studybridge/docs/SECURITY.md)) |
전체 목록: [docs/handover/KNOWN_LIMITATIONS.md](docs/handover/KNOWN_LIMITATIONS.md)

## 29. 프로젝트 디렉터리 구조
기존 빌드 경로(Gradle·Vite·Capacitor·FastAPI)를 깨지 않도록 원래 구조를 유지합니다.
```text
studyBridge/  (local-main)
├── frontend/            React 18 + Vite (웹 + 모바일 화면, Capacitor 번들)
├── backend/             Spring Boot 3.2 (Gradle)
├── fastapi/             AI 서버 FastAPI (멀티에이전트·RAG·비전)
├── android/             Capacitor Android 프로젝트 (portable 빌드 타입 포함)
├── ops/
│   ├── portable/        ★ Local 설치 도구: compose*.yaml · scripts/(install·start·stop·backup·restore·verify) · docker/ · tls/ · android/ · tests/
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

## 30. 개발팀 및 라이선스
| 이름 | 주요 담당 영역 |
|---|---|
| 김도현 | AI 서버(FastAPI)·멀티에이전트, CI/CD·배포, 그룹스터디 화상(OpenVidu), 브랜치 관리 |
| 김재현 | 백엔드(Spring), 인증, 자료보관함, 인프라, AI 연동 |
| 강영준 | 프론트엔드, 자료보관함·관리자 화면 |
| 장재홍 | 프론트엔드, 멀티에이전트·그룹스터디·타이머 화면 |
| 고병준 | 백엔드, 관리자·신고·문의, 그룹스터디·타이머 |

**지도교수**: 김기종 교수 · **PM교수**: 김동신 교수

**라이선스**: 저장소에 별도 LICENSE 파일이 없습니다(2026-12-02 확인). 라이선스는 팀과 학교가 정해야 할 사항이라 임의로 추가하지 않았습니다. 제3자 구성요소의 라이선스는 [ops/portable/licenses/](ops/portable/licenses/) 에 있습니다.
