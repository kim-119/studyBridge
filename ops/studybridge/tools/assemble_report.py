#!/usr/bin/env python3
"""최종보고서 수정 자료 폴더 조립(빌드 PC 전용). 요청 순서(1~16)대로 번호 폴더를 만든다.
  python -I tools/assemble_report.py <report-materials 폴더> <최종 패키지 폴더(final2/StudyBridge)> <iter1 폴더> <logs-final 폴더>
이미 있는 폴더(04_데이터베이스_ERD_스키마, 04_주요모듈_소스코드_설명, 10_SBOM)는 이동·재사용한다. 비밀값은 복사하지 않는다(.env·tls·state 의 state 파일 제외).
"""
import glob
import os
import shutil
import sys

RM, PKG, ITER1, LOGS = sys.argv[1:5]
H = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # ops/studybridge


def d(name):
    p = os.path.join(RM, name)
    os.makedirs(p, exist_ok=True)
    return p


def cp(src, dst_dir, name=None):
    shutil.copyfile(src, os.path.join(dst_dir, name or os.path.basename(src)))


def mv_dir(old, new):
    o, n = os.path.join(RM, old), os.path.join(RM, new)
    if os.path.isdir(o) and not os.path.exists(n):
        os.rename(o, n)


# 기존 산출물 이동(서브에이전트 문서·SBOM)
mods = os.path.join(RM, "04_주요모듈_소스코드_설명")
mv_dir("10_SBOM", "15_SBOM")

f01 = d("01_Docker_Compose_최종구성도")
cp(os.path.join(PKG, "compose.yaml"), f01)
cp(os.path.join(PKG, ".env.example"), f01, "env.example.txt")
cp(os.path.join(PKG, "docs", "ARCHITECTURE.md"), f01, "Compose_구성도_및_아키텍처.md")

f02 = d("02_전체_시스템_아키텍처")
cp(os.path.join(PKG, "docs", "ARCHITECTURE.md"), f02)
cp(os.path.join(PKG, "docs", "AWS_INDEPENDENCE.md"), f02)
cp(os.path.join(PKG, "docs", "AI_EXTERNAL.md"), f02)

f03 = d("03_컨테이너별_역할_포트_명세")
with open(os.path.join(f03, "컨테이너_포트_명세.csv"), "w", encoding="utf-8-sig", newline="") as fh:
    fh.write("서비스,이미지,내부포트,호스트공개(기본),네트워크,역할,헬스체크,재시작정책,볼륨\n")
    rows = [
        ("fastapi", "kimdohyen/studybridge-fastapi:4db38372", "8000", "없음", "sb-internal;sb-ai", "AI 서버 앱(hotfix_main:app, OpenAPI 79)", "GET /health", "unless-stopped", "fastapi_models:/models/hf"),
        ("spring", "kimdohyen/studybridge-backend:11a5adff", "8080", "없음", "sb-internal;sb-edge", "REST·JWT·JPA·STOMP·SSE 중계·presign", "/api/app/version <500", "unless-stopped", "-"),
        ("database", "pgvector/pgvector:0.8.2-pg16", "5432", "없음", "sb-internal", "PostgreSQL 16 + pgvector(54 테이블)", "pg_isready(TCP)", "unless-stopped", "database_data"),
        ("frontend", "kimdohyen/studybridge-frontend:4db38372", "80", "127.0.0.1:8088", "sb-edge", "React 빌드 + nginx(SPA·/api·/ws-group)", "GET /", "unless-stopped", "-"),
        ("app", "nginx:1.27-alpine", "80", "127.0.0.1:8089", "sb-edge", "Android APK 배포·다운로드", "GET /healthz", "unless-stopped", "app/www, app/release(바인드)"),
        ("tls-proxy", "nginx:1.27-alpine", "443", "<서버IP>:8443", "sb-edge", "HTTPS 단일 진입점", "127.0.0.1:8081/healthz", "unless-stopped", "tls/server.crt·key(바인드)"),
        ("redis", "redis:7.4.9-alpine", "6379", "없음", "sb-internal", "기기별 refresh 세션·캐시", "redis-cli ping", "unless-stopped", "cache_data"),
        ("minio", "Chainguard MinIO RELEASE.2026-11-23", "9000", "없음", "sb-internal;sb-edge", "S3 호환 파일 저장소", "mc ready local", "unless-stopped", "storage_data"),
        ("minio-init", "Chainguard mc RELEASE.2025-08-13", "-", "없음", "sb-internal", "버킷·정책·앱 사용자·APK 메타 게시(1회)", "종료코드 0", "no", "-"),
        ("openvidu(media)", "openvidu/openvidu-dev:2.30.0", "4443", "없음", "sb-edge", "그룹 화상(선택, Linux)", "-", "on-failure", "-"),
        ("coturn(media)", "coturn/coturn:4.6", "3478, 49160-49200/udp", "host network", "host", "TURN(선택, Linux+공인 IP)", "-", "unless-stopped", "-"),
    ]
    for r in rows:
        fh.write(",".join('"' + c + '"' for c in r) + "\n")
