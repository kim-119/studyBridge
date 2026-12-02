# AWS·학교 서버 의존성 제거

| 기존(운영) | 독립 배포(이 패키지) | 방법 | 검증 |
|---|---|---|---|
| AWS RDS PostgreSQL 16.14 | `database` 컨테이너(PostgreSQL 16 + pgvector 0.8.2) | 운영 구조 덤프 기반 초기화 SQL(데이터 없음) | DB 54 테이블·FK 48, Spring 스키마 무변경(PASS) |
| AWS S3(자료·프로필·PDF·APK 메타데이터) | `minio` 컨테이너(S3 API 호환) | Spring `AWS_S3_ENDPOINT`/`AWS_S3_PUBLIC_ENDPOINT`, FastAPI `AWS_ENDPOINT_URL_S3` | 업로드·presigned 다운로드·서명 변조 403·권한·삭제(PASS) |
| EC2(Spring·React·nginx·Redis) | 이 Docker 호스트(Windows Docker Desktop 또는 Linux) | 한 compose 프로젝트 | 전체 기동·재생성·영속성(PASS) |
| ai07 GPU 서버 + SSH 터널(FastAPI·Ollama) | FastAPI 컨테이너 + **외부 AI 엔드포인트 설정** | `.env` AI_TEXT_BASE_URL 등 | 연결 설정 PASS(스텁), 추론 NOT TESTED |
| 도메인·공인 인증서(studybridge.co.kr) | 사설 CA + 서버 IP(`SB_PUBLIC_HOST`) | `scripts/tls/gen-certs.sh`(이미지 안 openssl) | HTTPS 인증서 검증(PASS) |
| AWS 자격증명 | 없음(MinIO 앱 전용 사용자 = 설치 시 생성) | `S3_ACCESS_KEY/SECRET` | `AWS_EC2_METADATA_DISABLED=true` |

## 여전히 외부 서비스가 필요한 기능(명시적 의존성)
| 기능 | 필요 | 없을 때 |
|---|---|---|
| AI 답변·요약·퀴즈·비전 | 외부 AI 서버(Ollama 호환 + 모델) | 해당 기능 불가 |
| 2·3차 에이전트·전문가·비전 답변 | OpenAI API 키 | 해당 단계 생략/불가 |
| 웹 근거 검색 | Tavily API 키 | 근거 검색 생략 |
| 비밀번호 찾기 메일 | SMTP(예: Gmail 앱 비밀번호) | 해당 API 503 MAIL_NOT_CONFIGURED |
| 그룹 화상 | Linux 서버 + 공인 IP + TURN(coturn) | BLOCKED(Windows) |
| 운영 데이터 이전 | 운영 담당 승인 + 운영 DB 덤프·S3 접근 | 새 설치(빈 DB)로 시작 |

학교 EC2·ai07·RDS·S3 의 실제 운영 설정은 이 작업에서 **변경하지 않았다**.
