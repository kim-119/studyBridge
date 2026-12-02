# RELEASE_MANIFEST — `local-v1.0.1`(현행) / `local-v1.0.0`

| 태그 | 대상 커밋 | 상태 |
|---|---|---|
| **`local-v1.0.1`** | 이 문서를 포함한 local-main 커밋(`restore.sh` 새 설치 복원 수정 `e52a0e11` 포함) | **현행** — README 링크 대상 |
| `local-v1.0.0` | `08431cf6` | 보존(태그를 덮어쓰지 않음). 이 커밋의 `restore.sh db` 는 설치 직후 DB 를 거부하는 결함(D5)이 있어, Release 설명에 v1.0.1 로 안내를 추가함 |
두 Release 의 Asset 4개는 같은 파일입니다(SHA-256 동일).


* 제목: **StudyBridge Local v1.0.0 — Portable & Standalone Edition**
* 태그: `local-v1.0.0` → **`08431cf6041fe1172dacac5bdd5d4ee76c526482`**(push 후 보안 게이트를 통과한 local-main 커밋. 생성 전 같은 태그·Release 없음 확인)
* URL: https://github.com/kim-119/studyBridge/releases/tag/local-v1.0.0 (2026-12-02 생성, 정식 Release — draft·prerelease 아님)
* 다운로드 검증(V36): GitHub 에서 받은 덤프가 `sha256sum -c SHA256SUMS` 로 OK
* 모든 Asset 은 gitleaks 0건, 알려진 유출값 대조 0건입니다(SECURITY_AUDIT S3·S7).

## Asset
| 파일 | 크기 | SHA-256 | 내용 |
|---|---|---|---|
| `studybridge-sample-synthetic.dump` | 190,765 B | `0ef6b9146f8dff1e90a59e5f9ee39634e704c155ee0b2807dc42e3b9147b41fa` | 합성 시연 DB(`pg_dump -Fc`). 테스트 계정 14개(@portable.test)와 자료·플래너·게시글·그룹·채팅 등. **refresh/초대 토큰과 관리자 행은 제거**함 |
| `portable.env.example` | — | `4a588b525f22fcf1038da0567e3d4675fe5b76a3b9f67374b575226fd312ec71` | `ops/portable/.env.example` 사본(비밀은 빈 값/`change-me`) |
| `studybridge-ai-lan.conf.example` | — | `6ee442dc6a12bf5a6a9b2e848bb3ddd3e9ea808cc9cef70521c25eb1e3655ff9` | 외부 GPU PC 용 nginx 프록시 템플릿 |
| `SHA256SUMS` | — | — | 위 3개 파일 체크섬(`sha256sum -c SHA256SUMS`) |

## 의도적으로 넣지 않은 것
| 항목 | 이유 | 대안 |
|---|---|---|
| Local APK | ① Portable APK 는 서버 주소·사설 CA 가 빌드 때 고정되어 다른 서버에서 동작하지 않습니다(실측). ② 기존 참고 APK(`e17b4b44`)에는 운영 TURN 자격증명이 있습니다(S5/S7). ③ local-main 으로 빌드한 검증용 APK 는 검증 PC 의 `127.0.0.1` 과 CA 전용입니다 | README 19·20장 — 각자 서버에서 `ops/portable/android/build-apk.sh` 로 빌드(검증 V24 PASS) |
| Docker 이미지 tar | ollama tar 가 2 GiB 한도 초과(3.74 / 3.14 GiB), frontend tar 에 TURN 자격증명 포함 | 소스 빌드(`install -Build`, V04~V06 PASS). 오프라인 tar 는 학교 내부 패키지 |
| 원본 샘플 덤프(`db-postgres.dump`) | 서명된 refresh 토큰 11행(gitleaks jwt 10건) | 정제본으로 대체 |
| 운영 DB 덤프 | 실사용자 개인정보 | 학교 내부 승인 절차 |
| 설치·사용 매뉴얼 PDF | 68MB·27MB 이고, 화면 캡처 안의 민감정보를 검수하지 않았습니다 | 저장소 README·`ops/portable/*_MANUAL_NOTES.md` |
