# BRANCH_AUDIT — 브랜치 감사 (2026-12-02, `git fetch --all --prune --tags` 직후)

* 저장소: `https://github.com/kim-119/studyBridge` (Public, 기본 브랜치 `main`)
* 판정 기준: `git merge-base --is-ancestor`(병합 여부) + `git cherry`(patch-equivalent 아닌 고유 커밋 수). 마지막 커밋 날짜만으로 삭제 판정하지 않았습니다.
* 백업: `C:\Users\YJU\StudyBridge-Backups\pre-local-main-20261202\studybridge-pre-local-main-backup.bundle` (`git bundle verify` OK, SHA-256 `2b1c38d3…7a34`, 저장소 밖), refs 스냅샷 `refs-snapshot.txt`(39 refs)

## 1. 원격 브랜치
| 브랜치 | 최종 SHA | 최종일 | main 에 병합 | local-main 에 포함 | main 대비 고유(비등가) 커밋 | 열린 PR | 분류 |
|---|---|---|---|---|---|---|---|
| `main` | 751b1cb9 | 11-26 | — | Y | 0 | (base) | **KEEP**(AWS 운영, 기본 브랜치) |
| `local-main` | (신규, orphan) | 12-02 | 이력 공유 없음 | — | — | — | **KEEP**(Local 인수인계, ADR-0006) |
| `LLM-clean` | 4db38372 | 11-04 | Y | Y | 0 | #116 #117 #119 의 base | **KEEP**(운영 배포 기준 커밋, 열린 PR 대상) |
| `android-main` | 7f19a7e3 | 11-18 | N | N | 30 | — | **KEEP**(Android 운영 계열, 고유 작업 많음) |
| `android-features` | b0da9427 | 11-02 | N | N | 30 | #120 의 base | **KEEP**(열린 PR 대상) |
| `feature/portable-docker` | 424bb534 | 12-01 | N | **Y** | 14 | — | MERGED(local-main) |
| `feature/studybridge-unified` | 48b000b5 | 12-02 | N | **Y** | 11 | — | MERGED(local-main) |
| `feature/android-portable` | e17b4b44 | 12-01 | N | **Y** | 1 | — | MERGED(local-main) |
| `feature/learning-loop-ai07` | e8ae3239 | 11-05 | N | N | 28 | #116 Draft | **KEEP**(열린 PR head) |
| `feature/learning-loop-ec2` | f9c878f5 | 11-04 | N | N | 36 | #117 Draft | **KEEP**(열린 PR head) |
| `feature/security-stomp-jwt` | f991ef2a | 11-04 | N | N | 2 | #119 Draft | **KEEP**(열린 PR head, 보안 P0) |
| `feature/android-stomp-jwt` | b70b99ad | 11-04 | N | N | 31 | #120 Draft | **KEEP**(열린 PR head) |
| `integration/android-features-to-main` | 2daff22b | 11-18 | N | N | 30 | — | ARCHIVE(고유 커밋 있음) |
| `feature/android-native-study-productivity` | 369e4db7 | 11-02 | N | N | 30 | — | ARCHIVE |
| `feature/android-learning-navigator` | 6b645555 | 10-29 | N | N | 28 | — | ARCHIVE |
| `feature/android-v1.6` | 98c07b7a | 10-29 | N | N | 27 | — | ARCHIVE |
| `feature/android-v1.5` | b6e790fb | 10-28 | N | N | 17 | — | ARCHIVE |
| `fix/android-release-notes-gate` | cbbc850e | 10-28 | N | N | 6 | — | ARCHIVE |
| `feature/planner-remove-detail-tabs` | fef3ba04 | 10-28 | N | N | 5 | — | ARCHIVE |
| `feature/android-pdf-quiz-ranking-finalize` | b1d95624 | 10-28 | N | N | 4 | — | ARCHIVE |
| `integration/llm-clean-to-main` | 711f7003 | 11-18 | **Y** | Y | 0 | — | MERGED → DELETE 후보 |
| `feature/hotfix-inquiry-password-reset` | 87e973b8 | 11-04 | **Y** | Y | 0 | — | MERGED → DELETE 후보 |
| `feature/ai-gateway-scheduler` | 2c4ef951 | 10-28 | **Y** | Y | 0 | — | MERGED → DELETE 후보 |
| `feature/exhibit-test-accounts` | 13dae5e4 | 10-28 | **Y** | Y | 0 | — | MERGED → DELETE 후보 |
| `feature/material-quiz-ranking` | 1f19e937 | 10-28 | **Y** | Y | 0 | — | MERGED → DELETE 후보 |
| `feature/timer-sync-legacy-archive-cleanup` | c005e291 | 10-28 | **Y** | Y | 0 | — | MERGED → DELETE 후보 |
| `backend` | 65387bf2 | 06-06 | **Y** | Y | 0 | — | **KEEP**(`ci.yml` push 트리거 브랜치) |
| `frontend` | 4d0902e6 | 06-08 | **Y** | Y | 0 | — | **KEEP**(`ci.yml` push 트리거 브랜치) |
| `fastapi` | 5be065b4 | 06-01 | **Y** | Y | 0 | — | **KEEP**(`ci.yml` push 트리거 브랜치) |
| `features/utopia` | b2b7040c | 05-28 | **Y** | Y | 0 | — | MERGED → DELETE 후보 |