cp(os.path.join(PKG, "docs", "ARCHITECTURE.md"), f03, "컨테이너_포트_명세_상세(ARCHITECTURE §2~4).md")

f04 = d("04_데이터베이스_ERD_스키마")
cp(os.path.join(PKG, "docs", "DATABASE.md"), f04)

f05 = d("05_DDL_DML_DCL")
for f in sorted(glob.glob(os.path.join(PKG, "database", "init", "*"))):
    cp(f, f05)
cp(os.path.join(PKG, "database", "patches", "001-code-compat.sql"), f05, "patch-001-code-compat.sql")
cp(os.path.join(PKG, "database", "sample", "sample-data.sql"), f05, "DML-sample-data.sql")

f06, f07, f08, f09 = d("06_FastAPI_주요모듈_소스코드"), d("07_SpringBoot_주요모듈_소스코드"), d("08_Frontend_주요모듈_소스코드"), d("09_Android_주요모듈_소스코드")
for name, dst in [("FastAPI_AI서버_모듈설명.md", f06), ("SpringBoot_백엔드_모듈설명.md", f07),
                  ("Frontend_React_모듈설명.md", f08), ("Android_앱_모듈설명.md", f09)]:
    src = os.path.join(mods, name)
    if os.path.exists(src):
        shutil.move(src, os.path.join(dst, name))
cp(os.path.join(PKG, "docs", "ANDROID_APP.md"), f09, "Android_배포_설치_재빌드.md")
if os.path.isdir(mods) and not os.listdir(mods):
    os.rmdir(mods)

f10 = d("10_DockerHub_이미지_Digest")
cp(os.path.join(PKG, "docs", "IMAGES.md"), f10)
cp(os.path.join(PKG, "images", "images.lock.tsv"), f10)

f11 = d("11_설치매뉴얼_수정자료")
cp(os.path.join(PKG, "README.md"), f11, "설치매뉴얼_본문(패키지 README).md")

f12 = d("12_사용매뉴얼_수정자료")
cp(os.path.join(PKG, "docs", "ANDROID_APP.md"), f12, "앱_설치_사용.md")
cp(os.path.join(PKG, "docs", "AI_EXTERNAL.md"), f12, "AI_기능_사용조건.md")

f13 = d("13_테스트결과서")
cp(os.path.join(PKG, "docs", "TEST_RESULTS.md"), f13)
lg = d(os.path.join("13_테스트결과서", "logs"))
for f in sorted(glob.glob(os.path.join(ITER1, "logs", "*.log"))) + sorted(glob.glob(os.path.join(LOGS, "*.log"))):
    cp(f, lg)
js = d(os.path.join("13_테스트결과서", "api_reports"))
for f in sorted(glob.glob(os.path.join(ITER1, "StudyBridge", "state", "api-*report*.json"))):
    cp(f, js)

f14 = d("14_ADR")
for f in sorted(glob.glob(os.path.join(PKG, "docs", "adr", "*.md"))):
    cp(f, f14)

d("15_SBOM")
f16 = d("16_보안취약점_제약사항")
cp(os.path.join(PKG, "docs", "SECURITY.md"), f16)
cp(os.path.join(PKG, "docs", "TURN_CREDENTIAL_REMEDIATION.md"), f16)
print("assembled", RM)
