# StudyBridge Portable 최종 보고서 (2026-12-01, 인수인계 마무리)

판정 기준: **PASS**(실행해 기대 결과 확인) / **PARTIAL PASS**(일부 경로만 실행 확인) / **FAIL** / **BLOCKED**(환경·권한상 실행 불가) / **NOT TESTED**(지시·자원 제약으로 미실행).
증빙: `state/android-integration-20261201/logs/<ID>.log`(명령·종료코드·마스킹 출력), `reports/*.json`, `screenshots*/`. 1차 결과는 ANDROID_INTEGRATION.md.

## 1. 한눈에 보기
| 항목 | 결과 |
|---|---|
| 최종 Git(portable) | `feature/portable-docker` — 체크포인트 `e403c9d6` → 보안 `b376c12b`(관리자·테스트 API)·`000dcf9e`(JWT·기기 세션)·`11a5adff`(관리자 주입·인수 테스트) → 도구 `c233a3fb`(주소 변경·재빌드·진단·패키징)·`812dc7ec`(APK 스크립트 수정)·`f576bc72`(패키지 매니페스트)·`05ae01d1`(install 종료코드·cp949)·`b2286afb`(이미지 재적재 생략) → 문서 마무리 커밋. 백엔드 이미지는 `11a5adff` 소스로 빌드(이후 커밋은 ops·문서만) |
| 최종 Git(Android) | `feature/android-portable` `e17b4b44`(← main `0e626b26`, main 무변경·미병합·미푸시) |
| 최종 백엔드 이미지 | `kimdohyen/studybridge-backend:11a5adff` 로컬 ID `sha256:1ae39b8bd906592680fc7235ab69c295720f3db70a95a6c68d88e9b7a185aed0`, 비밀 스캔 9 레이어 위반 0, CVE 14C/57H/81M/18L(이전 태그와 동일 — 신규 0) |
| 유지된 이미지 | `4db38372`(`sha256:d8406a32…`), `4db38372-s3compat`(`sha256:00aa291d…`) — 빌드 전후 ID 동일(S2-01) |
| Docker Hub push | **미실행(정책 불충족)** — 세 저장소가 public 이라 push 정책(private 저장소만) 불충족. 기존 태그 `4db38372` 유지. 결정 대기(§10, BACKEND_CVE_REVIEW.md) |
| DB 스키마 변경 | **없음**(파일 메타·기기 세션 모두 기존 테이블/Redis 재사용) |
| 모델 가중치 | **미포함**. 이 패키지는 "AI 모델 미포함 오프라인 배포 패키지"다(MODEL_RESTORE.md) |
| AWS 독립 | EC2·RDS·S3·ai07 없이 웹·Android 핵심 기능 동작(§4). OpenAI·SMTP·TURN 은 외부 의존 |
| 오프라인 이미지 백업 | v1 `images-v1-20261201/`(8.3GB, 12개 — 보존) + v2 `images/`(8.5GB, 13개: 최종 `backend:11a5adff` + 롤백용 `4db38372`·`4db38372-s3compat`), SHA-256 14개 일치(S9-01·02) |
| 패키지 인수 테스트 | 패키지 소스로 **새로 설치 → API 25 PASS / FAIL 0**, 관리자 `.env` 비밀번호 200·기본값 401·로그 0건(S11-01~05) |
| 격리 테스트 볼륨 정리 | 라벨·사용 컨테이너 재확인 후 `studybridge-offline-test_*` 6개 + `studybridge-pkg-test_*` 6개만 이름으로 삭제. 운영·기타 볼륨·익명 볼륨 30개 그대로, prune 미사용(S12-01) |

