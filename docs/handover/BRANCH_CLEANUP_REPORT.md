# BRANCH_CLEANUP_REPORT — 브랜치 정리 (2026-12-02)

## 현재 상태: **삭제 실행 안 함(승인 대기)**
지시사항에 따라 브랜치 정리는 `local-main` 이 GitHub 에 반영되고 검증된 **이후에만** 합니다. 이 보고서를 작성한 시점에는 push 가 보안 게이트(SECURITY_AUDIT §3)에 걸려 사용자 승인을 기다리고 있으므로, **어떤 브랜치도 삭제하지 않았습니다.**

## 1. 삭제 후보(DELETE) — main 에 완전히 병합, 고유 커밋 0, CI 트리거 아님, 열린 PR 없음
| 브랜치 | 위치 | 최종 SHA | 최종일 | 병합 대상 | 고유 커밋 | 삭제 근거 | 복구 방법 |
|---|---|---|---|---|---|---|---|
| `integration/llm-clean-to-main` | 원격 | 711f7003 | 2026-11-18 | main(PR #121) | 0 | 통합용 임시 브랜치, main 조상 | `git push origin 711f7003:refs/heads/integration/llm-clean-to-main` |
| `feature/hotfix-inquiry-password-reset` | 원격 | 87e973b8 | 2026-11-04 | main(PR #118) | 0 | 핫픽스 병합 완료 | `git push origin 87e973b8:refs/heads/feature/hotfix-inquiry-password-reset` |
| `feature/ai-gateway-scheduler` | 원격 | 2c4ef951 | 2026-10-28 | main | 0 | 병합 완료 | `git push origin 2c4ef951:refs/heads/feature/ai-gateway-scheduler` |
| `feature/exhibit-test-accounts` | 원격 | 13dae5e4 | 2026-10-28 | main | 0 | 병합 완료 | `git push origin 13dae5e4:refs/heads/feature/exhibit-test-accounts` |
| `feature/material-quiz-ranking` | 원격 | 1f19e937 | 2026-10-28 | main | 0 | 병합 완료 | `git push origin 1f19e937:refs/heads/feature/material-quiz-ranking` |
| `feature/timer-sync-legacy-archive-cleanup` | 원격 | c005e291 | 2026-10-28 | main | 0 | 병합 완료 | `git push origin c005e291:refs/heads/feature/timer-sync-legacy-archive-cleanup` |
| `fastapi` | 원격 | 5be065b4 | 2026-06-01 | main | 0 | 초기 브랜치, 병합 완료 | `git push origin 5be065b4:refs/heads/fastapi` |
| `features/utopia` | 원격 | b2b7040c | 2026-05-28 | main | 0 | 초기 실험 브랜치, 병합 완료 | `git push origin b2b7040c:refs/heads/features/utopia` |

모든 SHA 는 백업 bundle(`C:\Users\YJU\StudyBridge-Backups\pre-local-main-20261202\`)에도 들어 있습니다. 복구 예: `git fetch <bundle> <sha>` 후 위 명령.

## 2. 보존(KEEP) — 이유
* `main`(기본·AWS 운영), `local-main`(Local), `LLM-clean`(운영 배포 `cd.yml`, PR base), `android-main`·`android-features`(Android CI/Release, PR base), `backend`·`frontend`(`ci.yml` 트리거)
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

## 4. 실행 계획(승인 후)
1. `local-main` push 와 원격 clone 검증(V30)을 마칩니다.
2. §1 의 8개 원격 브랜치를 하나씩 `git push origin --delete <브랜치>` 로 지웁니다. **`git push --force`, `git branch -D` 는 쓰지 않습니다.**
3. `git fetch --prune` 후 결과를 이 문서에 기록합니다.
4. GitHub 기본 브랜치는 `main` 그대로 둡니다.
