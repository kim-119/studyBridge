# Windows 인계 — Phase 5~8 (개인 Windows PC + Docker Desktop)

EC2 세션(2026-12-01)에서 Phase 1–4 와 빌드 전 검증까지 마쳤다. 이 문서는 개인 Windows PC 의 사용자와 Claude Code 가 이어서 진행하기 위한 단일 출처다.
공개 저장소이므로 호스트·키 이름은 `<…>` 자리표시자로 둔다(실제 값은 사용자 개인 메모).

## 0. 결정 사항 (사용자 승인, 2026-12-01)
빌드=개인 Windows Docker Desktop · EC2 빌드 금지 · 브랜치 `feature/portable-docker` · Hub `kimdohyen` private 3개(backend/frontend/fastapi) · qwen3:14b 공식 pull+digest 비교 · qwen3-vl:4b-instruct ai07 블롭 백업 · gemma3 제외 · e5-base revision 보존 · EC2/ai07 운영 변경 금지 · Hub 업로드·학교 자산 반출은 **별도 승인**.

## 1. Clone (기존 Windows 프로젝트는 건드리지 않음)
```powershell
# PowerShell 7
git clone --branch feature/portable-docker --single-branch https://github.com/kim-119/studyBridge.git C:\studyBridge-portable
cd C:\studyBridge-portable
git log -1 --oneline            # feature/portable-docker 최신 커밋 확인
git config core.autocrlf false   # 셸 스크립트 CRLF 변환 방지(이 클론에만)
```
기존 클론에서 CRLF 로 바뀐 `.sh` 가 있으면 컨테이너 안에서 실패한다. 이 클론은 `core.autocrlf=false` 로 받는다(필요 시 `git clone -c core.autocrlf=false …`).

## 2. 기존 환경 503 진단 (읽기 전용)
```powershell
cd C:\studyBridge-portable
pwsh -File .\ops\portable\scripts\diagnose-windows.ps1 -ProjectDir <기존 studyBridge 경로>
# GPU 패스스루까지 확인하려면 -GpuProbe (ubuntu:24.04 이미지 pull 발생)
```
출력 파일 `studybridge-diag-*.txt`(비밀 마스킹)로 11절 자동 판정(C1~C5)을 확인한다. **503 원인은 이 로그 근거로만 확정**한다.
EC2 조사 기준 후보: C1 기존 `fastapi/Dockerfile` 이 `app/` 미복사(import 실패) / C2 Spring 이 `host.docker.internal:18000` 을 보는데 Windows 에 터널 없음 / C3 `main:app` 이라 stream 라우트 없음 / C4 Ollama·Redis·DB 주소(`localhost:11434`, `127.0.0.1:15432`, `capstone-redis`) 미해결 / C5 Hub 2026-06 이미지.

## 3. 모델 전송 계획 (학교 자산 반출 — 승인 후 실행)
EC2 디스크(여유 ~6GB)를 거치지 않고 **EC2 를 경유하는 스트림**으로 받는다. 키 파일을 Windows 로 복사하지 않는다(ai07 인증은 EC2 에 있는 키를 EC2 에서 사용).
| 대상 | 크기 | 목록 | 검증 |
|---|---|---|---|
| qwen3-vl:4b-instruct (비전 Ollama 0.40.11) | 3,337,235,709 B, 7파일 | `models/transfer/qwen3-vl-4b-instruct.list` | 블롭 파일명=SHA-256 (ai07 에서 6/6 확인) |
| HF intfloat/multilingual-e5-base @ `d128750597153bb5987e10b1c3493a34e5a4502a` | 1,402,700,135 B | `models/transfer/hf-e5-base.list` | revision·SHA256SUMS |
| qwen3:14b | 전송 안 함 | 공식 pull | tag digest `bdbd181c…` 일치 필수 |
```powershell
# 승인 후. cmd /c 로 바이너리 스트림을 파일에 그대로 쓴다. <EC2_HOST>, <EC2_KEY>, <AI07_KEY_ON_EC2> 는 개인 메모 값.
mkdir D:\sb-models
$list = (Get-Content C:\studyBridge-portable\ops\portable\models\transfer\qwen3-vl-4b-instruct.list) -join ' '
cmd /c "ssh -i <EC2_KEY> ubuntu@<EC2_HOST> ""ssh -i ~/.ssh/<AI07_KEY_ON_EC2> -p 22207 ai07@127.0.0.1 'cd /home/ai07/ollama-vision && tar -cf - $list'"" > D:\sb-models\qwen3-vl-4b-instruct.tar"
cmd /c "ssh -i <EC2_KEY> ubuntu@<EC2_HOST> ""ssh -i ~/.ssh/<AI07_KEY_ON_EC2> -p 22207 ai07@127.0.0.1 'cd ~/.cache/huggingface && tar -cf - hub/models--intfloat--multilingual-e5-base'"" > D:\sb-models\hf-e5-base.tar"
# 위 중첩 인용은 Windows 에서 아직 실행해 보지 않았다 — 먼저 42바이트 블롭 1개로 시험: tar -cf - models/blobs/sha256-f6417cb1…
Get-FileHash D:\sb-models\*.tar -Algorithm SHA256 | Format-Table -Auto   # SHA256SUMS 로 보관
# ai07 쪽 비교값(선택): 같은 경로에서 '... tar -cf - $list | sha256sum'
```
복원: `pwsh -File .\ops\portable\scripts\restore-models.ps1 -VisionTar D:\sb-models\qwen3-vl-4b-instruct.tar -HfTar D:\sb-models\hf-e5-base.tar`, 텍스트 `-PullText`.
ai07 부하: 순차 읽기 4.7GB, 추론·GPU 영향 없음. 업무 시간 외 권장.

