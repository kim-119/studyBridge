# 노출된 인증정보 교체 절차 (2026-12-01 보안 수정 후속)

운영 서버(EC2·RDS)는 이번 작업에서 변경하지 않았다. 아래는 **운영 담당자가 직접** 수행할 절차와 Portable 설치의 기본 동작이다.

## 1. 노출 내역

| 항목 | 노출 경로 | 영향 | 이번 코드 수정 |
|---|---|---|---|
| 관리자 `admin@studybridge.com` 비밀번호 | 공개 저장소 `AdminInitializer.java` 하드코딩 + 최초 기동 시 로그에 평문 출력 | 관리자 권한 탈취 | 하드코딩·로그 출력 제거, `ADMIN_INITIAL_PASSWORD` 로만 최초 생성, 이전 기본값 사용 시 경고/선택 교체 |
| 전시 체험 계정 test1~4 | `application.yml` 의 `EXHIBIT_INITIAL_PASSWORD` 기본값(약함) | 체험 계정 무단 사용 | Portable 기본 `EXHIBIT_PROVISION_ON_STARTUP=false` |
| `/api/test/**` | 인증 없이 공개(시드 10,000행 삽입, 채팅 이력 건수 조회) | DB 오염·정보 노출 | 컨트롤러 기본 비활성 + 켜도 ADMIN 만 |
| refresh 토큰을 access 로 사용 | 토큰 유형 클레임 없음 | 탈취된 refresh(7일)로 API 직접 호출 | `typ`·`iss`·`jti` 도입, 필터는 access 만 인증 |

## 2. 운영(studybridge.co.kr) 교체 절차 — 새 백엔드 배포 전후

1. **관리자 비밀번호 교체(가장 먼저)**
   * 방법 A: 웹에서 관리자 로그인 → 마이페이지 비밀번호 변경(`PUT /api/users/password`). 변경 즉시 모든 기기의 refresh 세션이 폐기된다(새 백엔드).
   * 방법 B(로그인 불가 시): 서버 비밀 파일에 `ADMIN_INITIAL_PASSWORD=<12자 이상 랜덤>`, `ADMIN_ROTATE_DEFAULT_PASSWORD=true` 를 넣고 Spring 재기동 →
     로그 `공개된 이전 기본 비밀번호를 ... 교체했습니다` 확인 → 두 값을 **즉시 제거**하고 재기동(이후 기동마다 교체가 반복되지 않도록).
   * 확인: 재기동 로그에 `공개된 이전 기본 비밀번호를 사용 중` 경고가 없어야 한다.
2. **과거 로그 정리**: 이전 버전이 남긴 `[어드민 초기화 완료] ... 비밀번호:` 줄이 있는 로그 파일(EC2 컨테이너 로그·백업)을 확인해 접근 제한 또는 폐기.
3. **체험 계정**: 전시 종료 후 관리자 화면에서 정지(ban)하거나 `EXHIBIT_INITIAL_PASSWORD` 를 강한 값으로 바꾸고 해당 계정 비밀번호 변경.
4. **세션 전체 무효화가 필요하면** `JWT_SECRET` 을 새 랜덤(32바이트 이상)으로 교체 → 모든 사용자 재로그인(access·refresh 모두 무효).
5. `AI_SERVER_API_KEY`(Spring↔FastAPI)도 과거 예시 값이 저장소 이력에 있었으므로 운영 값이 그와 다른지 확인(같으면 양쪽 동시 교체).

## 3. Portable 기본 동작
* `install.sh|ps1` 가 `ADMIN_INITIAL_PASSWORD` 를 랜덤 생성해 `.env` 에 넣는다(화면·로그에 출력하지 않음). 관리자 이메일은 `ADMIN_EMAIL`.
* 첫 로그인 후 비밀번호를 바꾸고, `.env` 의 `ADMIN_INITIAL_PASSWORD` 는 지워도 된다(이미 있는 관리자는 바꾸지 않는다).
* `.env`·`tls/ca.key` 는 인수인계 시 **별도 안전 매체**로 전달하고 공개 패키지·저장소에 넣지 않는다.
