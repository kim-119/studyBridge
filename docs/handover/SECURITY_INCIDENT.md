# SECURITY_INCIDENT — 기존 공개 인증정보·정보 노출 대응 목록 (2026-12-02)

> 분류: **별도 보안 사고 대응 항목.** local-main 작업과 별개로, 운영 담당자가 처리해야 합니다.
> 이 작업에서는 어떤 인증정보도 폐기·변경하지 않았습니다(권한 밖, 운영 영향).
> 유효성(현재 활성 여부)은 **확인하지 않았습니다.** 유출된 키로 외부 서비스를 호출하는 것 자체가 부적절하기 때문입니다. 따라서 모두 **활성으로 간주하고 긴급 교체**를 권고합니다.
> 이미 공개된 이력이라는 이유로 위험이 없다고 판단하지 않습니다. 공개 저장소는 복제·캐시·검색되며, 값을 교체하기 전까지 계속 유효합니다.

## 1. GitHub Public 저장소(origin/main 이력)의 인증정보
| # | 종류 | 최초 검출 커밋(날짜) | 위치 | 현재 main 트리 | 영향 범위 | 교체·폐기 방법 | 긴급도 |
|---|---|---|---|---|---|---|---|
| I-1 | **AWS 액세스 키**(+ 같은 파일의 Tavily·OpenAlex API 키, DB 비밀번호·DB 접속 URL) | `ff9b7999`(2026-06-11) | `fastapi/.env` | 없음(`577b8a6f` 에서 삭제, 이력에 남음) | 해당 IAM 사용자 권한 전체(S3 객체 읽기·쓰기·삭제 등), 과금 | IAM 콘솔 → 해당 액세스 키 **비활성화 → 새 키 발급 → 서버 비밀 파일 교체 → 기존 키 삭제**. CloudTrail 에서 2026-06-11 이후 비정상 사용 확인 | **긴급** |
| I-2 | **개인키(PEM)** | `57a32a2f`(2026-06-08) | `fastapi/studybridge2026.pem` | 없음(`577b8a6f` 삭제) | EC2 키페어라면 해당 인스턴스 SSH 접근 | EC2 키페어면 새 키페어 생성 → `~/.ssh/authorized_keys` 교체 → 구 키 제거. 다른 용도면 해당 인증서·키 폐기 | **긴급** |
| I-3 | GCP(Google) API 키 ×2 | `ec84714d`(2026-05-27) | `fastapi/main.py` | 없음(`626e2c76` 삭제) | 해당 키에 허용된 Google API 사용·과금 | Google Cloud 콘솔 → 사용자 인증 정보 → 키 삭제 또는 재생성 + API·리퍼러 제한 | 높음 |
| I-4 | 운영 TURN(coturn) 장기 자격증명 | `b72a4830`(2026-06-24) | `frontend/src/components/StudyRoom.jsx`, `frontend/src/utils/webrtc/iceServers.js` | **있음** | 누구나 운영 TURN 을 릴레이로 사용(대역폭·과금·남용) | coturn 비밀번호 교체 + 시간제한 자격증명(`--use-auth-secret`, Spring 발급) 구조로 전환 — `ops/studybridge/docs/TURN_CREDENTIAL_REMEDIATION.md`. 공개 frontend 이미지(`kimdohyen/studybridge-frontend:4db38372`)와 운영 APK 에도 포함 | **긴급** |
| I-5 | AI 서버 키(`AI_SERVER_API_KEY`, Spring↔FastAPI) | 2026-06 커밋들(`57a32a2f` 등) | `fastapi/AI_MANUAL_CHECKLIST.md`, `fastapi/SERVER_RUN_COMMANDS.txt`(main 이 `3be12073` 에서 `.env.example` 에서만 제거) | **있음** | 운영 키가 같다면 누구나 FastAPI 내부 API 호출 | 운영 값과 같은지 확인 → 같으면 Spring·FastAPI 양쪽 동시 교체 | 높음 |
| I-6 | 관리자 기본 비밀번호 등(기존 기록) | 이전 감사 | `AdminInitializer.java` 등 | 수정 배포 필요 | 관리자 탈취 | `ops/portable/SECURITY_ROTATION.md` 절차 | 높음 |

