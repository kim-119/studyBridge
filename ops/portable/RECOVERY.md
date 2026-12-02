# 장애 복구 · 롤백 절차 (StudyBridge Portable)

먼저 `scripts/diagnose.sh`(Windows `.\scripts\diagnose.ps1`) — 한국어 원인 안내 + 비밀 마스킹 결과 파일.
원칙: **기존 데이터를 지우거나 초기화해서 해결하지 않는다.** `down -v`, `volume rm`, `system prune` 금지. 먼저 `scripts/healthcheck.sh`(Windows `.\scripts\healthcheck.ps1`) 결과를 본다.
아래 명령은 `ops/portable` 에서 실행. Windows 는 같은 이름의 `.ps1`(Git for Windows bash 로 같은 스크립트 실행).

| # | 증상 | 확인 | 복구 |
|---|---|---|---|
| 1 | Docker 이미지가 삭제됨 | `docker image ls \| grep studybridge` | `scripts/images.sh load images/` → `SB_OFFLINE=1`(.env) → `scripts/start.sh` |
| 2 | 외부 레지스트리 접속 실패(Docker Hub·cgr.dev 폐쇄/오프라인) | `start.sh` 사전 점검 "오프라인 이미지" | 1과 같음. `compose.offline.yaml` 은 `pull_policy: never` + 고정 태그만 쓴다 |
| 3 | 컨테이너 실행 실패/unhealthy | `docker compose ps -a`, `docker compose logs --tail 80 <서비스>` | 원인 수정 후 `scripts/start.sh`(멱등). 설정 변경 반영은 `scripts/stop.sh --down` → `start.sh`(볼륨 유지) |
| 4 | PostgreSQL 연결 실패 | healthcheck "PostgreSQL 연결", `docker compose logs postgres` | `.env DB_PASSWORD` 가 볼륨 최초 생성 때 값과 같은지(바꾸면 안 됨). 디스크 여유 확인. 볼륨 손상 시 **새 볼륨**에 `restore.sh db <덤프>` |
| 5 | MinIO 버킷 누락 | Spring 업로드 500 `NoSuchBucket`, healthcheck minio-init | `docker compose up minio-init`(멱등: 버킷·정책·앱 사용자 재생성, 객체 무변경) |
| 6 | MinIO 볼륨 권한 오류(`Access denied`/`file access denied`) | `docker compose logs minio` | 컨테이너는 uid 65532. 새 named volume 은 이미지의 `/data`(0777)를 물려받아 정상. 다른 경로/복원 볼륨이면 `docker run --rm -v studybridge-portable_minio_data:/data --user 0 --entrypoint chown studybridge-offline/minio-client:RELEASE.2025-08-13T08-35-41Z -R 65532:65532 /data` |
| 7 | REST API 연결 실패 | `curl http://127.0.0.1:8088/api/app/version`(404 정상), healthcheck HTTPS | `docker compose logs spring`(JWT_SECRET 32바이트 미만이면 기동 거부), tls-proxy/frontend 상태 |
| 8 | 포트 충돌 | `start.sh` 사전 점검 FAIL 포트 | `.env` 의 `SB_HTTP_PORT`/`SB_HTTPS_PORT` 변경 → `start.sh`. HTTPS 포트를 바꾸면 presigned URL 주소가 바뀌므로 **APK 재빌드** |
| 9 | Ollama 모델 누락 | healthcheck WARN "모델 없음" | MODEL_RESTORE.md(온라인 `restore.sh models --pull`, 오프라인 `restore.sh models <백업>`) |
| 10 | 서버 IP 변경 | 앱 "네트워크 오류", healthcheck HTTPS FAIL | `scripts/server-host.sh set auto`(또는 `set <IP>`) — .env·인증서(CA 유지)·presigned 주소·바인드 자동 반영 + 헬스체크 → `scripts/rebuild-android.sh` 로 **APK 재빌드·재설치**. DB·파일은 그대로(키만 저장). 실측: 192.168.56.1 전환 후 API 25 PASS·APK E2E 16/16(S4) |
| 11 | Android 가 API 에 연결 못 함 | 앱 "네트워크 오류" | ① 기기 브라우저로 `https://<서버>:8443/` 접속 가능한지(같은 Wi-Fi/LAN, 방화벽 인바운드 8443 허용 — 스크립트는 방화벽을 바꾸지 않음) ② APK 가 같은 `SB_PUBLIC_HOST`·CA 로 빌드됐는지(`dist/android/*.build-info.json` 의 `apiBaseUrl`·`caSha256Fingerprint` vs `tls-init` 출력) ③ `SB_HTTPS_BIND` 가 127.0.0.1 이면 다른 기기 접속 불가 |
| 12 | 파일이 열리지 않음(DB 덤프 복원 후) | `scripts/minio/check-db-keys.sh` → `missing.txt` | `restore.sh storage <백업>`(빈 버킷) / `--merge`(없는 것만) 또는 `scripts/minio/migrate-from-s3.sh`. 원본이 없으면 해당 파일만 불가, 신규 업로드는 정상 |
| 13 | Windows `curl` 이 HTTPS 실패(exit 60, revocation unknown) | — | 사설 CA 에 CRL 이 없어 Schannel 이 거부. `curl --ssl-no-revoke --cacert tls/ca.crt …`(인증서 검증은 유지) |

## 롤백

| 대상 | 방법 | 데이터 |
|---|---|---|
| 백엔드 S3 변경 이전으로 | `.env SB_BACKEND_TAG=4db38372`, `SB_MINIO=0`(AWS S3 사용 시 실제 AWS 키) → `stop.sh --down` → `start.sh`. 오프라인 패키지에 `studybridge-offline/backend:4db38372` 포함 | DB·볼륨 그대로. MinIO 에 올린 파일은 AWS 로 자동 이전되지 않음 |
| MinIO/TLS 오버레이 끄기 | `.env SB_MINIO=0`, `SB_TLS=0` → `stop.sh --down` → `start.sh` | `minio_data` 볼륨은 남는다(지우지 않음) |
| Android Portable 앱 | 기기에서 "StudyBridge Portable"(`kr.co.studybridge.app.portable`) 삭제. 운영 앱(`kr.co.studybridge.app`)과 별개 | 앱 로컬 세션만 삭제 |
| Android 소스 변경 | 브랜치 `feature/android-portable` 을 쓰지 않으면 됨(main 무변경). 변경은 `android/app/build.gradle` portable 블록 + `android/app/src/portable/` | — |
| 코드 전체 | `git checkout e7573f8d -- backend ops/portable`(커밋 전) 또는 커밋 revert | — |
| `.env` | `install` 이 남긴 `.env.bak.<시각>` 로 복구 | — |

검증하지 않은 롤백 경로: AWS S3 모드로 되돌린 뒤 실제 S3 업로드(AWS 자격 없음 — NOT TESTED). 4db38372 백엔드 기동 자체는 이전 세션(S08)에서 확인.
