# ADR-0003: AWS S3 → MinIO(Chainguard), 단일 HTTPS 진입점(사설 CA), Android Portable 빌드, 오프라인 이미지 패키지

**Date**: 2026-12-01
**Status**: accepted(사용자 승인: S3 대체=MinIO 구현, MinIO 이미지=Chainguard, qwen3:14b 유지·이 PC 추론 금지) / D7·D8 은 proposed
**Deciders**: 사용자(kimdohyen), Claude Code(Windows 세션)
**Relates**: ADR-0001(버전 고정 기준선), ADR-0002(모델 공식 다운로드 우선)

## Context

AWS(EC2·RDS·S3) 종료 후 제3자(2027년 학생·담당 교수)가 독립 서버에서 웹과 Android 앱을 쓰게 하려면:
1. **파일 저장소**: Spring 은 자료·프로필·PDF·배너·APK 를 전부 S3 에 두고 **presigned URL** 로만 내려준다(바이트 스트리밍 없음).
   `S3Config` 에 엔드포인트 지정 수단이 없어 S3 없이는 업로드부터 500. SigV4 는 Host 를 서명하므로 클라이언트가 실제로 접근하는 주소로 서명해야 한다.
2. **Android**: Capacitor WebView 오리진 `https://localhost`, `allowMixedContent:false`, 모바일 빌드가 `https://` API 만 허용 →
   독립 서버도 HTTPS 여야 하고 앱이 그 인증서를 신뢰해야 한다. 운영 TLS 검증 끄기·전역 평문 허용은 금지(사용자 지시).
3. **MinIO 공식 이미지**: 2026-12-01 실측 — `docker.io/minio/minio`·`minio/mc` = `denied/authentication required`(Hub API 404),
   `quay.io/minio/minio` = 401. 익명 pull 불가.
4. **장기 보존**: 외부 레지스트리가 사라져도 같은 이미지로 복원해야 한다(사용자 요구). `docker load` 는 RepoDigests 를 복원하지 못할 수 있다.

## Decision