## 2. 보안 수정(TDD, 별도 커밋)
| 문제 | 수정 전(실측) | 수정 후(실측) | 테스트 |
|---|---|---|---|
| 관리자 비밀번호 하드코딩 + 로그 평문 | 코드 상수, 최초 기동 로그 출력 | `ADMIN_INITIAL_PASSWORD`(12자+)로만 생성, 로그 0건(S2-03), 공개 기본값 사용 관리자 경고 → 교체 플래그로 교체(기본값 401, 새 값 200 — S2-07) | AdminInitializerTest 5 |
| `/api/test/**` 공개 | 익명 200 / 일반 200(S1-00) | 컨트롤러 기본 비활성, 켜도 ADMIN 만 → 익명 401 / 일반 403(A12) | ToggleTest 2 |
| refresh 토큰을 Bearer 로 사용 | 200(S1-01) | 401(A10), access 로 refresh 도 401 | JwtTokenTypeTest 6, 필터 2 |
| 다중 기기 | 웹 로그인 시 앱 refresh 401(A06 RED) | 기기별 Redis 세션: 동시 사용 200, 웹 로그아웃 시 앱 유지(A11), 앱 E2E W15 | RefreshSessionServiceRedisTest 6 |
| 무중단 전환 | — | 배포 전 발급 access(30분) 계속 200, 레거시 refresh Bearer 401, `/refresh` 로 1회 교환 시 새 형식(typ·iss·jti·dsid)(S2-04) | UserServiceExhibitAuthTest 회귀 |
| 비밀번호 변경·재설정 | DB 토큰만 삭제 | 모든 기기 세션 폐기 | — |
백엔드 전체: **723 tests 0 fail**(Linux, 일회용 Redis 로 Redis 테스트 포함 — S1-11). 노출 인증정보 교체 절차: SECURITY_ROTATION.md.

## 3. 기존 결과 대비 비교
| # | 기능 | 1차(보안 수정 전) | 최종 | 근거 |
|---|---|---|---|---|
| 1 | 회원가입 | PASS | **PASS** | A03, W04(실화면) |
| 2 | 로그인·로그아웃 | PASS | **PASS**(로그아웃=이 기기만) | A04·A09·A11, W05 |
| 3 | JWT Refresh | PASS | **PASS**(유형 분리·기기별) | A05·A10, W06 |
| 4 | 학습메이트 AI 채팅 | NOT TESTED | **NOT TESTED** | 모델 미설치·추론 금지 |
| 5 | SSE | PASS(경로) | **PARTIAL PASS** — 스트림 경로(TLS→nginx×2→Spring) PASS, LLM 토큰 스트림 NOT TESTED | A07, W12 |
| 6 | 자료보관함 | PASS | **PASS** | B01, W07~W09 |
| 7 | 파일 업·다운로드 | PASS | **PASS** + presigned 만료 실검증(5초 URL: 200→403) | B01~B05, S5-02 |
| 8 | 마인드맵 | PASS(저장) | **PARTIAL PASS** — 저장·조회 PASS, 시맨틱 그래프(LLM) NOT TESTED | C05 |
| 9 | 학습 플래너 | PASS | **PASS** | C01·C02, W11 |
| 10 | 오답노트 | PASS(목록) | **PARTIAL PASS** — 목록 PASS, 생성·PDF(퀴즈 LLM 선행) NOT TESTED | C03·C04 |
| 11 | 그룹스터디 | PASS/BLOCKED | **PARTIAL PASS** — 생성·참여·WSS 채팅 PASS, 화상 BLOCKED | D01·D02·D05, W13 |
| 12 | 그룹퀴즈 | PASS(조회) | **PARTIAL PASS** — 조회 PASS, 생성·진행 NOT TESTED | D03·D04 |
| 13 | 게시판 | PASS | **PASS** | E01, W15 |
| 14 | 학습리포트 | PASS | **PASS** | E02, W14 |
| 15 | 웹↔앱 동기화 | PASS(주의: 한쪽 재로그인) | **PASS**(동시 로그인 유지) | A06·W15 |
| 16 | 재시작 후 | PASS | **PASS** | R01~R05(S2-06) |
| 17 | AWS 없이 실행 | PASS | **PASS**(범위 §4) | 오프라인 격리 복원(P11) |
| — | 패키지로 새로 설치(제3자 절차) | 미검증 | **PASS** — 포트 충돌 시 rc=1·한국어 안내 → `.env` 포트 변경 → 재실행(비밀 유지, 이미지 재적재 생략) 30초 기동·헬스체크 통과 → API 25 PASS | S11-02~04 |
| — | 서버 IP 변경 | 미구현 | **PASS** — 192.168.56.1 로 변경: API 25 PASS, 재빌드 APK E2E 16/16, 자동 감지로 복귀 | S4-01~S4-10 |
| — | Android 실기기 LAN | NOT TESTED | **NOT TESTED**(기기 없음) | — |
| — | Development 프로파일(10.0.2.2) | NOT TESTED | **NOT TESTED** | — |
| — | MinIO 오프라인 이미지 복원 | PASS(v1) | **PASS**(v2 무결성, v1 로드 실측) | P11-03, S9-02 |
| — | 운영 S3 → MinIO 실제 이전 | NOT TESTED | **BLOCKED**(운영 AWS 자격·승인 없음). 모의 원본으로 스크립트 검증 PASS | P11-13~15 |
| — | AI07 모델 백업 | — | **BLOCKED**(승인된 접근 경로 없음). 레지스트리 메타데이터만 확인 | S6-01 |
| — | OpenVidu/coturn | BLOCKED | **BLOCKED**(Windows). 원인 분리·Linux 점검 스크립트 제공 | S7-01~03 |

