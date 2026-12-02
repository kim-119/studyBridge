# TURN 자격증명 하드코딩 — 영향 범위와 개선안

> 실제 자격증명 값은 이 문서·로그·보고서 어디에도 적지 않았다(길이 48자, 값 대조는 로컬에서만 수행).
> 이번 작업에서는 **운영 TURN 비밀번호 교체·운영 서비스 변경을 하지 않았다** — 아래 §4 는 개선안이다.

## 1. 무엇이 문제인가
그룹스터디 화상(OpenVidu + coturn)에 쓰는 운영 EC2 coturn 의 **장기 고정 자격증명**(username/credential)이 웹 프론트엔드 소스에 문자열로 들어 있다.
브라우저·앱이 ICE 서버로 쓰기 위해 받아야 하는 값이라, 소스·빌드 결과물·배포물 어디에나 그대로 실린다. 이 값을 가진 누구나 운영 TURN 서버를
릴레이(트래픽 중계)로 쓸 수 있다(대역폭 비용·남용 위험). 기간 제한이 없어 한 번 노출되면 교체 전까지 계속 유효하다.

## 2. 위치와 영향 범위(2026-12-01~02 확인, 값 미출력)
| 위치 | 확인 결과 | 공개 여부 |
|---|---|---|
| 웹 소스 `frontend/src/components/StudyRoom.jsx`(ICE 서버 목록, `credential` 필드) | 포함 — 브랜치 feature/portable-docker·feature/studybridge-unified(4db38372 계열) | GitHub **Public** 저장소 |
| 웹 소스 `frontend/src/utils/webrtc/iceServers.js`(기본값 상수) | 포함 — main 계열(Android 소스 기준 브랜치) | Public |
| GitHub 원격 브랜치 | `main`(751b1cb9): 2개 파일, `LLM-clean`(운영 배포 브랜치, 4db38372): 1개, `feature/portable-docker`(424bb534): 1개 | Public — 최초 커밋 `b72a4830`(2026-06-24) 이후 계속 공개 |
| Android 소스(feature/android-portable e17b4b44 스냅샷) | 2개 파일(위와 같은 웹 소스 — 앱 번들이 같은 frontend 프로젝트에서 빌드) | 원본 저장소 공개 여부는 확인 범위 밖 |
| APK `StudyBridge-portable-e17b4b44.apk` | 포함 — `assets/public/assets/app-*.js` 1개(release_gate 실측) | 이 패키지 `app/release/`, 인수인계 패키지 |
| Frontend 이미지 `kimdohyen/studybridge-frontend:4db38372`(= 통합 태그 `kimdohyen/studybridge:frontend-4db38372`, 미게시) | 포함 — `/usr/share/nginx/html/assets/index-*.js` 1개(release_gate 실측) | Docker Hub **Public**(익명 pull 200, pull 21회) |
| 운영 웹사이트 | 같은 번들을 모든 방문자에게 제공(구조상) | 공개 |
| Backend 이미지 11a5adff · backend 소스 | 미포함(소스 0건, app.jar 항목 0건) | — |
| 통합 저장소 새 이미지 `database-r20261202`·`app-r20261202` | 미포함(release_gate PASS) | Private 저장소 kimdohyen/studybridge |
| 이 패키지의 문서·스크립트·보고서 자료 | 미포함(평문 검사 0건). 단 패키지 안의 frontend 이미지 tar 와 APK 에는 들어 있다 | 배포 패키지 zip 은 내부 인수인계용 — **외부 공개 업로드 금지** |

### Private 전환만으로 해결되지 않는 이유
* GitHub 저장소가 Public 이고 2026-06-24 부터 이력에 남아 있다 — Docker Hub 를 Private 으로 바꿔도 이미 복제·캐시된 값은 회수할 수 없다.
* 웹 클라이언트는 구조상 ICE 자격증명을 받아야 한다 — 저장소를 모두 비공개로 해도 운영 웹 번들을 연 사람은 값을 얻는다.
* 따라서 **해결은 "값 교체 + 짧은 수명의 자격증명 발급 구조"** 뿐이다.

## 3. 이번 작업에서 한 조치(운영 무변경)
* 통합 배포 패키지에서 Android/웹 **소스 아카이브 제외**, 문서·보고서에서 값 미기재
* Frontend 이미지·APK 의 **신규 외부 업로드 보류** — 통합 Private 저장소에도 `frontend` 태그는 올리지 않았고, `app` 이미지는 APK 를 넣지 않고(마운트) 게시
* 게시 게이트 `tools/release_gate.py` 추가: 금지 문자열 목록(저장소 밖 파일)을 받아 이미지 tar·APK 를 전부 풀어 검사 — 현재 frontend·APK 는 FAIL, database·app 은 PASS(실측 U06)
* 통합 배포의 화상 기능은 기본 꺼짐(`--profile media`), 통합 배포의 coturn 은 설치 시 **새 비밀번호를 랜덤 생성**(`TURN_PASSWORD`)하지만,
  현재 프론트 번들은 하드코딩된 운영 EC2 TURN 을 바라보므로 통합 배포 화상은 이 개선 전까지 BLOCKED 로 둔다

