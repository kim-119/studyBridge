# SECURITY_ROTATION_PLAN — 기존 운영 인증정보 교체 계획과 서비스 영향도 (2026-12-03)

> **별도 보안 대응 작업입니다.** local-main 인수인계와 독립적으로, 운영 담당자가 승인한 뒤 수행합니다.
> 이 문서를 작성하면서 **어떤 인증정보도 변경·폐기하지 않았습니다.** 비밀값도 적지 않았습니다.
> 노출 목록·최초 커밋: [SECURITY_INCIDENT.md](SECURITY_INCIDENT.md). 아래 "사용처"는 2026-12-03 `origin/main` 코드·워크플로를 실측한 결과입니다.
> 키가 현재 유효한지는 확인하지 않았습니다(유출 키로 외부 호출 금지). 모두 **유효하다고 보고** 계획을 세웠습니다.

> **2026-12-03 결정(AWS 운영 종료 예정, KISS·YAGNI)**: AWS 운영 환경·PEM·authorized_keys·운영 환경변수는 변경하지 않고 재배포도 하지 않는다. 신규 키 발급과 보안 구조 재설계는 하지 않는다.
> AWS 키는 **활성 여부·마지막 사용만 확인**한다(IAM 콘솔 → 사용자 → 보안 자격 증명 → 액세스 키의 상태·마지막 사용, 또는 `aws iam get-access-key-last-used`). 사용하지 않는 활성 키는 비활성화 대상, 운영에서 쓰는 키는 서비스 영향 확인 후 폐기·교체를 결정한다. 같은 유출 파일의 Tavily·OpenAlex 키는 각 서비스에서 폐기하고, DB 비밀번호는 현재 운영 값과 같은지 관리자가 확인한다.
> TURN 은 운영 그룹 화상 영향 때문에 이번에 변경하지 않는다. Git 이력 재작성(git-filter-repo)·force push 는 하지 않는다. 아래 표와 절차는 참고용이다.

## 1. 우선순위와 일정(권장)
| 순서 | 항목 | 긴급도 | 목표 | 예상 서비스 중단 |
|---|---|---|---|---|
| 1 | I-1 AWS 액세스 키 | 긴급 | 당일 | **0분**(키 2개 동시 운용 → 교체) |
| 2 | I-2 PEM 개인키 | 긴급 | 당일 | 0분(서비스), CI 배포만 secret 갱신 전까지 실패 가능 |
| 3 | I-4 운영 TURN 자격증명 | 긴급 | 1~3일 | 화상 연결 일부 실패 가능(새 번들·APK 배포 전까지) |
| 4 | D-1 Drive "제출금지" 폴더 공유 · D-4 Drive TURN 포함 APK 공유 | 긴급 | 당일 | 없음(D-4 APK 를 내려도 학교 서버 사용자는 개별 빌드 APK 로 대체) |
| 5 | I-5 AI_SERVER_API_KEY | 높음 | 1주 | 1~3분(Spring·FastAPI 동시 교체 구간) |
| 6 | I-3 GCP API 키 | 높음 | 1주 | 없음 예상(현재 코드에서 미사용) |
| 7 | I-6 관리자 비밀번호 | 높음 | 당일 | 없음 |

## 2. 항목별 계획
### I-1 AWS 액세스 키 (`fastapi/.env`, 2026-06-11 커밋)
* **사용처(실측)**: Spring `backend/src/main/resources/application.yml`(S3 자료·프로필·APK), FastAPI `app/services/s3_pdf_loader.py`·`app/core/config.py`·`app/api/health_routes.py`, 루트 `docker-compose.yml`. 키는 EC2·ai07 의 서버 비밀 파일(env)로 주입됩니다.
* **절차(무중단)**: IAM 콘솔에서 같은 사용자에 **두 번째 키 발급**(IAM 은 사용자당 2개 허용) → EC2 Spring env·ai07/EC2 FastAPI env 를 새 키로 교체 → 컨테이너·서비스 재기동 → 업로드/다운로드·PDF 추출 확인 → 구 키 **비활성화** → 24시간 이상 오류 없으면 **삭제**.
* **영향도**: 재기동하는 동안 그 서비스만 잠깐 응답 지연. 구 키를 먼저 지우면 파일 업로드·다운로드·PDF 기반 AI 기능 전체가 실패하므로 **순서를 지켜야** 합니다.
* **확인**: CloudTrail 에서 2026-06-11 이후 구 키의 비정상 호출(낯선 IP·리전, `ListBuckets`, IAM 호출)을 확인합니다. 의심 정황이 있으면 사고 보고 절차로 넘깁니다.
* **롤백**: 비활성화한 구 키를 다시 활성화(삭제 전까지 가능).

