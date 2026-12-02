# StudyBridge portable (Docker 이식 배포)

AWS EC2·학교 ai07 없이 **개인 Docker Hub 이미지 + 데이터/모델 백업**만으로 새 서버(또는 Windows Docker Desktop)에 StudyBridge 를 올리기 위한 구성.
구조·근거는 [ARCHITECTURE.md](ARCHITECTURE.md), 이관 기록·승인 항목은 [MIGRATION.md](MIGRATION.md), 검증 결과는 [TEST_REPORT.md](TEST_REPORT.md), 모델 목록은 [MODEL_MANIFEST.json](MODEL_MANIFEST.json).

> 현재 상태(2026-12-01): Android 통합·S3→MinIO·HTTPS 단일 진입점·오프라인 이미지 패키지 완료 — [ANDROID_INTEGRATION.md](ANDROID_INTEGRATION.md)(결과·명령·매뉴얼 추가 항목),
> [AWS_DEPENDENCIES.md](AWS_DEPENDENCIES.md), [RECOVERY.md](RECOVERY.md)(장애 복구·롤백), [MODEL_RESTORE.md](MODEL_RESTORE.md), ADR-0003. Docker Hub push 는 승인 대기.

## 파일
| 경로 | 내용 |
|---|---|
| `compose.yaml` | 공통: frontend · spring · redis (+ profile media: openvidu · coturn) |
| `compose.remote.yaml` | as-is: 기존 ai07 SSH 터널(:18000)·EC2 secondary(:8000) 사용 |
| `compose.standalone.yaml` | 독립: fastapi-primary(+secondary, profile secondary) · ollama · ollama-vision |
| `compose.gpu.yaml` | NVIDIA GPU 오버레이 |
| `compose.localdb.yaml` | RDS 대신 로컬 PostgreSQL 16 + pgvector 0.8.2 |
| `compose.test.yaml` | 격리 테스트 스택 + 계약/E2E 테스트 컨테이너 |
| `compose.minio.yaml` | S3 대체 MinIO(Chainguard, digest 고정) + 버킷 초기화 + Spring/FastAPI 엔드포인트(ADR-0003) |
| `compose.tls.yaml` | HTTPS 단일 진입점 tls-proxy(웹·Android·presigned URL 공통, 사설 CA) |
| `compose.offline.yaml` | 외부 레지스트리 없이 `studybridge-offline/*` 고정 태그 + `pull_policy: never` |
| `android/` | `build-apk.sh` + 프로파일(production·portable·development) — Android 소스는 `feature/android-portable` |
| `scripts/{start,stop,healthcheck,images,tls-init}.{sh,ps1}` | 시작(사전 점검)·중지(볼륨 유지)·헬스체크·이미지 오프라인 백업/복원·인증서 |
| `scripts/minio/` | MinIO 초기화, 운영 S3→MinIO 이전(읽기 전용), DB 참조 키 ↔ 객체 대조 |
| `scripts/{restart,diagnose,server-host,rebuild-android,media-check,package}.sh` (+ps1) | 재시작·장애 진단·서버 주소 변경·APK 재빌드·화상(Linux) 점검·인수인계 패키지 조립 |
| `FINAL_REPORT.md`, `INSTALL_MANUAL_NOTES.md`, `USER_MANUAL_NOTES.md`, `SECURITY_ROTATION.md` | 최종 보고(1차 대비)·설치/사용 매뉴얼 자료·노출 인증정보 교체 |
| `docker/{fastapi,backend,frontend}.Dockerfile` (+ `.dockerignore`) | 이미지 정의. Dockerfile 별 allowlist `.dockerignore`(BuildKit) |
| `docker/nginx/studybridge.conf.template` | 프론트 nginx(/api SSE, /ws-group, SPA) |
| `fastapi/requirements.lock` | ai07 운영 venv 기준 FastAPI 런타임 고정 |
| `config/fastapi.env.example` | ai07 운영 FastAPI 튜닝 값(비밀·연결 키 제외) |
| `.env.example` | 배포 환경변수(비밀은 빈 값/`change-me`) |
| `scripts/` | install.sh·install.ps1·verify.sh·backup.sh·restore.sh·push.sh·pull.sh·rollback.sh·diagnose-windows.ps1(기존 환경 503 진단)·restore-models.ps1 |
| `models/` | 운영 Modelfile 2개, `transfer/*.list`(ai07 반출 대상 정확한 파일 목록) |
| `docs/adr/` | 운영 대비 의도적 차이·버전 결정 기록 |
| `HANDOFF_WINDOWS.md` | Windows Phase 5~8 인계(Clone·진단·모델 전송 계획·Claude Code 프롬프트) |
| `tests/static` | 빌드 없이 도는 계약 테스트 50개 / `tests/integration` 런타임·E2E |
| `preserve/` | 운영 보존본(gitignore, 업로드 금지) |

