# ADR-0005 — `local-main` 브랜치의 기반 커밋과 통합 방식

* 상태: 채택 (2026-12-02)
* 관련: `ops/studybridge/docs/adr/0001~0004`(Portable Docker·MinIO·TLS·통합 Compose)

## 배경
졸업작품 인수인계를 위해 AWS(EC2·RDS·S3)와 학교 AI07 서버 없이 실행되는 브랜치가 필요하다.
`main`은 AWS 운영 버전으로 유지해야 하므로 별도의 장기 브랜치 `local-main`을 만든다.

## 후보와 실제 Git 이력(2026-12-02 `git fetch --all` 기준)
| 브랜치 | 최종 커밋 | 관계 |
|---|---|---|
| `origin/main` | `751b1cb9` (2026-11-26) | 운영 기준 `4db38372`(LLM-clean, PR #118)를 포함, 문서 커밋 추가 |
| `origin/feature/portable-docker` | `424bb534` (2026-12-01) | `4db38372` 위 14커밋(`e7573f8d` Phase 1–4 → MinIO·HTTPS·Android 연동·보안 수정) |
| `origin/feature/studybridge-unified` | `48b000b5` (2026-12-02) | `portable-docker`의 `b2286afb` 시점에서 갈라진 후속 1커밋(`ops/studybridge` 통합 Compose·DB 초기화 SQL). **portable-docker 의 마지막 4커밋은 포함하지 않음**(`git merge-base --is-ancestor` 실측) |
| `origin/feature/android-portable` | `e17b4b44` (2026-12-01) | `main`(`0e626b26`) 위 1커밋. Portable 빌드 타입과 사설 CA 신뢰. 인수인계 APK가 이 커밋에서 빌드됨 |

## 결정
1. **기반은 `origin/main`(`751b1cb9`)으로 한다.** 운영 기준 커밋 `4db38372`와 이후 정리 커밋(백업 파일 삭제, README)을 모두 포함하는 가장 최신의 검증된 운영 이력이다.
2. `feature/studybridge-unified`를 `--no-ff` merge한다(충돌 없음). 처음에는 이 브랜치가 `portable-docker`를 모두 포함한다고 판단했지만, 검증 중 마지막 4커밋(`984fce24..424bb534`: 백업·복원·모델 스크립트 수정 등)이 빠져 있음을 확인했다. 그래서 `feature/portable-docker`도 별도로 merge했다(`cc4d1a2d`, 충돌 없음). merge 커밋 `5c7de022`의 메시지에 적힌 "(portable-docker + unified compose)"는 이 판단 착오를 반영한 표현이다(이력을 재작성하지 않으므로 그대로 둔다).
3. `feature/android-portable`을 `--no-ff` merge한다(충돌 없음). Android 소스는 인수인계 APK와 같은 커밋 계열로 맞춘다.
4. 강제 병합, cherry-pick, 이력 재작성은 하지 않는다. 모든 통합 커밋은 원격에 이미 있는 커밋을 merge한 것이다.
5. local-main에만 들어가는 변경은 아래와 같다.
   * 프론트엔드에 하드코딩된 운영 TURN 자격증명을 제거하고 빌드 시 Vite 환경변수로 받는다(보안).
   * `OLLAMA_BASE_URL`·`VISION_OLLAMA_BASE_URL`을 환경변수로 바꿀 수 있게 하고, 호스트 Ollama용 `compose.host-ai.yaml` 오버레이를 추가한다.
   * 루트 README와 `docs/` 인수인계 문서를 local 버전에 맞게 고친다.

## 통합하지 않은 것(의도적)
* `android-main`·`android-features` 계열의 최신 Android 기능(예: PDF별 퀴즈 랭킹)은 서버 쪽 변경(`feature/material-quiz-ranking` 등)이 portable 백엔드에 없다. 넣으면 앱과 서버가 서로 맞지 않으므로 이번에는 통합하지 않는다.
* 리뷰 전용 Draft PR(#116, #117, #119, #120)의 브랜치. 각 PR 제목에 "머지 금지"가 명시되어 있다.

## 결과
* `main`과 운영 AWS 환경은 바뀌지 않는다.
* 신규 개발자는 `git clone -b local-main`으로 받아 `ops/portable`(소스 빌드) 또는 `ops/studybridge`(이미지 패키지) 경로로 설치한다.
* 실행 가능 여부와 제약은 `docs/handover/DEPLOYMENT_VALIDATION.md`와 `KNOWN_LIMITATIONS.md`에 실측 결과로 기록한다.
