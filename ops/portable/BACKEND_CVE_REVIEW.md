# 백엔드 이미지 Critical·High 취약점 영향 검토 (2026-12-01)

대상: 최종 `kimdohyen/studybridge-backend:11a5adff` ↔ 운영 기준 `4db38372`. 도구: `docker scout cves --only-severity critical,high --format sarif`.
증빙: `state/android-integration-20261201/logs/S14-03-backend-cve-compare.log`, SARIF 원본 `reports/cve/*.sarif.json`.

## 1. 결과
* **Critical 14 · High 57**(71건, 18개 패키지) — 전부 Java 의존성(Spring Boot 3.2.4 BOM: Tomcat 10.1.19, Netty 4.1.107, Jackson 2.15.4, Spring 6.1.5, Spring Security 6.2.3, pgjdbc 42.6.2). OS 패키지 Critical·High 0.
* **11a5adff 와 4db38372 의 목록이 같다(추가 0·제거 0)** — 이번 보안 수정은 애플리케이션 코드만 바꿨고 의존성은 운영과 같다.
* 실행 형태(실측): 서블릿 Tomcat(`Tomcat started on port 8080 (http)`), TLS 는 nginx 에서 종료, Tomcat HTTP/2 꺼짐, `web.xml`·Tomcat Realm/DIGEST/FORM/CLIENT_CERT 인증 없음(JWT + Spring Security 필터), Netty 는 클라이언트로만 사용(WebClient, OpenVidu `SslContextBuilder.forClient()`), 서버는 LAN 주소에만 바인드.

## 2. Critical 14건 — 이 배포에서 도달 가능한 것 없음
| CVE | 패키지 | 성립 조건(권고문) | 이 배포 |
|---|---|---|---|
| CVE-2025-24813 | tomcat | 쓰기 가능한 Default Servlet + partial PUT | Spring Boot 는 Default Servlet 미등록 → 불가 |
| CVE-2026-29145 | tomcat | CLIENT_CERT 인증 | 미사용 → 불가 |
| CVE-2026-41293 | tomcat | HTTP/2 요청 헤더 | HTTP/2 꺼짐(nginx→Tomcat HTTP/1.1) → 불가 |
| CVE-2026-43512, CVE-2026-65905 | tomcat | DIGEST 인증 | 미사용 → 불가 |
| CVE-2026-43515, CVE-2026-65182, CVE-2026-55276 | tomcat | 서블릿 security-constraint / effective web.xml 로깅 | web.xml·SecurityConstraint 없음 → 불가 |
| CVE-2026-68525 | tomcat | FORM 인증 | 미사용 → 불가 |
| CVE-2026-75595 | netty-handler | SNI 기반 mTLS 를 하는 Netty TLS **서버** | Netty TLS 서버 없음(클라이언트만) → 불가 |
| CVE-2026-47884 | spring-webmvc | XsltView + `/**` 뷰 렌더링 | XsltView 없음(REST JSON) → 불가 |
| CVE-2026-47892 | spring-webflux | DispatcherServlet 위 WebFlux 함수형 엔드포인트 | RouterFunction 없음 → 불가 |
| CVE-2024-38821 | spring-security-web | WebFlux 보안 + 정적 리소스 | 서블릿 보안만 사용 → 불가 |
| CVE-2026-22732 | spring-security-web | 응답 헤더 미기록(영향 버전 5.7·5.8·6.3~7.0) | 6.2.3 은 권고문 영향 범위 밖(스캐너 매칭이 넓음). 영향이 있어도 HSTS 는 nginx 가 추가(A01) → 낮음 |

## 3. High 57건
| 분류 | 건수 | 내용 |
|---|---|---|
| 도달 불가(전제 기능 미사용) | 32 | Tomcat 15(JSP·rewrite valve·WebDAV·JNDIRealm·LockOutRealm·OCSP·클러스터·JsonAccessLogValve·WebSocket 클라이언트·HTTP/2·Tomcat TLS), Jackson 6(다형성 타입·`@JsonTypeInfo`·`@JsonIdentityInfo`·XML 날짜·`DataInput` 파서), Spring 함수형 정적 리소스 4·JavaScriptUtils 1·UriComponentsBuilder 1·EndpointRequest 1·메서드 보안 1·SpEL 1, BCrypt 72바이트 초과 1(비밀번호 8~16자 제한), pgjdbc 1(악성 DB 서버 필요 — DB 는 내부 컨테이너) |
| Netty(외부 도달 불가) | 19 | Netty 를 서버로 쓰지 않으므로 서버 쪽 결함은 외부에서 닿지 않고, 클라이언트 쪽 결함은 상대가 내부 컨테이너(FastAPI·Redis·OpenVidu)·Docker 내장 DNS 뿐. 19건을 개별 권고문으로 나눠 확인하지는 않았다 |
| **외부에서 도달 가능(가용성·DoS 계열)** | 6 | Tomcat CVE-2025-48988·CVE-2025-52520(멀티파트 한도), CVE-2026-24880(청크 확장 요청 스머글링 — 앞단 nginx 가 청크를 다시 인코딩하므로 완화 가능성 높음, 실측 안 함), jackson-core CVE-2026-68494(입력 처리 자원 소모), Spring CVE-2026-41842(정적 리소스 해석 DoS, webmvc·webflux 2건) |

합계 32 + 19 + 6 = 57.

## 4. 결론과 배포 정책 판정
* 취약점 기준: **운영 기준선 대비 신규 Critical·High 0, Critical 도달 경로 없음** → 충족. 잔여 위험은 외부 도달 가능한 High 6건(DoS 계열)이며 LAN 바인드·nginx 앞단·대부분 인증 필요로 노출이 제한된다.
* 수정 방법: Spring Boot 3.2.4 → 3.5.x(Tomcat 10.1.4x+, Netty 4.1.13x, Jackson 2.19) 상향은 런타임 의존성 변경이라 **별도 태그 + 전체 회귀 후**(ADR-0002 D8). 이번 종결 작업에서는 개발하지 않는다.
* **Docker Hub 업로드: 미실행.** push 정책(`scripts/push.sh`)의 '대상 저장소가 private' 조건이 **불충족** — `kimdohyen/studybridge-{backend,frontend,fastapi}` 세 저장소 모두 `is_private=false`(익명 Hub API·익명 레지스트리 manifest 조회 200, 2026-12-01 20:1x 확인). 기존 태그는 각 저장소 `4db38372` 하나뿐이고 변경하지 않았다.
  결정 필요: (a) 저장소를 private 로 바꾼 뒤 `push.sh --tag 11a5adff backend`(PAT 필요), 또는 (b) 공개 배포를 허용하도록 정책 변경(이미지 레이어 비밀 스캔 위반 0 — 이 경우 학생은 계정 없이 pull 가능). 어느 쪽이든 오프라인 패키지로는 Docker Hub 없이 설치된다.
