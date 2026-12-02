# KNOWN_LIMITATIONS — 알려진 제약사항 (2026-12-02 실측 기준)

| # | 영역 | 상태 | 내용 | 해결/우회 |
|---|---|---|---|---|
| L1 | AI 추론(학습메이트 답변·멀티에이전트·퀴즈/요약·비전) | NOT TESTED | 모델 가중치(12.6GB)가 저장소에 없고, 검증 PC 에서 추론을 하지 않았습니다. 연결 경로와 URL 변경만 PASS | `scripts/restore.sh models --pull` 또는 외부 GPU PC 연결(README 15~17장) |
| L2 | CPU 추론 | 성능 | GPU 가 없으면 qwen3:14b 응답이 매우 느립니다 | GPU PC 를 `OLLAMA_BASE_URL` 로 지정 |
| L3 | Android APK | 구조적 제약 | 서버 주소와 사설 CA 가 빌드 때 고정됩니다. 런타임에 바꾸는 기능은 없습니다 | 서버마다 `android/build-apk.sh` 로 재빌드 |
| L4 | Android 실기기 | NOT TESTED | 이번 검증에 실기기 없음 | — |
| L5 | 그룹 화상(OpenVidu/coturn) | BLOCKED | Windows Docker Desktop 미지원(coturn host network). TURN 은 `VITE_TURN_*` 빌드 변수를 줘야 동작합니다. 주지 않으면 STUN 만 사용 | Linux + 공인 IP + `--media`, TURN 값 주입 후 프론트 재빌드 |
| L6 | 비밀번호 찾기 메일 | 조건부 | SMTP 미설정 시 해당 API 만 503 | `.env` `SMTP_*` |
| L7 | OpenAI·Tavily | 조건부 | 키가 없으면 2·3차 에이전트·전문가·비전 답변·웹 근거가 꺼집니다 | `.env` `OPENAI_API_KEY`, `TAVILY_API_KEY` |
| L8 | FastAPI 학습 데이터 수집(`ai.training_*`) | 미동작 가능 | portable DB 는 Spring JPA 가 만든 46 테이블이라 `ai.*` 6개·`rag.rag_query_log`·`socratic_review_sessions` 가 없습니다. FastAPI 이미지에 asyncpg 가 없다는 기존 분석도 있습니다 | `ops/studybridge/database/init` 스키마(54 테이블) 적용은 별도 검토 |
| L9 | DB 기준 수치 | 차이 설명됨 | 명세서 55 테이블/595 컬럼 → 배포 스키마 54/576(운영 백업 사본 1개 제외) → portable 46 | README 13장 |
| L10 | 백엔드 레지스트리 이미지 | 접근 불가 | `kimdohyen/studybridge-backend:11a5adff` 는 익명 404, 통합 Private 저장소는 401 | 소스 빌드(`-Build`) — 검증 PASS |
| L11 | 공개 frontend 이미지 | 보안 | `kimdohyen/studybridge-frontend:4db38372` 에 운영 TURN 자격증명 포함 | 사용하지 말고 소스 빌드 |
| L12 | 이미지 취약점 | 위험 | FastAPI Critical 24/High 171, 백엔드 Critical 14/High 57(운영과 같은 의존성 고정) | 운영 배포 적합 판정 아님. 의존성 업그레이드는 별도 작업 |
| L13 | GPU 오버레이 | NOT TESTED | config 유효성만 확인 | Linux + NVIDIA Container Toolkit 에서 확인 필요 |
| L14 | 오프라인 설치 | 저장소 밖 | 이미지 tar(8.5GB)는 GitHub 에 없고, 학교 내부 인수인계 패키지에만 있습니다 | `--offline <패키지>/images` |
| L15 | 저장소 이력의 공개 비밀 | 운영 조치 필요 | AWS 키·개인키·TURN·AI 키가 과거 Public 이력에 있습니다(SECURITY_AUDIT §3) | 운영 담당자가 값 교체 |
| L16 | 최신 Android 기능 | 미통합 | `android-main`/`android-features` 의 PDF별 퀴즈 랭킹 등은 portable 백엔드와 짝이 맞지 않아 넣지 않았습니다(ADR-0005) | 서버 변경과 함께 별도 통합 |
| L17 | 라이선스 | 미정 | 저장소에 LICENSE 파일이 없습니다 | 팀·학교가 결정 |
| L19 | DB 복원 대상 | 제약 | `restore.sh db` 는 데이터 없는 새 설치 DB 에만 복원합니다(데이터 있는 DB 는 거부, 의도된 안전장치). 기존 데이터에 합치는(merge) 복원은 지원하지 않습니다 | 새 서버에 설치한 뒤 복원 |
| L20 | 시연 계정 비밀번호 | 제약 | 합성 덤프의 @portable.test 계정 비밀번호는 공개하지 않습니다 | 관리자 화면에서 재설정하거나 새로 가입 |
| L18 | 빌드 재현성 | 참고 | cold build 시간은 이 PC 기준(backend 99초, frontend 25초, fastapi 297초)입니다. 네트워크 속도에 따라 달라집니다 | — |