## 2. 로컬 브랜치(`C:\studbirdgeGit`)
| 브랜치 | SHA | upstream | 원격에 없는 커밋 | 분류 |
|---|---|---|---|---|
| `main` | d5624760 | origin/main(뒤처짐 87) | 0 | KEEP |
| `android-features` | f1caa8bc | origin/android-features(뒤처짐 35) | 0 | KEEP |
| `feature/planner-remove-detail-tabs` | fef3ba04 | origin 동일 | 0 | KEEP(현재 체크아웃 브랜치) |
| `feature/android-pdf-quiz-ranking-finalize` | b1d95624 | origin 동일 | 0 | KEEP |
| `feature/android-screenshare-port` | f6baa8f6 | **없음** | 0(다른 원격 브랜치에 포함) | UNKNOWN — upstream 없는 로컬 전용 이름. 내용은 원격에 있으나 사용자 확인 필요 |
| `local-main` | (worktree `C:\sb-local-main`) | — | push 대기 | KEEP |

## 3. CI·배포가 참조하는 브랜치(각 브랜치의 `.github/workflows` 실측)
| 워크플로 | push 트리거 브랜치 |
|---|---|
| `ci.yml` | `main`, `develop`, `LLM-clean`, `backend`, `frontend`, `fastapi`, `feature/**` |
| `cd.yml`(운영 배포) | `LLM-clean` |
| `android-ci.yml` | `android-features`, `android-main` |
| `android-release.yml` | `android-main`(main 계열) / `android-features`(android 계열) |
| `android-screenshare-e2e.yml` | `android-features` |
* 이 브랜치들은 삭제하지 않습니다. 운영 배포 기준 커밋은 `4db38372`(`LLM-clean`)입니다.
* **`local-main` 은 어떤 워크플로의 push 트리거에도 없습니다.** 또 local-main 트리에서 `cd.yml`·`android-release.yml`(workflow_dispatch 로 운영 배포 가능)을 제거했으므로, local-main 에서는 운영 배포를 수동으로도 실행할 수 없습니다. 태그·release 이벤트 트리거는 모든 브랜치에 없습니다.

## 4. 태그·Release
* 태그 4개: `backup/pre-integration-20261118/{main,LLM-clean,android-features,android-main}` — 유지합니다.
* GitHub Release: 0개(`gh release list` 결과 없음). `local-v1.0.0` 태그는 아직 없습니다.