## 4. Windows Claude Code 용 실행 프롬프트
아래를 Windows 의 Claude Code(작업 디렉터리 `C:\studyBridge-portable`)에 그대로 붙여 넣는다.

```text
너는 C:\studyBridge-portable (브랜치 feature/portable-docker) 에서 StudyBridge 이식형 Docker Phase 5~8 을 이어서 수행한다.
반드시 먼저 읽을 것: ops/portable/HANDOFF_WINDOWS.md, README.md, ARCHITECTURE.md, MIGRATION.md, TEST_REPORT.md,
docs/adr/0001-portable-docker-baseline.md, MODEL_MANIFEST.json.

절대 규칙
- 기존 Windows StudyBridge 프로젝트·컨테이너·볼륨을 수정/중지/삭제하지 않는다. 새 스택은 프로젝트 이름
  studybridge-portable(-test), 별도 포트(8088/18080/18100), 별도 볼륨만 쓴다. down -v / prune 금지.
- EC2·ai07 에 접속해 상태를 바꾸지 않는다. 운영 RDS 에 쓰지 않고, 운영 사용자 데이터를 PC 로 복제하지 않는다(테스트 DB=합성 데이터).
- 운영 비밀을 재사용하지 않는다. install.ps1 이 새 비밀을 만든다. .env·키·덤프·모델 블롭을 git 에 넣지 않는다.
- Docker Hub push, 모델/소스의 개인 저장소 업로드, latest 태그 지정은 사용자의 명시 승인 전 금지.
  로그인은 사용자가 격리 DOCKER_CONFIG 로 직접 한다. 기존 jaehyeon2k 저장소는 건드리지 않는다.
- 존재하지 않는 버전/태그를 발견하면 최신으로 임의 교체하지 말고 운영 호환 대체안을 docs/adr 에 기록한 뒤 승인받는다.
- 테스트 못 한 항목은 NOT TESTED 로, 같은 호스트 primary/secondary 는 "애플리케이션 장애 대응(물리 HA 아님)"으로 적는다.

0) 진단: pwsh -File ops/portable/scripts/diagnose-windows.ps1 -ProjectDir <기존경로> 를 실행하고 503 원인을
   근거 줄과 함께 TEST_REPORT.md §3 에 확정 기록(근거 없으면 미확정 유지).
1) 정적 검증: python -m unittest (ops/portable/tests/static) 전부 통과 + pwsh 구문 테스트(.ps1 전부) 통과 확인.
   docker compose config 5조합(bash ops/portable/scripts/verify.sh config 또는 동등 PowerShell).
2) Phase 5 빌드(BuildKit, linux/amd64):
   docker build -f ops/portable/docker/{fastapi,backend,frontend}.Dockerfile --build-arg SB_GIT_SHA=4db38372
     -t kimdohyen/studybridge-{fastapi,backend,frontend}:4db38372 .   (저장소 루트에서)
   확인: requirements.lock 118개 설치·pip check, torch==2.12.1+cpu, kiwipiepy_model sdist 설치, npm ci, gradle bootJar.
   실패 시 원인·대체안을 ADR 에 기록하고 멈춰서 보고.
3) Phase 6 보안: verify.sh image-scan 3개 이미지(.env/.pem/키/studybridge2026.pem 0건), docker history,
   프론트 번들 비밀 grep, 취약점 스캔(docker scout cves 또는 trivy), SBOM 생성(docker sbom/syft, SPDX JSON).
4) 모델: HANDOFF §3 전송은 사용자 승인 후. restore-models.ps1 로 볼륨 복원, qwen3:14b 는 -PullText(digest 불일치면 실패 처리).
5) 실행 테스트(격리): install.ps1 -Mode standalone -LocalDb -Gpu -Secondary -Build → 순서대로
   postgres → redis → ollama/ollama-vision → fastapi-primary/secondary → spring → frontend (→ media 프로필은 Windows 미지원: NOT TESTED)
   verify: health, deps, models, contract(추론 없음), fault(SB_ALLOW_DISRUPTIVE=yes: 503 재현 + primary 정지 시 secondary 전환),
   e2e(SB_APPROVE_LLM=yes). 브라우저(http://127.0.0.1:8088)로 가입→학습메이트에서 '자바가 뭐야?' 입력→정상 응답 캡처.
   기능 표(Import, Startup, OpenAPI, 인증, SSE first event/완료, non-stream fallback, failover, 일반채팅, 멀티에이전트,
   PDF 요약, 퀴즈, 로드맵, RAG, 임베딩, 마인드맵, 시맨틱그래프, Vision, PG/Redis, 영속성, 재시작 후 복원)를
   PASS/FAIL/NOT TESTED 로 TEST_REPORT.md 에 실측 기록. OpenAI/Tavily/S3/SMTP 키가 없으면 해당 항목 NOT TESTED.
   GPU 가드: 텍스트+비전 동시 요청 시 Gateway 거부/대기 동작 확인(ADR #11, #12).
6) Phase 7(승인 후): Hub 에서 kimdohyen 소유·private 3개 확인 → push.sh(또는 동등 PowerShell)로 4db38372 태그만 push,
   Registry digest 를 state/pushed.tsv 와 TEST_REPORT 에 기록. latest 는 별도 승인.
7) Phase 8: 독립 복원 패키지(compose·overlay·이미지 digest 목록·모델 블롭/HF 백업·.env.example·스크립트·SHA256SUMS·
   README·MODEL_MANIFEST·TEST_REPORT·SBOM·라이선스) 구성. EC2/ai07 연결 없이(터널 미사용) 새 볼륨에서 복원·E2E 재현.
   개인 저장소 업로드는 반출 권한 확인 후.
8) 변경은 feature/portable-docker 에만 명시적 git add 로 커밋(git add . 금지), 커밋 전 git diff --cached + 비밀 스캔.
   커밋 메시지에 Co-Authored-By 등 Claude 서명을 넣지 않는다.
```