## 빠른 시작

### Linux GPU 서버
```bash
# 사전: Docker Engine 24+ (BuildKit), Compose v2, NVIDIA 드라이버 + NVIDIA Container Toolkit
#   sudo apt-get install -y nvidia-container-toolkit && sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker
#   확인: docker run --rm --gpus all ubuntu nvidia-smi
cd ops/portable
scripts/install.sh --mode standalone --gpu --localdb          # .env 자동 생성(비밀 랜덤) → pull → up
vi .env                                                        # OPENAI_API_KEY / AWS_* / SMTP_* 등 외부 서비스 값
scripts/restore.sh db  <backup>/db-postgres.dump               # (로컬 DB 모드) RDS 덤프 복원
scripts/restore.sh models <backup>  |  scripts/restore.sh models --pull
scripts/restore.sh hf <backup>
scripts/verify.sh health && scripts/verify.sh deps && scripts/verify.sh models
```

### Windows Docker Desktop
```powershell
# 사전: Docker Desktop(WSL2 백엔드), PowerShell 7, (GPU 사용 시) 최신 NVIDIA 드라이버
cd ops\portable
.\scripts\install.ps1 -Mode standalone -LocalDb [-Gpu] [-Secondary] [-Build]
.\scripts\install.ps1 -Diagnose      # 학습메이트 503 등 원인 수집(비밀 미출력)
```
Windows 제약: coturn(host network) 미지원 → 그룹 화상 불가. GPU 없으면 Ollama CPU 추론(매우 느림).

### RDS 모드
`.env` 에 `DB_HOST=<rds-endpoint>`, `AI_DATABASE_URL=postgresql://<user>:<url-encoded-pw>@<rds-endpoint>:5432/postgres` 를 넣고 `--localdb` 없이 설치. 서버 IP 가 RDS 보안그룹에 허용돼야 한다.

## 외부 의존성 (없으면 해당 기능 불가 — 독립 실행 아님)
OpenAI(2·3차 답변·전문가·비전 답변), Tavily(웹 근거), AWS S3(자료 원본·이미지·배너·APK), Gmail SMTP(비밀번호 찾기), 공인 IP+TLS(화상·외부 접속), GPU(실사용 추론 속도). 상세: ARCHITECTURE.md §6.

## 안전 규칙
* 스크립트는 `down -v`, `system/volume/image prune`, `volume rm`, systemd·방화벽 변경, `docker login` 을 하지 않는다(정적 테스트로 강제).
* install/restore/rollback/테스트 스택은 운영 EC2·ai07 에서 실행 거부(`refuse_on_production`).
* restore 는 비어 있는 로컬 대상에만 쓴다(RDS 복원 금지, 기존 볼륨 덮어쓰기 금지).
* push 는 `SB_PUSH_APPROVED=yes` + 격리 `DOCKER_CONFIG` + `kimdohyen` private 저장소 확인 + 이미지 비밀 스캔 통과 시에만. `latest` 는 `--promote-latest` + `SB_PROMOTE_APPROVED=yes`.
* `.env`, `config/fastapi.env`, `preserve/`, `backups/`, `state/` 는 커밋·업로드 금지(.gitignore).
