# 외부 AI 서버 연결

## 1. 원칙
* 이 패키지는 AI **애플리케이션**(FastAPI)만 포함한다. 모델 가중치(qwen3:14b 9.28GB, qwen3-vl:4b-instruct 3.34GB, multilingual-e5-base)와
  Ollama 는 포함하지도, 설치 중 다운로드하지도 않는다.
* 기존 운영(ai07 GPU 서버 + SSH 터널)은 `.env` 의 **외부 AI 엔드포인트 설정**으로 대체한다.

## 2. 설정(.env)
| 변수 | FastAPI 가 읽는 이름 | 설명 |
|---|---|---|
| `AI_TEXT_BASE_URL` | `OLLAMA_BASE_URL` | 텍스트 LLM(Ollama 호환 `/api/chat`, `/api/tags`). 예 `http://192.168.0.50:11434` |
| `AI_TEXT_MODEL` | `OLLAMA_MODEL` | 기본 `qwen3:14b`(운영과 동일, digest `bdbd181c…`) |
| `AI_VISION_BASE_URL` | `VISION_OLLAMA_BASE_URL` | 비전 모델 서버 |
| `AI_VISION_MODEL` | `VISION_MODEL` | 기본 `qwen3-vl:4b-instruct`(digest `84f7ed80…`) |
| `OPENAI_API_KEY` | 같음 | 선택: 2·3차 에이전트 패스, 전문가·비전 답변 |
| `TAVILY_API_KEY` | 같음 | 선택: 웹 근거 검색 |
| `SB_HF_HUB_OFFLINE` | `HF_HUB_OFFLINE`, `TRANSFORMERS_OFFLINE` | 기본 1 = 임베딩 모델 다운로드 차단. 캐시 볼륨 `studybridge_fastapi_models` 에 모델을 직접 복원했을 때만 RAG 임베딩 동작 |
같은 PC 에서 AI 서버를 돌리면 `http://host.docker.internal:11434`(compose 가 host-gateway 를 연결해 둠). 설정 후 `.\start.ps1`(fastapi 재생성).

## 3. 미설정 시 동작
| 기능 | 상태 |
|---|---|
| 회원·로그인·자료보관함·플래너·오답노트 목록·마인드맵 저장·그룹·채팅·게시판·리포트 | 정상(실측 PASS) |
| 학습메이트 AI 답변, 요약·퀴즈·로드맵 생성, 시맨틱 그래프, 비전 분석, RAG 검색 | 동작 안 함(오류/빈 응답). 인사 등 로컬 라우팅 응답과 SSE 경로는 동작 |
`verify` V12 는 미설정이면 "NOT TESTED — AI 기능 사용 불가"를 표시한다. **AI 실제 추론 성공으로 기록하지 않는다.**

## 4. 검증 방법과 이번 결과
* `verify` V12: FastAPI 컨테이너 안에서 `GET {AI_TEXT_BASE_URL}/api/tags`(목록 조회만, 추론·다운로드 없음) → 도달·모델 등록 여부.
* 2026-12-01 실측: `/api/tags` 만 응답하는 **스텁 서버**로 설정 경로를 확인 → V12 PASS(설정이 FastAPI 에 전달되고 외부 네트워크 sb-ai 로 도달).
  스텁은 모델이 아니므로 **AI 추론은 NOT TESTED**.
* AI 서버 쪽 준비(참고): Ollama 0.24.0 이상에서 `ollama pull qwen3:14b`(공식 레지스트리 digest 가 운영과 같음을 2026-12-01 확인 — MODEL_MANIFEST.json, 원본 저장소). 16GB VRAM 권장.
