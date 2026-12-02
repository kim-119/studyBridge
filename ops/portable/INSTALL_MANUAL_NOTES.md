# 설치 매뉴얼 작성 자료 (실측 기반, 2026-12-01)

각 절의 명령은 이 PC 에서 실제 실행했고 결과는 괄호의 증빙 ID 로그에 있다. Windows 는 같은 이름의 `.ps1`(Git for Windows bash 로 같은 스크립트 실행).

## 1. 요구사항
| 구분 | 최소(검증 환경) | 권장 |
|---|---|---|
| OS | Windows 11 + Docker Desktop 29.4(WSL2) / Linux + Docker Engine 24+, Compose v2 | Linux 서버(화상까지 쓰려면 필수) |
| RAM | 16GB(검증 PC 15.4GB — 스택 ~1.3GB + 에뮬레이터, 모델 미적재) | 32GB(qwen3:14b 추론 시) |
| GPU | 없어도 기동 | NVIDIA 16GB VRAM 이상(qwen3:14b Q4_K_M 9.28GB + 비전 3.34GB) |
| 디스크 | 이미지 tar 8.5GB + 풀린 이미지 ~20GB + 데이터 | 모델 포함 60GB 이상 |
| 도구 | Git for Windows(bash), Python 3.8+ | Android 빌드: Node 22+, JDK 21, Android SDK 36 |

## 2. Docker 이미지 복원(레지스트리 없이) — P11-03, S9-02
```
scripts/images.sh verify <패키지>/images     # SHA-256 + tar 구조
scripts/images.sh load   <패키지>/images     # 로드 후 이미지 ID 대조(“모든 이미지 ID 일치”)
```
`.env` 에 `SB_OFFLINE=1` 이면 compose.offline.yaml(pull 금지) 사용.

## 3. 설치(원클릭) — P5-03, P11-11
```
# Windows
.\scripts\install.ps1 -Mode standalone -LocalDb -PublicHost <서버IP> -HttpsBind <서버IP> -Offline <패키지>\images [-Gpu]
# Linux
scripts/install.sh --mode standalone --localdb --public-host <서버IP> --https-bind <서버IP> --offline <패키지>/images [--gpu]
```
하는 일: .env 생성(비밀 랜덤·관리자 최초 비밀번호 포함), 이미지 복원, TLS 인증서, start(사전 점검 → 기동 → 헬스체크). 재실행해도 데이터 유지.
서버 IP 를 모르면 `scripts/server-host.sh detect`(S4-01).

## 4. PostgreSQL 덤프 복원 — P11-10
```
scripts/restore.sh db <백업>/db-postgres.dump      # 데이터 없는 새 설치 DB 에만(관리자 1명만 있는 상태 허용, 사용자 데이터가 있으면 거부)
```
(local-main `e52a0e11` 이후) 새로 설치한 DB 를 알아보면 spring·fastapi 를 멈추고 public·rag·ai 스키마를 비운 뒤 `pg_restore --single-transaction` 으로 복원하고 `start.sh` 로 다시 시작합니다. 그래서 이전의 `rag.document_chunk already exists` 경고는 더 이상 나지 않습니다(2026-12-02 V36 실측: pg_restore 오류 0, 데이터가 있는 DB 는 거부).

## 5. MinIO(파일 저장소) — P2-16, P11-12~16, S5-02
* 자동: install/start 가 `minio-init`(버킷·비공개·앱 전용 사용자) 실행.
* 덤프만 복원하면 파일은 없다 → `scripts/restore.sh storage <백업>`(빈 버킷) 또는 운영 S3 에서 `scripts/minio/migrate-from-s3.sh`(읽기 전용) → `scripts/minio/check-db-keys.sh` 로 누락 0 확인.

## 6. Ollama·모델 — P2-11~13, S6-01
* 상태 확인: `docker compose exec ollama ollama list` / `ollama show qwen3:14b`(미설치면 `not found`), `scripts/healthcheck.sh`(WARN 표시).
* 자동 설치(계정 불필요): Windows `.\scripts\restore-models.ps1 -PullText -PullVision -PullHf`, Linux `scripts/restore.sh models --pull` + `scripts/restore.sh hf --pull`(운영 digest 와 같을 때만 채택).
* 오프라인: Windows `.\scripts\restore-models.ps1 -TextTar … -VisionTar … -HfTar …`, Linux `scripts/restore.sh models <모델백업>` + `hf <모델백업>`. 표·백업 만들기는 MODEL_RESTORE.md §0.
* 설치 후 재시작 불필요(요청마다 모델 이름으로 호출). 모델이 없어도 일반 기능은 정상(S11-04).

## 7. Spring Boot REST API — S2-02~07
* 확인: `curl --cacert tls/ca.crt https://<서버>:8443/api/app/version` → 404 `NO_RELEASE`(정상, API 응답).
* 관리자: `.env` 의 `ADMIN_EMAIL` / `ADMIN_INITIAL_PASSWORD` 로 로그인 후 비밀번호 변경. 로그에 비밀번호가 나오지 않는다.

## 8. TLS 인증서 — P4-TLS-01·02
`scripts/tls-init.sh` — 사설 CA(10년, 재사용) + 서버 인증서(SAN = 서버 주소·localhost·127.0.0.1·10.0.2.2). PC 브라우저는 `tls/ca.crt` 를 신뢰 루트로 등록하면 경고가 사라진다. Windows curl 은 `--ssl-no-revoke` 필요.

## 9. 서버 IP 변경 — S4-02~S4-10
```
scripts/server-host.sh set auto            # 또는 set <IP>  → 인증서 재발급(CA 유지)·presigned 주소·바인드 반영·헬스체크
scripts/rebuild-android.sh                 # 새 주소로 APK 다시 만들기 → 기기에 재설치
```

## 10. Android APK 빌드·연동 — P6-10~11, S4-08~09
```
scripts/rebuild-android.sh --source <패키지>/android-source   # dist/android/StudyBridge-portable-<커밋>.apk
adb install -r <APK>
```
첫 빌드는 Gradle·npm 내려받기(인터넷) 필요. 결과 APK 는 이 서버 주소·CA 전용.

## 11. OpenVidu(화상) — Linux 전용, 미검증(BLOCKED)
`scripts/media-check.sh preflight` → `up` → `verify`. 방화벽: TCP 443/8443, UDP·TCP 3478, UDP 49160-49200, (Kurento) UDP 40000-57000. TURN_PUBLIC_IP/PRIVATE_IP 필수.

## 12. 백업·장애 복구 — P9-01·02, P10-01·02
```
scripts/backup.sh db | storage | models --from-volumes | config     # backups/<시각>/ + SHA256SUMS
scripts/healthcheck.sh ; scripts/diagnose.sh                        # 한국어 원인 안내 + 마스킹 결과 파일
scripts/restart.sh [--recreate]
```
장애별 절차: RECOVERY.md(13개 시나리오 + 롤백).
