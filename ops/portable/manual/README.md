# 매뉴얼 반영 자료 (manual-materials)

설치 매뉴얼·사용 매뉴얼 PDF 를 고칠 때 쓰는 **실측 자료 묶음**입니다. 기존 PDF 는 수정하지 않았습니다.
* 명령은 모두 실제로 실행했고, 실행 결과는 `install/evidence/*.log`(명령·종료코드·출력, 비밀 마스킹)에 있습니다.
* 화면은 실제 Android 에뮬레이터(Pixel_10, Android 16 / API 36.1)에서 Portable APK 로 찍은 것만 넣었습니다. **웹 브라우저 화면 캡처는 없습니다**(필요하면 실제 접속해 촬영 — 임의 생성 금지).

| 폴더 | 내용 | 반영 대상 |
|---|---|---|
| `install/INSTALL_MANUAL_NOTES.md` | 요구사항, 오프라인 설치, DB·파일 복원, TLS, 서버 IP 변경, 모델 설치, APK 빌드, 화상(Linux), 백업·장애 복구 — 절별 명령과 증빙 ID | 설치 매뉴얼 |
| `install/evidence/` | 실제 실행 로그. S11 패키지로 새 설치(포트 충돌 안내 → 재설치 → API 25 PASS → 관리자 확인), S9·S14 이미지 백업·무결성, S4 서버 IP 변경, S15 모델 설치 스크립트(가짜 백업으로 경로 검증), P11 오프라인 격리 복원, S13 패키지 조립 | 설치 매뉴얼 본문 캡처 대용·부록 |
| `usage/USER_MANUAL_NOTES.md` | 기능별 사용법과 실행 조건(모델·GPU·외부 서비스 필요 여부) | 사용 매뉴얼 |
| `usage/screenshots/screenshots-sec/` | **최종 코드(보안 수정 후) 화면 — 매뉴얼에 권장** | 사용 매뉴얼 |
| `usage/screenshots/screenshots/`, `screenshots-newip/` | 보안 수정 전 화면, 서버 주소 변경 후 같은 화면(주소 변경 절 근거) | 참고 |
| `config/` | `.env.example`, `compose*.yaml`, `nginx/*.template`, `android-profiles/*.env`, `MODEL_MANIFEST.json`, FastAPI env 예시, APK `build-info.json` 예 — 비밀값 없음 | 설치 매뉴얼 부록(설정 파일) |

## 화면 번호 ↔ 매뉴얼 항목
| 파일 | 화면 | 사용 매뉴얼 항목 |
|---|---|---|
| 01-register-empty.png / 02-register-filled.png | 회원가입(빈 화면 / 입력) | 회원가입 |
| 03-login-filled.png | 로그인 | 로그인 |
| 04-home.png | 홈 | 첫 화면 |
| 05-home-after-restart.png | 앱을 완전히 종료 후 다시 열었을 때 로그인 유지 | 로그인 유지 |
| 06-archive.png / 07-material-detail.png | 자료보관함 목록 / 자료 상세(PDF 미리보기) | 자료보관함·파일 |
| 08-mypage.png | 마이페이지 | 계정 |
| 09-planner-user-tab.png | 학습 플래너(사용자 플래너 탭) | 학습 플래너 |
| 10-group-detail.png | 그룹스터디 상세·채팅 | 그룹스터디 |
| 11-report.png | 학습 리포트 | 학습 리포트 |
| 12-knowledge-web-post.png | 웹에서 쓴 게시글이 앱에 표시(웹↔앱 동기화) | 게시판 |
`webview-e2e.json` 은 같은 화면을 자동으로 확인한 결과(16/16)입니다.