API 통합 최종: **PASS 25 / FAIL 0 / NOT TESTED 3 / BLOCKED 1**(S2-05). 실제 APK E2E: **16/16**(S3-01, 새 IP S4-09). 정적 계약 **100/100**.

## 4. AWS 독립 실행 범위
동작(실측): 회원·인증, 자료보관함·파일(MinIO), 플래너(+PDF), 마인드맵 저장, 오답노트 목록, 그룹 생성·채팅, 게시판, 리포트, 웹·Android 동시 사용, 재시작·오프라인 복원.
외부 의존(미검증/불가): LLM 답변·퀴즈·요약(모델+GPU 필요), OpenAI 기반 비전 답변, SMTP(비밀번호 찾기), TURN/OpenVidu(Linux+공인 IP), 운영 S3 이전(자격 필요). 상세 AWS_DEPENDENCIES.md.

## 5. MinIO 최종
* 이미지: Chainguard digest 유지(현재 `latest` 와 동일 — 더 새 빌드 없음). 서명 검증 PASS.
* 취약점 영향 분석(공식 권고문 기준): High CVE-2026-78661(x/net/html 파서 CPU 고갈) — S3 API 가 클라이언트 HTML 을 파싱하지 않고 콘솔 꺼짐 → 도달 불가. Medium CVE-2026-97045(x/net/html 직렬화) — 서버 측 HTML 렌더링 없음 → 도달 불가. High CVE-2026-73500(etcd TLS 리스너 핸드셰이크 기한 없음) — etcd 연동 미구성 → 도달 불가. **우리가 고칠 수 있는 항목 없음**(상위 빌드 필요) → 미해결 위험으로 유지, 수정 빌드 나오면 digest 교체(`images.sh save` 재실행).
* 데이터: 기존 객체 키·버킷 유지, 볼륨 영속(R02), 권한(B03), 삭제(B04), 만료(S5-02).

## 6. Android
* 소스: 기존 Capacitor 구조 유지, `portable` 빌드 타입만 추가. API 주소는 기존 `VITE_API_BASE_URL`.
* TLS: 평문 금지·전역 신뢰 변경 없음. 서버 호스트에 한해 사설 CA(번들). 인증서 개인키는 APK·저장소에 없음.
* 서버 주소 변경 시 `scripts/rebuild-android.sh` 로 재빌드(산출물 내용 가드: 번들 API 주소·NSC 호스트 확인).
* 정정: 1차 보고의 "재빌드 SHA-256 동일(재현 가능)"은 잘못이었다 — Windows 에서 `cmd //c gradlew.bat` 이 실행되지 않아 이전 APK 를 복사한 것. 원인(NoDefaultCurrentDirectoryInExePath, MSYS 경로 변환)을 고쳤고 가드를 추가했다. E2E 에 쓴 APK 는 정상 빌드본이었다.

