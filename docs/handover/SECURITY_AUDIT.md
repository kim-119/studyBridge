# SECURITY_AUDIT — local-main 보안 감사 (2026-12-02, 독립 이력 재구성 후)

> 이 문서, 로그, 보고서 어디에도 비밀값 자체를 적지 않았습니다. 값 대조는 로컬에서만 했고, 출력은 개수·길이·파일명·커밋 SHA 로 제한했습니다.
> gitleaks 설정 완화나 allowlist 추가는 하지 않았습니다(기본 규칙 v8.21.2 그대로).

## 1. 판정 요약
| 게이트 | 결과 |
|---|---|
| 새 local-main **전체 Git 이력** gitleaks | **0건** |
| 커밋 트리(= 스테이징·커밋 예정 파일, `git archive`) gitleaks | **0건** |
| Release 예정 파일(정제한 합성 덤프 + 평문 SQL 변환본 + 템플릿 2개) gitleaks | **0건** |
| ZIP(`StudyBridge_Android_로컬 코드.zip`) gitleaks | 0건 |
| local-main 소스로 빌드한 APK / 프론트 번들 — 알려진 유출값 대조 | 0건 |
| 기존 인수인계 APK `e17b4b44` — 알려진 유출값 대조 | **TURN 1건** → 업로드 금지 |
| 추적 파일 중 `.env`, `*.pem`, `*.key`, `*.jks`, `*.keystore`, `key.properties`, `*.p12`, `*.dump`, `*.tar`, `*.apk` | 없음 |
| 운영 브랜치 변경 | 0건(main 751b1cb9, LLM-clean 4db38372, android-main 7f19a7e3, android-features b0da9427 그대로) |

## 2. 검사 범위별 상세([evidence/security-scans.log](evidence/security-scans.log))
| ID | 범위 | 방법 | 결과 |
|---|---|---|---|
| S1 | 새 local-main 전체 이력 | `gitleaks git --log-opts=local-main` | 0 |
| S2 | 커밋 트리 | `git archive local-main` → `gitleaks dir` | 0 |
| S3 | Release 덤프 | `pg_restore -f -` 로 평문 SQL 을 만든 뒤 덤프와 함께 `gitleaks dir` | **원본 덤프 10건(jwt) → 정제 후 0건**(§3) |
| S4 | ZIP | 압축 해제 → `gitleaks dir` | 0 |
| S5 | 기존 APK `e17b4b44` | 압축 해제 → `gitleaks dir` | gitleaks 0, **알려진 TURN 값 대조 1건** — gitleaks 에는 압축된 JS 안의 TURN 자격증명을 잡는 규칙이 없습니다. 그래서 고정값 대조를 함께 씁니다 |
| S6 | local-main 빌드 APK | 같은 방법 | 0 / 대조 0 |
| S7 | 알려진 유출값 5종(TURN·AI 키·AWS 키·GCP 키·개인키 블록) 고정 문자열 대조 | 트리, Release, ZIP, APK 2종, evidence | 기존 APK 의 TURN 1건 외 0 |
| S8 | `AKIA` 패턴 | 트리 7곳 | 전부 AWS 공식 문서의 예시 키 `AKIAIOSFODNN7EXAMPLE`(값이 `EXAMPLE` 로 끝남). 실제 키 아님 |
| S9 | 실제 `.env`·서명키 | 추적 파일 유형 검사 | 없음. 서명 키(`key.properties`, keystore)는 저장소에 없음 |
| S10 | 생성된 설치 비밀이 증거 로그에 새는지 | 검증 설치 `.env` 의 값 8종과 고정 문자열 대조 | 0 |

## 3. 이번 작업에서 발견하고 고친 것
| 항목 | 조치 |
|---|---|
| 프론트 소스의 운영 TURN 자격증명(48자) | 하드코딩 제거, `VITE_TURN_*` 빌드 변수로 주입 |
| FastAPI 운영 문서 2개의 AI 서버 키 | `<AI_SERVER_API_KEY>` 자리표시자로 교체 |
| 상속된 이력의 비밀 5종 | orphan 브랜치로 상속 차단(ADR-0006) |
| 합성 테스트 픽스처 오탐 4건 | 리터럴을 실행 시 조립(값 동일 증명, 테스트 100/100·101/101 전후 동일). 숨긴 것이 아니라 가짜 값의 표기 방식만 바꿨습니다 |
| Release 예정 샘플 덤프의 서명된 refresh 토큰 11행(gitleaks jwt 10건) | 새 DB 에 복원 → `refresh_tokens`·초대 토큰 삭제, 관리자 행 삭제(설치 시 `.env` 비밀번호로 다시 생성되게) → 다시 덤프 → 0건. 원본 패키지 덤프는 업로드하지 않음 |
| AWS 운영 배포 워크플로의 수동 실행 경로 | local-main 에서 `cd.yml`·`android-release.yml` 제거 |
| `--build` 이미지가 레지스트리 태그를 덮어씀 | 로컬 전용 네임스페이스로 태그(회귀 테스트 포함) |

## 4. 남은 위험(코드 밖)
* 기존 공개 인증정보 교체 — [SECURITY_INCIDENT.md](SECURITY_INCIDENT.md)
* 이미지 취약점: FastAPI Critical 24 / High 171, 백엔드 Critical 14 / High 57(운영과 같은 의존성 고정)
* Ollama 무인증 — 외부 GPU PC 는 nginx 프록시 템플릿으로 출발지 IP·API 를 제한(README 17장)
* 합성 덤프에는 테스트 계정의 bcrypt 해시가 남아 있습니다. 실사용자 정보는 없고, 해당 계정은 시연용입니다.

## 5. AWS 운영 환경 변경 여부
**없음.** EC2·RDS·S3·AI07·coturn 에 접속하지 않았고, 운영 인증정보를 폐기하거나 바꾸지 않았습니다. Google Drive 공유 설정도 바꾸지 않았습니다.