### I-2 PEM 개인키 (`fastapi/studybridge2026.pem`, 2026-06-08 커밋)
* **사용처**: 파일 이름상 EC2 키페어로 추정됩니다(확인 안 됨). GitHub Actions `cd.yml`·`android-release.yml` 은 secret `EC2_SSH_KEY`·`EC2_HOST`·`EC2_USERNAME` 으로 EC2 에 SSH 접속합니다(실측).
* **절차**: ① 이 PEM 의 공개키 지문을 EC2 `~/.ssh/authorized_keys` 항목과 대조해 용도를 확정합니다. ② 새 키페어를 만들어 공개키를 `authorized_keys` 에 **추가**합니다. ③ GitHub 저장소 secret `EC2_SSH_KEY` 를 새 개인키로 교체합니다. ④ `workflow_dispatch` 로 무해한 작업이 접속되는지 확인합니다(운영 배포를 트리거하지 않는 방법이 없으면 생략하고 수동 SSH 로 확인). ⑤ 구 공개키를 `authorized_keys` 에서 제거합니다. ⑥ AWS 콘솔의 구 키페어를 삭제합니다.
* **영향도**: 서비스 중단은 없습니다. ③ 전에 ⑤를 하면 **CD·Android 릴리스 워크플로가 SSH 실패**합니다. 운영자가 SSH 를 못 하게 되지 않도록 ②를 먼저 합니다.
* **롤백**: ⑤ 전이라면 구 키로 접속할 수 있습니다.

### I-3 GCP(Google) API 키 ×2 (`fastapi/main.py`, 2026-05-27 커밋, 2026-05-28 삭제)
* **사용처(실측)**: 현재 main 에서 Google API 를 호출하는 코드가 없습니다(`fastapi/app/vision/redaction.py` 에는 키 형식을 가리는 정규식만 있음). 2026-05 프로토타입에서만 썼던 것으로 보입니다.
* **절차**: Google Cloud 콘솔 → API 및 서비스 → 사용자 인증 정보 → 해당 키의 사용량 그래프 확인 → **삭제**(재생성 불필요). 계속 써야 한다면 새 키에 API·IP 제한을 겁니다.
* **영향도**: 없을 것으로 예상합니다. 삭제한 뒤 운영 로그에서 Google API 401/403 이 생기는지 하루 정도 관찰합니다.

### I-4 운영 TURN(coturn) 장기 자격증명 (`frontend/src/components/StudyRoom.jsx`·`utils/webrtc/iceServers.js`, 2026-06-24~)
* **사용처(실측)**: 웹 번들(StudyRoom, iceServers), Android 앱 번들(같은 frontend 에서 빌드), 루트 `docker-compose.yml` 의 coturn·KMS 설정. 공개 Docker 이미지 `kimdohyen/studybridge-frontend:4db38372` 와 기존 APK 에도 들어 있습니다.
* **절차(권장: 구조 개선과 함께)**:
  1. coturn 을 `--use-auth-secret --static-auth-secret=<새 비밀>` 방식으로 바꾸고, Spring 에 시간제한 자격증명 발급 API 를 추가합니다(설계: `ops/studybridge/docs/TURN_CREDENTIAL_REMEDIATION.md`). 프론트는 이 API 값을 우선 쓰고(`resolveIceServers` 가 이미 서버 발급값을 우선함), 하드코딩 값은 제거합니다(local-main 은 이미 제거함).
  2. 새 웹 번들 배포 → 새 APK 릴리스(`android-release`) → coturn 비밀 교체.
  3. 공개 이미지 `kimdohyen/studybridge-frontend:4db38372` 는 Docker Hub 에서 비공개로 돌리거나 삭제합니다(이미 받아 간 사본은 회수할 수 없으므로 교체가 필수입니다).