## 4. 개선안 — 서버가 유효기간이 제한된 TURN 자격증명을 발급(TURN REST API 방식)
### 4.1 구조
```
브라우저/앱 ──(JWT)──> Spring GET /api/webrtc/ice-servers ──> { username: "<만료시각>:<userId>",
                                                                credential: base64(HMAC-SHA1(TURN_AUTH_SECRET, username)),
                                                                urls: [turn:<서버>:3478?transport=udp, turn:<서버>:3478?transport=tcp],
                                                                ttlSeconds: 3600 }
브라우저/앱 ──(위 값으로 ICE)──> coturn(--use-auth-secret --static-auth-secret=$TURN_AUTH_SECRET) — 만료시각이 지난 username 은 거부
```
* 비밀(`TURN_AUTH_SECRET`)은 서버 환경변수에만 있다(코드·번들·이미지·저장소에 없음). 클라이언트에는 수명이 짧은 파생 값만 간다.
* 사용자별 username 이라 남용 시 추적·차단이 가능하다.

### 4.2 구현 항목
| 구성요소 | 변경 |
|---|---|
| coturn | `--lt-cred-mech --user=…` 제거 → `--use-auth-secret --static-auth-secret=${TURN_AUTH_SECRET}`, `--realm` 유지, 필요 시 `--user-quota`·`--total-quota`·`--max-bps` 로 남용 제한 |
| Spring | `GET /api/webrtc/ice-servers`(인증 필수, 그룹 참여자만, 분당 요청 제한). username=`(now+ttl):userId`, credential=Base64(HmacSHA1(secret, username)). 설정 `TURN_AUTH_SECRET`, `TURN_URLS`, `TURN_TTL_SECONDS`(기본 3600) |
| Frontend(웹·앱 공통) | `StudyRoom.jsx`·`utils/webrtc/iceServers.js` 의 문자열 상수 삭제 → 방 입장 직전 API 로 받아 `setAdvancedConfiguration({ iceServers })`. 재연결 시 다시 요청. 응답 실패 시 STUN 만 사용(평문 기본값 금지) |
| OpenVidu/KMS | 서버 측 미디어 서버용 TURN 은 클라이언트에 배포되지 않는 **별도 서버 전용 자격증명**(환경변수 `KMS_TURN_URL`)으로 분리 |
| 테스트 | ① 만료 전 credential 로 TURN Allocate 성공 ② 만료 후 거부 ③ 서명 변조 거부 ④ 번들·APK·이미지에서 옛 값 검색 0건(배포 게이트) |

### 4.3 적용 순서(운영 담당자, 이번 작업 범위 밖)
1. Spring 발급 API + 프론트 수정 → 테스트(위 ①~④)
2. 새 프론트·백엔드 배포(운영) → 3. coturn 을 auth-secret 방식으로 전환(이 시점부터 **옛 고정 자격증명 무효**) → 옛 사용자 계정 삭제
4. 새 frontend 이미지·APK 재빌드 → 옛 값 0건 확인 → 그 뒤에만 Docker Hub(Private)·APK 배포 재개
5. Git 이력: 교체 후에는 이력의 옛 값이 쓸모없어진다. 이력 재작성(BFG 등)은 협업자 영향이 커 선택 사항
6. 운영 TURN 사용량 로그를 확인해 노출 기간(2026-06-24 이후) 동안 비정상 릴레이가 있었는지 점검

### 4.4 보안 해결 후 Frontend·실제 APK 배포용 App 이미지 게시 준비(이번 작업에서 준비만)
| 단계 | 내용 | 준비물 |
|---|---|---|
| 1 | 웹 소스에서 하드코딩 제거 + 발급 API 적용(§4.2) 후 frontend 프로덕션 빌드(`ops/portable/docker/frontend.Dockerfile`) | 새 커밋 `<sha>` |
| 2 | 태그 `kimdohyen/studybridge:frontend-<sha>`(+ 별칭 `frontend`) | `images.lock.tsv` 의 FRONTEND 행 원천을 `-` → digest 로 |
| 3 | 같은 커밋으로 APK 재빌드(서버별 주소·CA) → `scripts/update-apk.ps1` 로 app/release 갱신 | build-info.json |
| 4 | 필요 시 서버 전용 APK 내장 이미지: `docker/app-with-apk.Dockerfile` → `app-<버전>-apk` | |
| 5 | 게시 게이트: `SB_FORBIDDEN_FILE=<옛 값 목록> python -I tools/release_gate.py <frontend tar> <APK> <app tar>` → **PASS 여야만** push | 옛 값 목록 파일은 저장소·패키지 밖 |
| 6 | 레이어 비밀 스캔·CVE·Private 상태·승인 확인 후 push, 레지스트리 digest 기록 | `docs/IMAGES.md` |

## 5. 함께 확인한 기본값(참고)
* Spring 내부 API 키(`AI_SERVER_API_KEY`): 코드·`application.yml`·루트 docker-compose.yml 모두 **환경변수 참조뿐이고 리터럴 기본값은 없다**(없으면 빈 값).
  2026-12-02 정정 — 처음 조사에서 `${AI_SERVER_API_KEY:` 플레이스홀더 구문을 20자 기본값으로 잘못 읽었다.
* `DB_PASSWORD`·`EXHIBIT_INITIAL_PASSWORD` 기본값은 숫자 4자리 개발용 리터럴 — 운영·통합 배포 모두 환경변수로 재정의(운영 보안 개선 대상: 기본값 제거 권고).
