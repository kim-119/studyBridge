# ADR-0006 — local-main 을 독립(orphan) 이력으로 재구성

* 상태: 채택 (2026-12-02) · ADR-0005 를 보완(통합 근거는 그대로, 이력 형태만 바꿈)

## 배경
ADR-0005 방식(main + feature 브랜치 merge)으로 만든 local-main 은 main 의 전체 이력을 물려받습니다. 보안 감사(SECURITY_AUDIT)에서 그 이력에 AWS 액세스 키, 개인키(.pem), GCP API 키, 운영 TURN 자격증명, AI 서버 키가 있음이 확인됐습니다. 모두 origin/main 에 이미 공개된 커밋이지만, 저장소 정책은 **"민감정보가 포함된 Git 이력을 그대로 push 하지 않는다"** 입니다.
"이미 공개된 이력이므로 새 위험이 없다"고 판단하지 않습니다. 새 브랜치는 비밀이 담긴 객체를 다시 참조하게 되고, 클론하는 사람마다 그 이력을 받게 되기 때문입니다.

## 결정
1. `git checkout --orphan` 으로 부모가 없는 새 루트 커밋을 만들고, 검증을 마친 merge 결과 트리를 그대로 담습니다.
2. 이전 merge 기반 local-main(`1533f8f0`, 트리 `7996aa71`)은 **로컬 전용** 브랜치 `backup/local-main-merged-20261202` 와 저장소 밖 git bundle 로 보존하고, push 하지 않습니다.
3. 트리 차이는 보안상 필요한 것만 허용합니다.
   * 합성 테스트 픽스처 2개 파일: 가짜 키·JWT 리터럴을 실행 시 조립합니다(값 동일, 테스트 결과 동일). gitleaks allowlist·설정 완화는 쓰지 않았습니다.
   * AWS 운영 배포 워크플로 2개(`cd.yml`, `android-release.yml`)를 local-main 에서 제거했습니다. `workflow_dispatch` 로 local-main ref 를 운영 EC2/S3 에 배포할 수 있었기 때문입니다(main 에는 그대로 있음).
4. main 과 AWS 운영 브랜치의 이력은 수정하지 않습니다. force push 도 하지 않습니다(새 브랜치 생성이라 필요 없음).

## 결과와 대가
* `git merge-base local-main origin/main` 결과는 없음입니다. 두 브랜치는 이력을 공유하지 않습니다.
* 커밋별 작성 이력(blame)과 원 커밋 SHA 는 local-main 에서 보이지 않습니다. 원 작업 SHA 와 내용의 대응표는 루트 커밋 메시지와 `docs/handover/FINAL_REPORT.md` 에 있습니다.
* 나중에 main 의 수정을 local-main 에 가져오려면 merge 대신 **파일 단위 반영 또는 patch 적용**(`git diff <old> <new> -- <경로> | git apply`)을 해야 합니다. 공통 조상이 없기 때문입니다.
* local-main 에서 main 으로 PR 을 만들 수 없습니다. 의도한 결과입니다. 두 환경은 분리되어야 합니다.