* **빠른 임시 조치**: coturn 비밀번호만 바꾸고 웹 번들의 상수를 같이 바꿔 재배포합니다. 다만 새 값도 번들에 공개되므로 근본 해결이 아닙니다.
* **영향도**: 교체 순간부터 **구 번들을 연 브라우저와 구 APK 사용자는 TURN 릴리스를 못 씁니다**. 같은 네트워크나 NAT 이 단순한 환경에서는 STUN/host 후보로 연결되지만, 학교·모바일망처럼 대칭 NAT 뒤에 있으면 그룹 화상이 끊기거나 연결되지 않을 수 있습니다. 공지 후 사용자가 적은 시간대에 진행하고, APK 는 강제 업데이트(`forceUpdate`) 여부를 결정해야 합니다.

### I-5 AI_SERVER_API_KEY (Spring ↔ FastAPI)
* **사용처(실측)**: Spring 의 FastAPI 호출 클라이언트 8곳(`FastApiSemanticGraphUpstream`, `MindmapSemanticGraphService`, `PdfExtractionService`, `RagIngestService`, `SemanticGraphUpstream`, `StudyJournalValidationClient`, `VisionUpstreamClient`, `AdaptivePlannerClient`)과 FastAPI(ai07 primary, EC2 secondary)의 인증 검사.
* **절차**: ① 운영 값이 문서에 노출된 값과 같은지 운영 서버에서 확인합니다(값을 출력하지 말고 해시로 비교). 같지 않으면 교체할 필요가 없습니다. ② 같다면 새 값을 만들어 FastAPI(primary·secondary)와 Spring env 를 **같은 작업 창**에서 바꾸고 순서대로 재기동합니다(FastAPI → Spring).
* **영향도**: 두 쪽 값이 다른 동안(보통 1~3분) Spring→FastAPI 호출이 401 이 되어 **학습메이트·요약·퀴즈·마인드맵·비전·플래너 AI 기능이 503** 이 됩니다. 일반 기능(회원·자료·게시판·그룹)에는 영향이 없습니다. 무중단으로 하려면 FastAPI 가 키 2개를 동시에 받도록 코드를 고쳐야 합니다(현재는 단일 키).

### I-6 관리자 비밀번호
* **절차**: `ops/portable/SECURITY_ROTATION.md` §2 그대로(웹에서 변경하면 그 계정의 모든 refresh 세션이 폐기됨). 체험 계정 test1~4 도 정지하거나 비밀번호를 바꿉니다.
* **영향도**: 관리자 재로그인만 필요합니다.

### D-1 Google Drive 링크 공유 폴더
* **조치**: "97_민감정보_분리_제출금지" 폴더의 링크 공유를 해제하거나, 공유하지 않는 위치로 옮깁니다. `full_backup.sql`·`studybridge.dump`·jsonl 사본은 가명처리가 완전한지 검수한 뒤 공유를 유지할지 결정합니다. main README 의 Drive 링크는 이 정리가 끝난 뒤 유지 여부를 결정합니다.
* **영향도**: 없습니다(제출용 자료 접근 범위만 바뀜).
* 이번 작업에서는 Drive 공유 설정을 **바꾸지 않았습니다**(사용자 지시: 기존 공유 권한 유지).

## 3. 공통 사후 확인
1. 교체 후 운영 서버의 env 파일·GitHub secrets·CI 로그를 gitleaks 로 다시 검사합니다(값 출력 금지).
2. 구 값으로 접근을 시도하는 로그(S3 AccessDenied, coturn 401, FastAPI 401)를 1주일 모니터링합니다.
3. 결과를 SECURITY_INCIDENT.md 의 각 항목에 "교체 완료일·담당자"로 기록합니다.