## 5. EC2 세션 결과 요약 (인계용)
* 운영: Spring/React = 4db38372(프론트 소스 변경 없음, 운영 dist 13dae5e4), FastAPI primary(ai07) 4db38372 hotfix_main 79 routes, secondary(EC2) 2aa62ffa 74 routes. 4db38372 는 2aa62ffa 의 OpenAPI 상위집합(공통 요청 스키마 차이 0).
* 터널 5개는 ai07 이 연다(EC2 autossh 없음). standalone 에서는 전부 불필요.
* 빌드 전 검증(2026-12-01, 레지스트리 API 조회만): 베이스 이미지 11개 태그·amd64 존재, torch 2.12.1+cpu cp312 x86_64 휠 존재, lock 117 PyPI 핀 중 116 휠·1 sdist(kiwipiepy_model), npm lock ↔ package.json 일치, Ollama 레지스트리 qwen3:14b/qwen3-vl:4b-instruct manifest digest 운영과 동일.
* 미검증: 실제 빌드·설치, Gradle 의존성 해석, 컨테이너 기동, GPU 가드 동작, 모든 E2E, PowerShell 구문(.ps1 3개 — EC2 에 pwsh 없음).
* 정정: 1차 보고의 "비전 모델 공식 pull 은 다른 모델" 은 틀렸다(digest 동일). 결정대로 블롭 백업은 유지.