| # | 결정 | 상태 | 근거·검증(state/android-integration-20261201/logs) |
|---|---|---|---|
| D1 | Spring `S3Config` 에 `AWS_S3_ENDPOINT`(내부)·`AWS_S3_PUBLIC_ENDPOINT`(presign)·`AWS_S3_PATH_STYLE_ACCESS` 추가. **비우면 운영과 동일**(AWS 기본 엔드포인트, virtual-hosted). 학습일지 `STUDY_JOURNAL_S3_SSE_MODE=NONE` 추가(기본 S3 유지). DB 스키마 변경 없음(전 파일 컬럼이 이미 객체 키) | accepted | TDD RED 6 → GREEN 8/8, Linux 전체 702 tests 0 fail(P3-S3-*). 새 로컬 태그 `kimdohyen/studybridge-backend:4db38372-s3compat`(`sha256:00aa291d…`), 기존 `4db38372`(`sha256:d8406a32…`) 불변 |
| D2 | MinIO = `cgr.dev/chainguard/minio@sha256:fdbc0d5b…`(RELEASE.2026-11-23T00-10-37Z) + `minio-client@sha256:955cfc89…`(mc RELEASE.2025-08-13T08-35-41Z), digest 고정. 비루트(uid 65532), 콘솔 끔, 포트 비공개, 버킷 private, 앱 전용 사용자·버킷 한정 정책, 멱등 init | accepted | P4-MINIO-01~03: pull·버전·SBOM(SPDX 23/21 패키지, AGPL-3.0-or-later)·셸 실측(minio: sh 있음 / minio-client: bash 만, 둘 다 grep 없음) |
| D3 | 단일 HTTPS 진입점 `tls-proxy`(nginx, frontend 와 같은 베이스 digest). `/<버킷>/` → MinIO(**Host 보존**), 나머지 → frontend. 웹·앱·presigned URL 이 같은 주소 `https://SB_PUBLIC_HOST:SB_HTTPS_PORT` | accepted | 변조 서명 403·무서명 403·CORS(https://localhost) OK(B02), SSE·WSS 통과(A07·D02) |
| D4 | TLS = 사설 CA(10년, 재사용) + 서버 인증서(825일, SAN=공개호스트·localhost·127.0.0.1·10.0.2.2). 생성은 패키지에 든 백엔드 이미지의 OpenSSL(오프라인) | accepted | P4-TLS-01·02(멱등: 재실행 시 바이트 동일) |
| D5 | Android `portable` **빌드 타입**(flavor 아님): `.portable` applicationId, 디버그 서명, 빌드 시 생성 NSC = 평문 금지·시스템 CA + **지정 호스트에만** 번들 CA. API 주소는 기존 `VITE_API_BASE_URL` | accepted | flavor 는 `assembleDebug` 산출물 경로를 바꿔 CI·릴리스를 깨뜨림 → 배제. 실기 APK 검사(P6-11), 에뮬레이터 E2E 16/16(P6-22), 운영 경로 회귀 무변화(P6-31~33) |
| D6 | 오프라인 이미지: 이미지별 `docker save` + 고정 로컬 태그 `studybridge-offline/*` + `images.tsv`(원본 digest·이미지 ID) + SHA256SUMS, `compose.offline.yaml`(`pull_policy: never`) | accepted | P8-02(12개 8.3GB), P11-*(untag→load→ID 대조→격리 스택) |
| D7 | Portable 기본 `EXHIBIT_PROVISION_ON_STARTUP=false`(운영 기본 true 와 의도적 차이) — 제3자 설치에 약한 기본 비밀번호 계정이 생기지 않게 | proposed | ExhibitAccountInitializer 기본값 분석(감사 보고) |
| D8 | FastAPI 는 재빌드하지 않고 boto3 `AWS_ENDPOINT_URL_S3` 로 MinIO 사용 | accepted | P2-14: 컨테이너 안 boto3 head_bucket 200 |

## Alternatives

| 대안 | 배제 이유 |
|---|---|
| bitnamilegacy/minio:2025.7.23 | 2025-08 이후 동결, 2025-10 이후 MinIO 보안 수정 미반영(사용자 배제) |
| MinIO 소스 빌드 | 빌드 체인·유지보수 부담(사용자 배제) |
| SeaweedFS·Garage 등 다른 S3 호환 | 사용자 지정 MinIO. 아래 위험 발생 시 재검토 후보 |
| Spring 이 파일 바이트를 직접 스트리밍(로컬 디스크) | API 계약(presigned URL) 변경·6~8 파일 수정 + FastAPI 공유 볼륨 필요 |
| presign 을 요청 Host 별로 동적 서명 | 서비스 전반 수정, Host 헤더 신뢰 문제 |
| Android product flavor | 기존 CI(`app-debug.apk` 경로)·릴리스 서명 흐름 변경 |
| 전역 cleartext/`androidScheme: http` | 사용자 금지(평문), WebView 오리진 변경 |
| 사용자 설치 CA 신뢰(`src="user"`) | 기기마다 수동 설치 필요, 범위가 넓음 |

## Consequences / 장기 유지보수 위험

* **보안 점검(2026-12-01, P4-MINIO-04·05)**: 두 이미지 cosign keyless 서명 검증 통과(Rekor 투명성 로그, `chainguard-images/images` release 워크플로 신원).
  docker scout: Critical 0 / High 2 / Medium 1, **베이스 OS(Wolfi apk) 패키지 0건** — 전부 MinIO·mc 바이너리에 컴파일된 Go 의존성:
  High `CVE-2026-78661`(golang.org/x/net < 0.62.0), High `CVE-2026-73500`(go.etcd.io/etcd/client < 3.5.33 — etcd 연동은 이 단일 노드 구성에서 사용하지 않음),
  Medium `CVE-2026-97045`(x/net). 노출 범위: MinIO 는 호스트 포트 비공개, 클라이언트는 tls-proxy 의 버킷 경로(presigned GET)만 도달.
  **조치**: Chainguard 가 수정 빌드를 내면 새 digest 로 교체·재검증(`scripts/images.sh save` 재실행). Critical 이 나오거나 수정이 장기 지연되면
  유지보수 중인 S3 호환 대체재(SeaweedFS·Garage)와 비교 재평가 — 현 시점 Critical 없음으로 대체 보류.

* **Chainguard 무료 티어는 `latest` 만** 제공 — digest 가 언젠가 레지스트리에서 사라질 수 있다 → `images/` 의 tar 가 원본(오프라인 복원 경로가 1차). 갱신 시 새 digest 로 다시 검증·ADR 갱신.
* **mc 바이너리 버전 문자열이 `DEVELOPMENT.GOGET`** — 버전 추적은 이미지 내 SBOM(wolfi `mc-0.20250813.083541-r29`)으로만 가능.
* MinIO 라이선스 AGPL-3.0-or-later: 수정 없이 컨테이너로 내부 사용. 재배포(이미지 tar 동봉) 시 라이선스 고지·소스 위치(github.com/minio/minio, Chainguard SBOM) 안내 필요 → `licenses/` 안내 문서.
* 서버 IP/도메인이 바뀌면 **서버 인증서 재발급(CA 유지) + .env SB_PUBLIC_HOST + Android APK 재빌드**가 필요(presigned URL·NSC 호스트가 바뀜). 기존 객체·DB 는 그대로.
* 사설 CA 개인키(`tls/ca.key`)를 잃으면 새 CA → 이미 설치한 APK 는 신뢰 실패(재빌드·재설치). 백업 대상.
* 계정당 refresh 토큰 1개(기존 동작): 웹과 앱에 동시에 로그인하면 먼저 로그인한 쪽은 access 만료(30분) 후 재로그인.