## 7. OpenVidu·coturn 분석
* Windows 제약: coturn 은 `network_mode: host` 필요 → Docker Desktop 에서는 WSL2 VM 네트워크라 UDP 3478·49160-49200 이 LAN 에 열리지 않음.
* Docker 설정 문제(OS 무관): `.env` 의 TURN_PUBLIC_IP/TURN_PRIVATE_IP 가 비면 `--external-ip=/` 로 기동(재현 S7-02) → 릴레이 주소 없음. 클라이언트 TURN 주소가 EC2 로 고정(웹 하드코딩, 모바일 빌드 기본값) → 프론트 수정·재빌드 필요(미수행).
* 일반 서비스 독립성: Spring 은 OpenVidu 에 의존하지 않음(S7-01). OpenVidu 미기동 시 15초 주기 ERROR 로그 → 화면공유 강제 스케줄러 기본 끔으로 0건(S7-03).
* Linux 절차: `scripts/media-check.sh preflight|up|verify`(포트·방화벽·TURN 값 점검). 실측 불가 → BLOCKED.

### 인수 테스트에서 발견해 고친 문제(05ae01d1·b2286afb)
| 문제(실측) | 수정 |
|---|---|
| 사전 점검 FAIL(포트 충돌)인데 install 이 rc=0 으로 끝남(S11-01) | 시작 실패면 install.sh/.ps1 중단(rc=1, S11-02) |
| 한국어 Windows 에서 모델 검증이 `UnicodeDecodeError: 'cp949'`(S11-01) | MODEL_MANIFEST.json 을 utf-8 로 읽음 |
| install 재실행마다 이미지 8.5GB 재적재(11분) | 같은 이미지 ID 가 있으면 건너뜀(재실행 1분) |

## 8. 잔여 문제와 해결 방법
| 문제 | 해결 방법 |
|---|---|
| Docker Hub 신규 태그 미업로드 | 저장소가 public(정책은 private 만). (a) private 전환 후 `push.sh --tag 11a5adff backend`(PAT 필요) 또는 (b) 공개 배포 허용으로 정책 변경 — 사용자 결정. 오프라인 패키지 설치에는 영향 없음 |
| 모델 가중치 없음 | 온라인 `restore.sh models --pull`, 오프라인은 ai07 반출 승인 후 `backup.sh models --from-host` → `restore.sh models <백업>` |
| 운영 데이터(DB·S3) 이전 | 운영 담당 승인 후 읽기 전용 덤프 + `migrate-from-s3.sh` → `check-db-keys.sh` |
| 화상 | Linux+공인 IP 서버, TURN 값 설정, 프론트 TURN 주소 수정 후 `media-check.sh` |
| 백엔드 이미지 CVE(14C/57H, 운영과 동일) | 영향 검토: Critical 도달 경로 없음, 외부 도달 가능 High 6건(DoS 계열) — BACKEND_CVE_REVIEW.md. Spring Boot 3.5.x 상향은 별도 태그+전체 회귀 |
| 계정당 기존 refresh_tokens 행 | 롤백 호환용으로 유지(무해). 장기적으로 기기 세션만 쓰면 제거 가능 |

## 9. 매뉴얼 반영 사항
INSTALL_MANUAL_NOTES.md(설치 매뉴얼용), USER_MANUAL_NOTES.md(사용 매뉴얼용) — 실제 실행한 명령·결과·화면만 수록.
패키지 경로·용량·파일 목록은 패키지의 `PACKAGE_MANIFEST.md` 와 `checksums/SHA256SUMS`.

