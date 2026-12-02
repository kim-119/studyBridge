# BRANCH_CLEANUP_REPORT — 브랜치 정리

## 결과
| 시점 | 원격 브랜치 수 | 내용 |
|---|---|---|
| 2026-12-02 | 30 → 23 | `main` 에 완전히 병합된 작업 브랜치 7개 삭제 |
| 2026-12-03 | 23 → **7** | 개발 종료에 따라 기술 스택별 브랜치와 통합 브랜치만 남기고 정리 |

## 최종 브랜치(7)
| 브랜치 | 역할 | 비고 |
|---|---|---|
| `main` | 전체 통합 프로젝트(기본 브랜치) | 영구 |
| `local-main` | 로컬 Docker 독립 실행 · 인수인계 | 영구 |
| `frontend` | React 프론트엔드 | 영구 |
| `backend` | Spring Boot 백엔드 | 영구 |
| `fastapi` | FastAPI · AI 서버 | 영구 |
| `android-main` | Android 앱 | 영구 |
| `LLM-clean` | AWS 운영 배포(`cd.yml` 트리거) | AWS 운영 종료 후 정리 |

## 삭제한 브랜치와 최종 커밋
2026-12-03 삭제(16): `android-features`(b0da9427), `integration/android-features-to-main`(2daff22b), `fix/android-release-notes-gate`(cbbc850e), `feature/studybridge-unified`(48b000b5), `feature/security-stomp-jwt`(f991ef2a), `feature/portable-docker`(424bb534), `feature/planner-remove-detail-tabs`(fef3ba04), `feature/learning-loop-ec2`(f9c878f5), `feature/learning-loop-ai07`(e8ae3239), `feature/android-v1.6`(98c07b7a), `feature/android-v1.5`(b6e790fb), `feature/android-stomp-jwt`(b70b99ad), `feature/android-portable`(e17b4b44), `feature/android-pdf-quiz-ranking-finalize`(b1d95624), `feature/android-native-study-productivity`(369e4db7), `feature/android-learning-navigator`(6b645555)

2026-12-02 삭제(7): `integration/llm-clean-to-main`(711f7003), `feature/hotfix-inquiry-password-reset`(87e973b8), `feature/ai-gateway-scheduler`(2c4ef951), `feature/exhibit-test-accounts`(13dae5e4), `feature/material-quiz-ranking`(1f19e937), `feature/timer-sync-legacy-archive-cleanup`(c005e291), `features/utopia`(b2b7040c)

* 고유 커밋이 있던 브랜치(Android 기능, 학습 루프 등)도 개발 종료에 따라 정리했습니다. 모든 커밋은 아래 bundle 로 복구할 수 있습니다.
* 열린 Draft PR 4개(#116 · #117 · #119 · #120, 모두 "머지 금지")는 head 브랜치 삭제로 닫혔습니다. 커밋은 PR 화면과 `refs/pull/<번호>/head` 에 남아 있습니다.
* 삭제는 `git push origin --delete <브랜치>` 로 하나씩 했습니다. 이력 재작성이나 force push 는 없었습니다.

## 복구 방법
* **2026-12-03 삭제분(16개)**: `C:\Users\YJU\StudyBridge-Backups\final-refinement-20261203\studybridge-all-refs-20261203.bundle` (`git bundle verify` OK, 16개 모두 `refs/remotes/origin/<브랜치>` 로 들어 있음)
  ```bash
  git fetch <bundle 경로> refs/remotes/origin/<브랜치>:refs/heads/<브랜치>
  git push origin <브랜치>
  ```
* **2026-12-02 삭제분(7개)**: 모두 `main` 에 병합된 커밋이라 저장소 안에 그대로 있습니다. 위 SHA 로 바로 되살립니다.
  ```bash
  git push origin <SHA>:refs/heads/<브랜치>
  ```
  같은 ref 는 `C:\Users\YJU\StudyBridge-Backups\pre-local-main-20261202\studybridge-pre-local-main-backup.bundle` 에도 있습니다.

PR 이 있던 브랜치는 GitHub 에서도 받을 수 있습니다: `git fetch origin pull/<번호>/head:<브랜치>`