## 2. 링크 공유된 Google Drive 폴더
* 대상: main README 가 링크하는 "2026_캡스톤_별이다섯개_최종 산출물" 폴더. 공개 여부 `UNLISTED` = **링크가 있는 누구나 열람 가능**(Drive API 메타데이터로 확인)
| # | 내용 | 확인 결과 | 위험 | 권고 |
|---|---|---|---|---|
| D-1 | `97_민감정보_분리_제출금지/SOURCE_ANALYSIS.md` | **운영 RDS 엔드포인트 호스트명과 DB 사용자명** 포함(비밀번호 없음). GitHub 이력에는 이 호스트명이 없음 | 공격 대상 정보 노출. RDS 가 퍼블릭 접근 가능하고 비밀번호가 약하면 위험 | 폴더 이름("제출금지")과 맞게 **공유 해제 또는 비공개 폴더로 이동**. RDS 퍼블릭 접근 비활성화·보안그룹 확인 |
| D-2 | `full_backup.sql`(15MB)·`studybridge.dump`(5.7MB) 사본 여러 개 | 로컬 동일 크기 파일 대조 결과: 이메일 102개가 전부 `@example.invalid`, JWT 0, bcrypt 0 → **가명처리본으로 판단**. Drive 원본 자체는 열어 보지 않음 | 가명처리가 완전한지(이름·전화·자유 텍스트)는 확인하지 않음 | 공개 유지 전 가명처리 검수 |
| D-3 | `public.materials_backup_planner_pollution_20260623.jsonl` | 운영 장애 대응 사본 export | 운영 데이터 일부일 수 있음 | 내용 검수 후 공유 범위 결정 |
| D-4 | `StudyBridge 소스코드/로컬 전용 APK.apk`(19,218,583 B, 2026-12-02 업로드) | 로컬 사본(`Downloads\로컬 전용 APK.apk`, 같은 크기·SHA-256 접두 `371ef3dee6b3d39c`)을 분해해 확인: **운영 TURN 자격증명 포함**, 학교 서버 `https://10.30.4.166:8443` 고정(런타임 주소 입력 패치 빌드). 공개 여부 `UNLISTED` | I-4 와 같은 TURN 남용 위험이 Drive 경로로도 열려 있음 | **공유 해제 또는 삭제**(소유자). 2026-12-03 Notion 의 다운로드 링크는 제거함. Drive 파일·권한은 변경하지 않음(커넥터 권한 없음 + 공유 권한 유지 지시) |
| D-5 | `StudyBridge 소스코드/StudyBridge_도커 파일들.zip`(1.31GB) | **내부 미검증**(로컬 사본 없음, 용량 때문에 받지 않음). frontend 이미지 tar 가 들어 있다면 TURN 자격증명이 포함됐을 수 있음 | 미확인 | 내용 확인 후 공유 범위 결정 |
→ 이 이유로 **local-main README 에는 이 Drive 링크를 넣지 않았습니다.** 검수와 공유 범위 정리가 끝나면 추가하세요.

## 3. 이번에 저장소 밖에서 발견한 산출물
* 인수인계 패키지 APK(`StudyBridge-portable-e17b4b44.apk`)와 frontend 이미지 tar 에 I-4 의 TURN 자격증명이 있습니다 → 공개 업로드 금지
* 인수인계 패키지 샘플 덤프에 서명된 refresh 토큰 11행이 있습니다(합성 계정) → Release 에는 정제본만 업로드

## 4. 처리 순서 제안
> 항목별 절차·서비스 영향도·롤백: [SECURITY_ROTATION_PLAN.md](SECURITY_ROTATION_PLAN.md)

1. I-1, I-2, I-4 교체(당일)
2. D-1 공유 해제
3. I-3, I-5, I-6
4. 교체한 뒤 gitleaks 로 운영 서버 설정 파일과 CI secrets 를 재점검
