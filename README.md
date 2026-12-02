<div align="center">

<img src="frontend/public/studybridge-main-logo.png" alt="StudyBridge" width="320" />

# StudyBridge (스터디브릿지)

**AI 기반 통합 학습 플랫폼**

학습 자료 관리 · AI 학습메이트 · 퀴즈/오답노트 · 학습 플래너 · 그룹스터디를 하나의 서비스로 연결합니다.

2026학년도 캡스톤디자인 | 개발 기간 2026.04 – 2026.11 | Web + Android

[서비스 바로가기](https://studybridge.co.kr) · [Android 앱 받기](https://studybridge.co.kr/app) · [GitHub](https://github.com/kim-119/studyBridge) · [프로젝트 상세 문서 및 개발 기록 — Notion](https://app.notion.com/p/31b7afa8e3c98059944cd3577c508b47?v=31b7afa8e3c980fb99d8000c7c053947) · [최종 프로젝트 산출물 — Google Drive](https://drive.google.com/drive/folders/1EIJt0_i7rGLPa4L_gNQeLois1nQrECDu?hl=ko)

</div>

---

## 목차

1. [프로젝트 소개](#1-프로젝트-소개)
2. [프로젝트 개요](#2-프로젝트-개요)
3. [주요 기능](#3-주요-기능)
4. [웹 및 모바일 서비스](#4-웹-및-모바일-서비스)
5. [전체 시스템 아키텍처](#5-전체-시스템-아키텍처)
6. [AWS 네트워크 구성도](#6-aws-네트워크-구성도)
7. [기술 스택](#7-기술-스택)
8. [AI 및 멀티에이전트 구성](#8-ai-및-멀티에이전트-구성)
9. [데이터베이스 구조](#9-데이터베이스-구조)
10. [프로젝트 디렉터리](#10-프로젝트-디렉터리)
11. [GitHub 브랜치 안내](#11-github-브랜치-안내)
12. [검증 완료 기능](#12-검증-완료-기능)
13. [프로젝트 산출물](#13-프로젝트-산출물)
14. [설치 및 운영 안내](#14-설치-및-운영-안내)
15. [개발팀](#15-개발팀)

---

## 1. 프로젝트 소개

대학생의 학습에는 PDF 강의자료, AI 질의응답, 퀴즈, 플래너, 화상 스터디 등 다양한 도구가 활용됩니다. StudyBridge는 자료 관리부터 질의응답, 문제풀이, 오답 복습, 다음 학습 계획까지 이어지는 통합 학습 경험을 제공합니다.

StudyBridge는 이 흐름을 **업로드한 학습 자료 하나를 중심으로** 연결합니다.

| 학습 요구 | StudyBridge의 제공 기능 |
|---|---|
| 자료 중심의 통합 학습 | 자료보관함에 올린 PDF에서 요약·핵심노트·퀴즈·로드맵·마인드맵을 바로 생성 |
| 학습 단계별 맞춤형 질의응답 | 교수 페르소나 멀티에이전트가 일반/소크라테스/토론/상황극 모드와 학습자 수준에 맞춰 답변 |
| 평가 결과 기반 반복 학습 | 퀴즈 자동 채점 → 오답노트 → 유사 문제 → 복습 일정 등록 |
| 협업 및 지속적인 학습 지원 | 그룹스터디(화상·화면공유·채팅·공유 퀴즈·타이머·랭킹) |
| 멀티디바이스 학습 환경 | Capacitor 기반 Android 앱 + 모바일 웹(m.studybridge.co.kr) |

## 2. 프로젝트 개요

| 항목 | 내용 |
|---|---|
| 과정 | 2026학년도 캡스톤디자인 2조 「별이다섯개」 |
| 개발 기간 | 2026.04 – 2026.11 |
| 플랫폼 | 웹(React SPA · 모바일 웹) + Android 앱(Capacitor) |
| 운영 환경 | AWS EC2 · RDS · S3 + 학교 GPU 서버(AI07) |
| 서비스 | https://studybridge.co.kr · Android 앱 https://studybridge.co.kr/app |
| 로컬 실행판 | [`local-main`](https://github.com/kim-119/studyBridge/tree/local-main) — AWS 없이 한 PC 에서 Docker 로 실행 |

## 3. 주요 기능

### AI 학습메이트

| 기능 | 제공 방식 | 구현 구성 |
|---|---|---|
| 교수 페르소나 멀티에이전트 Q&A | 제공 | `pages/StudyMate.jsx` → `POST /api/agent-rooms/{roomId}/chat` → FastAPI `/api/ai/multi-chat` |
| 소크라테스 · 토론 · 상황극 모드 | 제공 | `ChatService`(Spring) 모드 분기 + `fastapi/app/services/socratic_multi_agent.py` |
| 학습자 지식 수준 조절 | 제공 | `knowledgeLevel` → Spring 정규화 → FastAPI |
| 응답 검증 · 재생성 | 제공 | 스트리밍 검증 단계 + `forceRegenerate` |
| SSE 실시간 스트리밍 | 제공 | `POST /api/agent-rooms/{roomId}/chat/stream` (`text/event-stream`), PRIMARY→SECONDARY failover |
| 질문 중심 학습메이트(`/learning-mate`) | API 제공 · 화면 통합 | 백엔드 `POST /api/learning-mate/chat` 제공, 사용자 화면은 `/studymate`로 통합 |

### 학습 자료

| 기능 | 제공 방식 | 구현 구성 |
|---|---|---|
| PDF 업로드 · 텍스트 추출 · 자동 분류 | 제공 | `POST /api/materials/upload` → FastAPI `/api/extract`, `/api/ai/material/classify` |
| 자료보관함(폴더) | 제공 | `/api/folders`, `PATCH /api/materials/{id}/move` |
| AI 요약 · 핵심 노트 · 키워드 정의 | 제공 | `/api/materials/{id}/summary`, `/study-note`, `/keywords/define` |
| 자료 기반 질의응답 | 키워드 검색 기반 | `POST /api/materials/{id}/question`에서 키워드 유사도 Top-K 검색 제공. pgvector RAG 수집·검색은 별도 서버 모듈(`/api/rag/*`)로 구성되어 있으며 화면 질의응답은 키워드 검색 경로를 사용 |
| 학습일지 | 제공 | `/api/materials/{id}/study-journals` + AI 검증 |

### 학습 평가

| 기능 | 제공 방식 | 구현 구성 |
|---|---|---|
| 자료 기반 퀴즈 생성 · 자동 채점 · 퀴즈별 랭킹 | 제공 | `POST /api/materials/{id}/quiz`, `.../submit`, `.../ranking` |
| 오답노트 · AI 피드백 | 제공 | `pages/ReviewNotesPage.jsx` → `/api/review-notes` |
| 유사 문제 생성 | 제공 | `POST /api/review-notes/{id}/variant-question` |
| 복습 일정 등록 | 규칙 기반 제공 | `POST /api/learning-loop/review-schedule` |

### 학습 플래너

| 기능 | 제공 방식 | 구현 구성 |
|---|---|---|
| 사용자 플래너 · 주간 일정 · 시간표 PDF | 제공 | `/api/planners`, `/api/todos`, `POST /api/planners/{id}/schedule/pdf` |
| AI 로드맵(12주×7일) → 플래너 변환 | 제공 | `/api/materials/{id}/roadmap`, `POST /api/planners/from-roadmap` |
| AI 계획 분석 · AI 학습 내비게이터 | 제공 | `/api/planners/{id}/plan-analysis`, `/api/planners/{id}/adaptive` |
| 다음 학습 추천 | 규칙 기반 추천 | 추천 API를 통해 학습 규칙에 따른 다음 학습 항목 제공 |

### 학습 시각화

| 기능 | 제공 방식 | 구현 구성 |
|---|---|---|
| 마인드맵 · 의미 기반 개념 그래프 | 제공 | `POST /api/mindmap/semantic-graph`, 자체 SVG 렌더러(`components/graph/KnowledgeGraphCanvas.jsx`) |
| 지식 그래프 화면(`/obsidian`) | 제공 | `pages/ObsidianPage.jsx` |

### 그룹스터디

| 기능 | 제공 방식 | 구현 구성 |
|---|---|---|
| 그룹 생성 · 가입 신청/승인 · 비공개 초대 링크 | 제공 | `/api/groups`, `/api/groups/invite/{token}` |
| 화상 스터디 · 화면공유(방별 최대 2명) | 제공 | OpenVidu 2.30 + coturn, `POST /api/groups/{id}/video/token`, `/screen-token` |
| 공유 화면 AI 분석(동의 기반) | 제공 | `POST /api/groups/{id}/screen-ai/analyze` → 비전 모델 |
| 실시간 채팅 · 그룹 AI 봇 | 제공 | STOMP `/ws-group`, `POST /api/groups/{id}/chats/stream`(SSE) |
| 공유 퀴즈 · 퀴즈 랭킹 | 제공 | STOMP 퀴즈 세션, `/api/groups/{id}/stats/quiz-ranking` |
| 공부 타이머 | 제공 | `/api/timers/start·heartbeat·end` (서버 시각 기준, heartbeat 크레딧) |
| 출석 · 학습시간 통계 | 통계 API · 출석률 표시 | 출석·학습시간 통계 API 제공, 웹 카드에서 출석률 표시 |
| 게시판 · 신고 | 제공 | `/api/blogs`, `/api/reports` |

### 계정 · 운영
회원가입/로그인(JWT + Refresh Token), 이메일 인증 비밀번호 재설정, 1:1 문의, 관리자(정지/차단·신고 처리), 메인 배너, Android APK 배포 페이지(`/app`), 모바일 웹(`m.studybridge.co.kr`)이 구현되어 있습니다.

## 4. 웹 및 모바일 서비스

### 사용 흐름
1. https://studybridge.co.kr 에 접속해 회원가입 후 로그인합니다. (모바일 브라우저는 `m.studybridge.co.kr`로 이동합니다.)
2. **자료보관함**에 PDF를 올리면 요약·핵심노트·퀴즈·로드맵을 생성할 수 있습니다.
3. **스터디메이트**에서 교수 페르소나에게 질문하고, 모드(일반/소크라테스/토론/상황극)와 수준을 고릅니다.
4. 퀴즈를 풀면 틀린 문제가 **오답노트**로 이어지고, 유사 문제와 복습 일정을 받을 수 있습니다.
5. **그룹스터디**에서 그룹을 만들거나 초대 링크로 참여해 화상 스터디·타이머·공유 퀴즈를 이용합니다.
6. Android 앱은 https://studybridge.co.kr/app 에서 APK를 내려받아 설치합니다(알 수 없는 출처 허용 필요).

### Android 앱

| 기능 | 근거 |
|---|---|
| 모바일 전용 화면(홈·자료보관함·스터디메이트·플래너·오답노트·그룹스터디·마인드맵·리포트) | `frontend/src/mobile/` (`vite.mobile.config.js`로 별도 번들) |
| 네이티브 화면공유(MediaProjection + libwebrtc → OpenVidu) | `android/screenshare/` |
| 네이티브 공부 세션 · 알림 · 빠른 설정 타일 · 홈 위젯 · 학습 리마인더 | `android/app/src/main/java/kr/co/studybridge/app/` |
| Refresh Token 암호화 저장(Android Keystore AES-GCM) | `SecureSessionPlugin.kt`, `SecureSessionVault.kt` |
| 자체 업데이트 확인(`/api/app/version`) | `frontend/src/mobile/update/` |

> Android 앱 소스는 `android-main` 브랜치에서 관리합니다([브랜치 안내](#11-github-브랜치-안내)).

## 5. 전체 시스템 아키텍처

```mermaid
flowchart LR
  subgraph Client["Client"]
    WEB["Web Browser<br/>React SPA"]
    MWEB["Mobile Web<br/>m.studybridge.co.kr"]
    APP["Android App<br/>Capacitor + Native"]
  end

  subgraph EC2["AWS EC2 (Ubuntu)"]
    NGINX["Nginx<br/>TLS · 정적 dist · /api 프록시"]
    SPRING["Spring Boot :8080<br/>REST · SSE · STOMP · JWT"]
    REDIS[("Redis 7<br/>캐시·랭킹·세션 잠금")]
    OV["OpenVidu 2.30 :4443"]
    TURN["coturn<br/>TURN relay"]
    FA2["FastAPI :8000<br/>SECONDARY(예비)"]
    TUN["127.0.0.1:18000<br/>reverse SSH tunnel"]
  end

  subgraph GPU["AI Server ai07 (GPU, 외부)"]
    FA1["FastAPI hotfix_main<br/>PRIMARY"]
    OLLAMA["Ollama<br/>Qwen LLM / Qwen-VL"]
  end

  subgraph AWS["AWS Managed"]
    RDS[("RDS PostgreSQL")]
    S3[("S3<br/>자료 · APK")]
  end

  EXT["External APIs<br/>OpenAI · SMTP"]

  WEB & MWEB & APP -->|HTTPS| NGINX
  NGINX -->|/api, /ws-group| SPRING
  NGINX -->|/openvidu| OV
  APP -. WebRTC .-> TURN
  WEB -. WebRTC .-> TURN
  SPRING --> RDS
  SPRING --> REDIS
  SPRING --> S3
  SPRING --> OV
  SPRING -->|WebClient · Bearer| TUN --> FA1
  SPRING -.->|failover| FA2
  FA1 --> OLLAMA
  FA1 --> EXT
  SPRING --> EXT
```

- **EC2와 AI 서버는 역할이 다릅니다.** EC2는 웹·API·DB 연결·영상 서버를 담당하고, LLM 추론은 별도 GPU 서버(ai07)의 FastAPI + Ollama가 담당합니다. AI 기능을 이용하는 운영 환경에서는 EC2의 `docker compose` 구성과 별도 AI 서버 연동을 함께 설정합니다.
- 브라우저의 AI 요청은 Spring API를 통해 전달되며, Spring은 PRIMARY(ai07) → SECONDARY(EC2 :8000) 순서의 장애 전환(failover) 구조를 제공합니다.
- 상세 구조와 로컬 개발 구성은 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)에 있습니다.

## 6. AWS 네트워크 구성도

![StudyBridge AWS 운영 네트워크 구성도: 웹·앱 사용자가 HTTPS 로 EC2(Nginx·React·Spring Boot)에 접속하고, Spring 이 RDS·Redis·S3·OpenVidu 를 사용하며, AI 요청은 역방향 SSH 터널로 학교 AI07 GPU 서버에 전달되고 장애 시 보조 FastAPI·OpenAI 로 대체되는 구조](docs/images/aws-production-network-topology.svg)

| 구간 | 연결 |
|---|---|
| 사용자 → EC2 | 웹·Android 앱이 HTTPS 로 Nginx 에 접속합니다. Nginx 는 React 정적 파일을 주고 `/api` 를 Spring Boot 로 넘깁니다. |
| EC2 내부 | Spring Boot 가 Redis(세션·캐시)와 OpenVidu + coturn(그룹 화상)을 사용합니다. n8n 도 같은 EC2 에서 동작합니다. |
| AWS 관리형 | 업무 데이터와 RAG 벡터는 RDS PostgreSQL + pgvector, 자료·이미지·APK 파일은 S3 에 저장합니다. |
| AI 서버 | 학교 NAT 가 외부 → 내부 연결을 막기 때문에 AI07 이 EC2 로 역방향 SSH 터널을 먼저 엽니다. Spring 은 EC2:18000 으로 AI07 FastAPI(Ollama qwen3:14b)를 호출합니다. |
| 장애 대응 | AI07 에 문제가 생기면 EC2 의 보조 FastAPI(:8000)와 OpenAI API 로 대체합니다. |

고해상도 PNG: [docs/images/aws-production-network-topology.png](docs/images/aws-production-network-topology.png) (3840 px)

## 7. 기술 스택

버전은 의존성 파일 기준입니다.

| 영역 | 기술 |
|---|---|
| **Frontend** | React 18, Vite 5, React Router 7, Tailwind CSS 3, axios, @stomp/stompjs 7 + sockjs, openvidu-browser 2.30.0, Chart.js, FullCalendar, framer-motion, pdfjs-dist |
| **Backend** | Java 21, Spring Boot 3.2.4 (Web, WebFlux `WebClient`, Security, Data JPA, Data Redis, WebSocket/STOMP, Validation, Mail, AOP), jjwt 0.12.5, AWS SDK v2(S3), OpenPDF |
| **AI Server** | Python 3.12, FastAPI + Uvicorn, Ollama(HTTP 호출), Qwen 계열 LLM, 비전 모델(Qwen-VL 계열), OpenAI API(응답 검증·비전 답변 지원), sentence-transformers(`intfloat/multilingual-e5-base`), reranker(`BAAI/bge-reranker-v2-m3`), pgvector, LangGraph(플래그), PyMuPDF/pypdf, Tesseract OCR |
| **Database / Cache** | PostgreSQL(운영: AWS RDS, 로컬: `postgres:16`), Redis 7 |
| **Realtime** | SSE, STOMP over WebSocket, OpenVidu 2.30 + coturn 4.6 |
| **Infra** | AWS EC2(Ubuntu), AWS RDS, AWS S3, Nginx(TLS 종단·정적 서빙), Docker / Docker Compose, systemd, GitHub Actions |
| **Mobile** | Capacitor 8, Android(minSdk 24 / target 36), Java·Kotlin 2.1, Gradle 8.14 / AGP 8.13 |

## 8. AI 및 멀티에이전트 구성

> **AI 모델 구성**: `fastapi/.env.example`의 기본 텍스트 모델은 `qwen3:14b`, 코드 기본값은 `qwen2.5:14b`, 비전 모델은 `qwen3-vl:4b-instruct`입니다. 운영 모델 태그 및 양자화 설정은 GPU 서버(ai07)의 Ollama에서 관리하며, 프로젝트 문서에는 16GB VRAM 기준 `q4_K_M` 구성이 안내되어 있습니다.

- 학습메이트 질문은 Spring API 를 거쳐 FastAPI 로 전달됩니다. 교수 페르소나 에이전트가 모드(일반·소크라테스·토론·상황극)와 학습자 수준에 맞춰 답변하고, 결과는 SSE 로 스트리밍됩니다.
- Spring 은 PRIMARY(AI07) → SECONDARY(EC2 :8000) 순서로 장애를 전환합니다. 요청 형식은 [docs/ai-contracts/](docs/ai-contracts/) 에 있습니다.

## 9. 데이터베이스 구조

| 항목 | 내용 |
|---|---|
| DBMS | PostgreSQL 16 (운영: AWS RDS) + pgvector |
| 스키마 | `public`(업무 데이터) · `ai`(AI 학습·평가) · `rag`(문서 청크·벡터) |
| 규모 | 운영 RDS 기준 테이블 55개 · 컬럼 595개 (ERD 명세서, 2026-11-17) |
| 스키마 관리 | Spring JPA `ddl-auto: update` (nullable 컬럼 자동 추가, 제약·인덱스는 수동 반영) |
| 캐시 | Redis 7 (세션·캐시·랭킹) |

ERD·테이블 정의서는 [프로젝트 산출물](#13-프로젝트-산출물)에 있습니다. 빈 DB 를 만드는 초기화 SQL 과 합성 샘플 데이터는 [`local-main`](https://github.com/kim-119/studyBridge/tree/local-main) 에 있습니다.

## 10. 프로젝트 디렉터리

```text
studyBridge/
├── .github/
│   ├── workflows/        # ci.yml · cd.yml(웹 배포, LLM-clean) · android-ci.yml · android-release.yml
│   └── scripts/          # CI 보조 스크립트(wait-for-ci, 모바일 번들 가드)
├── frontend/             # React SPA (웹) + src/mobile(Android·모바일 번들)
├── backend/              # Spring Boot API 서버
├── fastapi/              # AI 서버(FastAPI) — 운영 진입점 hotfix_main.py
├── android/              # Capacitor Android 프로젝트(app, screenshare 모듈)
├── ops/                  # Nginx 설정, systemd 유닛, AI 서버 운영·배포 스크립트, APK 게시 스크립트
├── scripts/              # AI 라우트 게이트, FastAPI 기동 보조 스크립트
├── docs/                 # 설치·배포·아키텍처·검증 문서, AI 계약 문서, images/(구성도)
├── docker-compose.yml    # spring · openvidu · coturn · db · redis (+ dev 프로필 react)
├── docker-compose.override.yml  # spring 의 DB 접속값을 .env 로 주입(운영 RDS)
├── capacitor.config.json # Android 앱 설정(appId kr.co.studybridge.app)
└── package.json          # 루트 스크립트(build, build:mobile, Capacitor 의존성)
```

## 11. GitHub 브랜치 안내

| 브랜치 | 역할 |
|---|---|
| `main` | 전체 통합 프로젝트 (기본 브랜치) |
| `local-main` | 로컬 Docker 독립 실행 환경 · 인수인계 ([README](https://github.com/kim-119/studyBridge/tree/local-main#readme)) |
| `frontend` | React 프론트엔드 |
| `backend` | Spring Boot 백엔드 |
| `fastapi` | FastAPI · AI 서버 |
| `android-main` | Android 앱 (Capacitor) |
| `LLM-clean` | AWS 운영 배포 전용(임시) — `cd.yml` 이 이 브랜치를 EC2 에 배포합니다. AWS 운영 종료 후 정리합니다. |

## 12. 검증 완료 기능

실제로 실행해 통과(PASS)한 항목만 적었습니다. 근거: [docs/VERIFICATION_REPORT.md](docs/VERIFICATION_REPORT.md)(2026-11-18 통합 검증), 로컬 독립 실행은 [local-main 검증 결과](https://github.com/kim-119/studyBridge/blob/local-main/docs/handover/DEPLOYMENT_VALIDATION.md).

| 기능 | 설명 | 검증 결과 |
|---|---|---|
| 백엔드 빌드·단위 테스트 | `./gradlew clean build` — 694 tests, 실패 0 | PASS |
| 관리자 초기화 | `AdminInitializerTest` 4개(기존 관리자 유지, 비밀번호 미설정 시 생성 안 함, 환경변수로 생성) | PASS |
| 웹 프론트엔드 빌드 | `npm ci` · `npm run build` | PASS |
| 모바일 번들 | `npm run lint:mobile` · `npm run build:mobile` · 모바일 단위 테스트 438/438 | PASS |
| Android 디버그 APK 빌드 | GitHub Actions `Mobile bundle and debug APK`(`cap sync` · `testDebugUnitTest` · `lintDebug` · `assembleDebug`) | PASS |
| AI 서버 코드 | `python -m compileall fastapi` | PASS |
| Docker Compose 구성 | `docker compose config`(spring · openvidu · coturn · db · redis) | PASS |
| CI 파이프라인 | `ci.yml` 전체(백엔드 빌드·테스트, 프론트, FastAPI, Docker 이미지 빌드) | PASS |
| 로컬 독립 실행(local-main) | Docker 설치, 회원·JWT, 자료보관함(MinIO), 플래너, 그룹 채팅, 게시판, DB 복원, 재시작 후 데이터 유지 | PASS |

Android 실기기 설치, AI 실제 추론 품질, 그룹 화상 연결은 이 표의 검증 범위에 들어 있지 않습니다.

## 13. 프로젝트 산출물

| 문서 | 내용 |
|---|---|
| [프로젝트 상세 문서 및 개발 기록 — Notion](https://app.notion.com/p/31b7afa8e3c98059944cd3577c508b47?v=31b7afa8e3c980fb99d8000c7c053947) | 팀 개발 일정·작업 기록(캘린더) |
| [최종 프로젝트 산출물 — Google Drive](https://drive.google.com/drive/folders/1EIJt0_i7rGLPa4L_gNQeLois1nQrECDu?hl=ko) | 캡스톤디자인 최종 제출 자료 및 프로젝트 산출물 |
| [docs/SETUP.md](docs/SETUP.md) | 로컬 개발 환경 설치 |
| [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) | 운영 배포·CI/CD·복구 및 운영 점검 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 전체 구조·데이터 흐름 |
| [docs/VERIFICATION_REPORT.md](docs/VERIFICATION_REPORT.md) | 테스트·검증 결과 |
| [docs/ai-contracts/](docs/ai-contracts/) | Spring↔AI 서버 계약 문서 |
| [ops/nginx/README.md](ops/nginx/README.md) | Nginx 설치·롤백 |
| [ops/android/README.md](ops/android/README.md) | APK 게시 절차 |

## 14. 설치 및 운영 안내

### 로컬에서 실행하기 (권장)
AWS 없이 한 PC 에서 전체 서비스를 실행하려면 [`local-main`](https://github.com/kim-119/studyBridge/tree/local-main) 브랜치를 사용합니다.

```powershell
git clone -b local-main --single-branch https://github.com/kim-119/studyBridge.git
cd studyBridge
```

이후 설치는 local-main README 의 Quick Start 를 따릅니다. 배포 자료: [Release local-v1.0.1](https://github.com/kim-119/studyBridge/releases/tag/local-v1.0.1)

### 로컬 개발 환경 (main)

| 필요 도구 | 버전 |
|---|---|
| JDK | 21 |
| Node.js | 20 (Android 빌드·Capacitor CLI는 22) |
| Python | 3.12 (AI 서버를 직접 띄울 때만) |
| Docker / Docker Compose | v2 |

```bash
git clone https://github.com/kim-119/studyBridge.git
cd studyBridge
cp .env.example .env            # 값 채우기 (JWT_SECRET 필수)

# 1) DB · Redis · OpenVidu 를 컨테이너로 실행
docker compose up -d db redis openvidu

# 2) Spring Boot (로컬 DB 사용 시 DB_HOST=localhost)
cd backend
export JWT_SECRET='32자 이상 임의 문자열' DB_HOST=localhost
./gradlew bootRun               # http://localhost:8080

# 3) React (다른 터미널)
cd frontend
npm ci
VITE_API_BASE_URL=http://localhost:8080 npm run dev   # http://localhost:3000
```

- 스키마는 JPA `ddl-auto: update`로 자동 생성됩니다. 관리자 계정은 DB 에 없을 때만 `ADMIN_INITIAL_PASSWORD`(8자 이상) 값으로 처음 한 번 만들어지며, 값이 없으면 만들지 않고 설정 방법을 로그로 안내합니다.
- AI 기능은 FastAPI + Ollama 연동을 통해 제공됩니다. 로컬 환경에서 AI 기능까지 이용하려면 AI 서버를 함께 구성하며, 규칙 기반 대체 경로는 각 기능의 설정에 따라 동작합니다.
- 전체 절차(AI 서버, 환경변수, 정상 동작 확인)는 **[docs/SETUP.md](docs/SETUP.md)** 를 참고하세요.

### AWS / Linux 운영 환경
운영은 **EC2(Nginx + Docker Compose) + RDS + S3 + 별도 GPU AI 서버(ai07)** 구성입니다.

1. Ubuntu에 Docker, Docker Compose, Nginx, certbot을 설치합니다.
2. 저장소를 `/home/ubuntu/studyBridge`에 클론하고 `.env`와 `/home/ubuntu/.studybridge-secrets/spring.env`(JWT_SECRET)를 준비합니다.
3. `docker compose up -d spring openvidu coturn redis`로 백엔드 계열을 기동합니다(DB는 RDS, `DB_*`로 주입).
4. 프론트엔드는 `npm run build` 결과를 `/var/www/studybridge/releases/<sha>`에 두고 `current` 심볼릭 링크로 Nginx가 직접 서빙합니다.
5. `ops/nginx/` 설정으로 TLS 종단, `/api` 프록시(SSE 버퍼링 해제), `/ws-group`, `/openvidu` 경로를 구성합니다.
6. AI 서버(ai07)는 별도 GPU 머신에서 FastAPI + Ollama로 운영하며, EC2와는 reverse SSH tunnel(`127.0.0.1:18000`)로 연결됩니다.

자세한 배포 절차·CI/CD·복구 및 운영 점검은 **[docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)** 에 있습니다.

### 환경변수
비밀값은 환경변수 및 별도 보안 설정으로 관리합니다. 루트 [`.env.example`](.env.example)과 [`fastapi/.env.example`](fastapi/.env.example)을 복사해 사용하세요.

| 변수 | 용도 | 필수 | 서비스 |
|---|---|---|---|
| `JWT_SECRET` | Spring 기동에 필요한 JWT 서명 키 | 필수 | Spring |
| `ADMIN_INITIAL_PASSWORD` | 관리자 계정이 없을 때 처음 만들 비밀번호(8자 이상, 운영은 서버 `spring.env`) | 신규 설치 시 | Spring |
| `DB_HOST` `DB_PORT` `DB_NAME` `DB_USER` `DB_PASSWORD` | PostgreSQL/RDS 접속 | 필수 | Spring |
| `SPRING_DATA_REDIS_HOST` `SPRING_DATA_REDIS_PORT` | Redis | 필수 | Spring |
| `AWS_ACCESS_KEY_ID` `AWS_SECRET_ACCESS_KEY` `AWS_REGION` `AWS_S3_BUCKET` | 자료·APK 저장(S3) | 업로드 기능 사용 시 | Spring, FastAPI |
| `FASTAPI_PRIMARY_BASE_URL` `FASTAPI_SECONDARY_BASE_URL` | AI 서버 주소(failover) | AI 사용 시 | Spring |
| `AI_SERVER_API_KEY` | Spring↔FastAPI 공유 Bearer 키 (양쪽 동일 값) | 운영 권장 | Spring, FastAPI |
| `OPENVIDU_SECRET` `OPENVIDU_PUBLICURL` | 화상 서버 | 그룹 화상 사용 시 | Spring, OpenVidu |
| `TURN_USERNAME` `TURN_PASSWORD` `TURN_PUBLIC_IP` `TURN_PRIVATE_IP` | coturn relay | 원격 화상 사용 시 | coturn |
| `SMTP_HOST` `SMTP_PORT` `SMTP_USERNAME` `SMTP_PASSWORD` `SMTP_FROM` | 비밀번호 재설정 메일 발송 설정 (SMTP 설정 필요) | 선택 | Spring |
| `OLLAMA_BASE_URL` `OLLAMA_MODEL` `VISION_MODEL` | LLM / 비전 모델 | AI 서버 | FastAPI |
| `OPENAI_API_KEY` | 응답 검증·비전 답변 지원 | 선택 | FastAPI |
| `VITE_API_BASE_URL` | 프론트가 호출할 API 오리진(기본: 같은 오리진) | 로컬 개발 시 | Frontend(빌드 시) |

전체 목록과 주의사항은 [docs/SETUP.md](docs/SETUP.md#환경변수)에 있습니다. GitHub Actions 비밀값(`EC2_HOST`, `EC2_SSH_KEY`, `ANDROID_KEYSTORE_*` 등)은 [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md#github-secrets)를 참고하세요.

### CI/CD

| 워크플로 | 트리거 | 하는 일 |
|---|---|---|
| `ci.yml` | `main`, `LLM-clean`, `frontend`, `backend`, `fastapi` push/PR | 백엔드 빌드·테스트, 프론트 빌드, FastAPI 컴파일, Docker 이미지 빌드 |
| `cd.yml` | `LLM-clean` push, 수동 | 프론트 정적 릴리스(심볼릭 링크 전환) · Spring 이미지 재빌드(`:prev` 롤백) · EC2 FastAPI 재기동 |
| `android-ci.yml` | `android-main` push/PR | 모바일 lint·테스트, 모바일 번들, Gradle 테스트·lint·Debug APK |
| `android-release.yml` | 수동(`workflow_dispatch`) | 버전 자동 증가 → 서명 APK/AAB → EC2·S3 게시 |

### 운영 및 유지보수
- `.env`, 키스토어, SSH 키는 `.gitignore` 및 별도 보안 설정으로 관리하며 Git 커밋 대상에서 제외합니다.
- `cd.yml`은 EC2 작업 트리에서 `git reset --hard`를 실행하여 배포 기준 버전을 유지합니다. 운영 변경사항은 배포 전 Git에 반영하거나 별도로 백업합니다.
- 엔티티 변경은 `ddl-auto: update`가 nullable 컬럼만 자동 추가합니다. enum 체크 제약·인덱스 등은 RDS에 수동 반영이 필요합니다.
- AI 기능 변경은 EC2(SECONDARY)와 ai07(PRIMARY) 양쪽 배포가 필요합니다.

## 15. 개발팀

| 이름 | 주요 담당 영역 |
|---|---|
| 김도현 | AI 서버(FastAPI)·멀티에이전트, CI/CD·배포, 그룹스터디 화상(OpenVidu), 브랜치 관리 |
| 김재현 | 백엔드(Spring), 인증, 자료보관함, 인프라, AI 연동 |
| 강영준 | 프론트엔드, 자료보관함·관리자 화면 |
| 장재홍 | 프론트엔드, 멀티에이전트·그룹스터디·타이머 화면 |
| 고병준 | 백엔드, 관리자·신고·문의, 그룹스터디·타이머 |

**지도교수**: 김기종 교수
**PM교수**: 김동신 교수
