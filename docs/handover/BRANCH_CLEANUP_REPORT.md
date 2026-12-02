# BRANCH_CLEANUP_REPORT — 브랜치 정리 (2026-12-02)

## 결과: **원격 7개 삭제 완료**(2026-12-02, local-main push·V30 검증 이후) — 원격 브랜치 30 → 23, 로컬 브랜치 변경 0
삭제 직전에 조건을 브랜치마다 다시 확인했습니다([evidence/cleanup-precheck.txt](evidence/cleanup-precheck.txt)): main 조상 여부 Y, main 밖 커밋 0, 열린 PR 0, 워크플로 트리거 0, `.github`·`scripts`·`ops` 참조 0(main·LLM-clean·android-main·android-features·local-main 기준), 백업 bundle 에 SHA 존재.
삭제는 `git push origin --delete <브랜치>` 로만 했습니다(force·`branch -D` 없음). 이후 열린 PR 4개, 기본 브랜치 `main`, Actions(새 실행 0)가 그대로임을 확인했습니다. 전후 목록: [evidence/branches-before-after.txt](evidence/branches-before-after.txt).
로컬 브랜치 7개(`main`, `android-features`, `feature/android-pdf-quiz-ranking-finalize`, `feature/android-screenshare-port`, `feature/planner-remove-detail-tabs`, `local-main`, `backup/local-main-merged-20261202`)는 삭제된 원격 7개와 대응하는 것이 없어 그대로 두었습니다.

## 1. 삭제 후보(DELETE, 7개) — main 에 완전히 병합, 고유 커밋 0, CI 트리거 아님, 열린 PR 없음, CI·스크립트·ops 참조 0건
> `fastapi` 는 처음에 후보였지만 `ci.yml` 의 push 트리거 브랜치로 확인돼 KEEP 으로 바꿨습니다.
| 브랜치 | 위치 | 최종 SHA | 최종일 | 병합 대상 | 고유 커밋 | 삭제 근거 | 복구 방법 |
|---|---|---|---|---|---|---|---|
| `integration/llm-clean-to-main` | 원격 | 711f7003 | 2026-11-18 | main(PR #121) | 0 | 통합용 임시 브랜치, main 조상 | `git push origin 711f7003:refs/heads/integration/llm-clean-to-main` |
| `feature/hotfix-inquiry-password-reset` | 원격 | 87e973b8 | 2026-11-04 | main(PR #118) | 0 | 핫픽스 병합 완료 | `git push origin 87e973b8:refs/heads/feature/hotfix-inquiry-password-reset` |
| `feature/ai-gateway-scheduler` | 원격 | 2c4ef951 | 2026-10-28 | main | 0 | 병합 완료 | `git push origin 2c4ef951:refs/heads/feature/ai-gateway-scheduler` |
| `feature/exhibit-test-accounts` | 원격 | 13dae5e4 | 2026-10-28 | main | 0 | 병합 완료 | `git push origin 13dae5e4:refs/heads/feature/exhibit-test-accounts` |
| `feature/material-quiz-ranking` | 원격 | 1f19e937 | 2026-10-28 | main | 0 | 병합 완료 | `git push origin 1f19e937:refs/heads/feature/material-quiz-ranking` |
| `feature/timer-sync-legacy-archive-cleanup` | 원격 | c005e291 | 2026-10-28 | main | 0 | 병합 완료 | `git push origin c005e291:refs/heads/feature/timer-sync-legacy-archive-cleanup` |
| `features/utopia` | 원격 | b2b7040c | 2026-05-28 | main | 0 | 초기 실험 브랜치, 병합 완료 | `git push origin b2b7040c:refs/heads/features/utopia` |

모든 SHA 는 백업 bundle(`C:\Users\YJU\StudyBridge-Backups\pre-local-main-20261202\studybridge-pre-local-main-backup.bundle`)에도 있습니다(`git bundle list-heads` 로 확인). 원격 객체가 정리된 뒤라면 `git fetch <bundle> refs/remotes/origin/<브랜치>:refs/heads/<브랜치>` 로 받은 다음 위의 push 명령을 실행하면 됩니다.

## 2. 보존(KEEP) — 이유
* `main`(기본·AWS 운영), `local-main`(Local), `LLM-clean`(운영 배포 `cd.yml`, PR base), `android-main`·`android-features`(Android CI/Release, PR base), `backend`·`frontend`·`fastapi`(`ci.yml` 트리거)
* 열린 Draft PR 의 head: `feature/learning-loop-ai07`(#116), `feature/learning-loop-ec2`(#117), `feature/security-stomp-jwt`(#119), `feature/android-stomp-jwt`(#120)

## 3. 보류(ARCHIVE / UNKNOWN) — 고유 커밋이 있어 삭제하지 않음
| 브랜치 | 고유(비등가) 커밋 | 이유 |
|---|---|---|
| `integration/android-features-to-main` | 30 | main 에 병합되지 않은 Android 통합 작업 |
| `feature/android-native-study-productivity` | 30 | 미병합 Android 기능 |
| `feature/android-learning-navigator` | 28 | 미병합 Android 기능 |
| `feature/android-v1.6` / `feature/android-v1.5` | 27 / 17 | 릴리스 이력 |
| `fix/android-release-notes-gate` | 6 | 미병합 |
| `feature/planner-remove-detail-tabs` | 5 | 미병합(로컬 체크아웃 중) |
| `feature/android-pdf-quiz-ranking-finalize` | 4 | 미병합 |
| `feature/portable-docker`, `feature/studybridge-unified`, `feature/android-portable` | local-main 에 포함 | local-main 이 원격에서 검증된 뒤 삭제할 수 있지만, 인수인계 보고서들이 이 브랜치 이름을 참조하므로 보존을 권장합니다 |
| 로컬 `feature/android-screenshare-port` | upstream 없음 | 사용자 확인 필요(UNKNOWN) |

## 4. 실행 기록
1. local-main push(`08431cf6`) → V30(GitHub clone) PASS → Release `local-v1.0.0` 생성
2. 조건 재확인(위 표) → 7개 `git push origin --delete`
3. `git fetch --prune` → 원격 23개, 운영 브랜치 SHA 불변 확인
4. GitHub 기본 브랜치 `main` 유지 확인
