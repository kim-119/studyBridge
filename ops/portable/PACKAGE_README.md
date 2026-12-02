# StudyBridge 인수인계 패키지

AWS(EC2·RDS·S3)·학교 ai07 서버 없이 StudyBridge 웹·Android 앱을 한 서버에서 운영하기 위한 패키지입니다.
**이 패키지에는 AI 모델 가중치가 들어 있지 않습니다**("AI 모델 미포함 오프라인 배포 패키지") — `models/MODEL_RESTORE.md` 참고.

## 시작 순서
1. 요구사항 확인: `docs/INSTALL_MANUAL_NOTES.md` §1 (Docker, Git for Windows 또는 Linux bash, Python 3.8+)
2. 설치(이 폴더의 `studybridge/ops/portable` 에서):
   * Windows: `.\scripts\install.ps1 -Mode standalone -LocalDb -PublicHost <서버IP> -HttpsBind <서버IP> -Offline ..\..\..\images`
   * Linux: `scripts/install.sh --mode standalone --localdb --public-host <서버IP> --https-bind <서버IP> --offline ../../../images`
3. (기존 데이터가 있으면) `scripts/restore.sh db <덤프>` → `scripts/restore.sh storage <백업>` → `scripts/minio/check-db-keys.sh`
4. 모델(자동 설치): Windows `.\scripts\restore-models.ps1 -PullText -PullVision -PullHf` / Linux `scripts/restore.sh models --pull && scripts/restore.sh hf --pull` — 오프라인 백업이 있으면 `models/MODEL_RESTORE.md` §0
5. Android: `scripts/rebuild-android.sh` (이 서버 주소·인증서로 APK 생성 → 기기에 설치)
6. 문제 발생 시: `scripts/diagnose.sh`, `docs/RECOVERY.md`

## 폴더
| 폴더 | 내용 |
|---|---|
| `studybridge/` | 소스(backend·fastapi·frontend) + 배포 구성 `ops/portable`(compose·스크립트·문서) — 커밋은 `PACKAGE_MANIFEST.md` |
| `android-source/` | Android(Capacitor) 소스 — 브랜치·커밋은 `PACKAGE_MANIFEST.md` |
| `source-history/` | 전체 변경 이력(git bundle: `git clone <bundle>`) |
| `images/` | Docker 이미지(`docker save`, 고정 태그 `studybridge-offline/*`) + `images.tsv`(원본 digest·이미지 ID) + `SHA256SUMS` |
| `database/sample/` | **합성 샘플** DB 덤프(테스트 계정만, 공개 가능) |
| `storage-backup/sample/` | **합성 샘플** MinIO 파일 |
| `models/` | 모델 목록·digest·복원 방법(가중치 없음) |
| `android/` | 참고용 APK(build-info 의 `apiBaseUrl` 서버·만든 PC 의 CA 전용 — 다른 서버는 `rebuild-android.sh` 로 재빌드) + build-info |
| `docs/` | 최종 보고·설치/사용 매뉴얼 자료·AWS 의존성·장애 복구·보안 교체 절차·ADR |
| `reports/` | 실제 실행 증빙(명령·결과 로그, 마스킹), 테스트 JSON, 실제 앱 화면 캡처 |
| `manual-materials/` | **설치·사용 매뉴얼 개정 자료** — 실제 명령·실행 로그·실제 앱 화면·설정 파일 예시(색인 `manual-materials/README.md`) |
| `licenses/` | 제3자 구성요소 라이선스 안내 |
| `checksums/SHA256SUMS` | 패키지 전체 파일 SHA-256 — `sha256sum -c checksums/SHA256SUMS` |

## 필요한 계정·인증정보: 없음
* 설치(오프라인 이미지)·복원·APK 재빌드에 **Docker Hub·AWS·GitHub 계정, PAT, 기존 개발자 인증정보가 필요 없습니다.** 이미지는 `images/`, 소스는 `studybridge/`·`source-history/`(git bundle), 파일 저장소는 패키지 안 MinIO 입니다.
* 인터넷이 필요한 것(선택): AI 모델 받기(공식 Ollama 레지스트리·Hugging Face — 계정 불필요), APK 첫 빌드(Gradle·npm), 선택 기능(OpenAI·Tavily·SMTP·TURN — 학교가 자체 키·서버를 쓸 때만).
* `scripts/push.sh`(Docker Hub 업로드)는 기존 개발자용입니다. 새 담당자는 쓰지 않아도 되며, 필요하면 자기 계정/조직으로 `SB_REGISTRY_NAMESPACE`·`SB_ALLOWED_NAMESPACE` 를 바꿔 씁니다.

## 이 패키지에 없는 것(의도적)
* `.env`(비밀값), `tls/ca.key`·`server.key`(인증서 개인키) — 설치 시 새로 생성. 기존 서버를 이어 쓰려면 학교 내부 보안 매체로 별도 전달.
* 운영 DB 덤프·운영 S3 파일(실사용자 개인정보) — 학교 내부 인수인계 자료로만 별도 전달(승인 필요).
* AI 모델 가중치(qwen3:14b 9.28GB, qwen3-vl:4b-instruct 3.34GB).