## 10. 종결 작업 결과(2026-12-01 20시대, 이후 개발 종결)
| 항목 | 결과 | 근거 |
|---|---|---|
| 기존 패키지 보존 | `C:\Users\YJU\StudyBridge-Handover-20261201` 그대로(체크섬 재검증). 변경분은 새 판 `StudyBridge-Handover-20261201-r2` 로 만들고 체크섬·매니페스트 새로 생성 | S16 |
| GitHub 반영 | `feature/portable-docker` e7573f8d→**d8bce086**(fast-forward), `feature/android-portable` **e17b4b44**(새 원격 브랜치). main(751b1cb9) 무변경. 민감정보 검사: 실제 비밀 0, 개인키·토큰 0, 바이너리 0(저장소가 public 이라 공인 IP·호스트도 확인 — 예시 값뿐). 종결 커밋은 같은 방식으로 추가 반영 | S14-01 |
| `feature/studybridge-unified` | b2286afb. 최종 Portable 대비 누락 2커밋(984fce24 문서, d8bce086 package.sh 매니페스트) — fast-forward 가능·충돌 없음. Android 브랜치·원격 main 과도 merge-tree 충돌 없음. 그 작업트리에 미추적 `ops/studybridge/`(50개 파일, 진행 중)가 있어 건드리지 않음. main 병합 안 함 | 분석 |
| Docker Hub | 신규 태그 미업로드(정책 불충족 — 저장소 public). 기존 `4db38372` 3개 그대로 | BACKEND_CVE_REVIEW.md |
| Ollama 실행 이미지 포함 | **포함·무결성 PASS** — `studybridge-offline/ollama:0.24.0`(텍스트)·`:0.40.11`(비전), tar 안 blob SHA-256·이미지 ID·태그 일치(13개 이미지 전체 PASS), offline compose 가 이 태그를 사용 | S14-02 |
| 모델 자동 설치 스크립트 | 이미 있음(`restore-models.ps1 -PullText -PullVision -PullHf`, `restore.sh models/hf --pull`). **결함 2건 수정**: 오프라인 패키지 설치 PC 에서 도우미 이미지를 Docker Hub(개발자 개인 저장소 포함)에서 받으려 함 → 로컬 `studybridge-offline/*` 우선, Windows Git Bash 경로 변환으로 모델 백업 복원·백업 실패 → `MSYS_NO_PATHCONV`. 가짜 백업으로 경로 검증(다운로드·추론 없음) T1~T4 PASS | S15-01~05 |
| 모델 없이 일반 기능 / 설치 후 AI 활성화 | 일반 기능 PASS(새 설치 API 25 PASS). 설치 후 활성화: 설정 수준 확인 — 요청마다 `OLLAMA_MODEL`·`VISION_MODEL` 사용, FastAPI 헬스는 Ollama 응답만 확인, 재시작 불필요. 실제 AI 답변은 NOT TESTED(모델 미설치·추론 금지) | S11-04, 코드 확인 |
| Docker Hub·GitHub 없이 복원 | 이미지 tar 무결성 PASS, git bundle 검증·오프라인 clone PASS, offline compose `pull_policy: never` | S14-02 |
| 기존 개발자 인증정보 불필요 | 오프라인 설치·복원·APK 재빌드에 Docker Hub·AWS·GitHub 계정·PAT 불필요(MinIO 기본, AWS 키는 MinIO 용 자동 생성, 외부 키는 선택). 패키지 README 에 명시 | PACKAGE_README.md |
| 매뉴얼 반영 자료 | 패키지 `manual-materials/`(명령·실행 로그·실제 화면 3세트·설정 예시, 색인 README) | manual/README.md |
| 회귀 테스트(변경 파일만) | 정적 100/100, bash -n·PowerShell 파서, 모델 스크립트 T1~T4 PASS, 패키지 checksums | S15, S16 |
