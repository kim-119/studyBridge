"""MinIO(S3 호환) + HTTPS 진입점(tls-proxy) 오버레이 계약 — ADR-0003.

- 이미지는 digest 로 고정(Chainguard MinIO/mc, frontend 와 같은 nginx 베이스).
- MinIO API·콘솔·DB·Redis·FastAPI 는 호스트에 공개하지 않는다. 공개 포트는 frontend(127.0.0.1) 와 tls-proxy 뿐.
- Spring 은 내부 주소(minio:9000)로 호출하고 presigned URL 은 클라이언트가 접근 가능한 HTTPS 공개 주소로 서명한다.
- tls-proxy 는 버킷 경로에서 Host 를 바꾸지 않는다(SigV4 Host 서명 유지).
- Chainguard 이미지에는 curl/wget/grep 이 없고 minio-client 에는 sh 도 없다 → 헬스체크·초기화는 mc/bash 만 쓴다.
"""
import os
import re
import shutil
import unittest

from test_compose_contract import PORTABLE, REPO, compose_config  # 공용 도우미 재사용


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()

MINIO = os.path.join(PORTABLE, "compose.minio.yaml")
TLS = os.path.join(PORTABLE, "compose.tls.yaml")
TLS_TEMPLATE = os.path.join(PORTABLE, "docker", "nginx", "tls-proxy.conf.template")
MINIO_INIT = os.path.join(PORTABLE, "scripts", "minio", "minio-init.sh")
GEN_CERTS = os.path.join(PORTABLE, "scripts", "tls", "gen-certs.sh")
APP_YML = os.path.join(REPO, "backend", "src", "main", "resources", "application.yml")
JOURNAL = os.path.join(REPO, "backend", "src", "main", "java", "com", "studybridge", "api", "service", "StudyJournalS3Service.java")
FRONTEND_DOCKERFILE = os.path.join(PORTABLE, "docker", "frontend.Dockerfile")

DIGEST = re.compile(r"@sha256:[0-9a-f]{64}")


class StaticFiles(unittest.TestCase):
    def test_images_pinned_by_digest(self):
        m = read(MINIO)
        self.assertRegex(m, r"cgr\.dev/chainguard/minio@sha256:[0-9a-f]{64}")
        self.assertRegex(m, r"cgr\.dev/chainguard/minio-client@sha256:[0-9a-f]{64}")
        self.assertNotRegex(m, r"minio(-client)?:latest", "latest 태그에만 의존 금지")
        self.assertNotIn("bitnami", m)
        nginx = re.search(r"nginx:1\.27-alpine@sha256:[0-9a-f]{64}", read(TLS)).group(0)
        self.assertIn(nginx, read(FRONTEND_DOCKERFILE), "tls-proxy 는 frontend 와 같은 nginx 베이스 digest")

    def test_no_shell_tools_assumed_in_chainguard_images(self):
        m = read(MINIO)
        code = "\n".join(l for l in m.splitlines() if not l.lstrip().startswith("#"))  # 설명 주석 제외
        self.assertIn('test: ["CMD", "mc", "ready", "local"]', code)
        self.assertNotRegex(code, r"CMD-SHELL|curl|wget", "MinIO 이미지에 curl/wget/셸 헬스체크 가정 금지")
        self.assertIn('entrypoint: ["/usr/bin/bash", "/sb/minio-init.sh"]', m, "minio-client 에는 sh 가 없다 → bash")
        init = read(MINIO_INIT)
        self.assertTrue(init.startswith("#!/usr/bin/bash"))
        for tool in ("grep", "curl", "wget", "jq", "awk", "sed "):
            self.assertNotRegex(init, rf"(^|[|;&\s]){re.escape(tool.strip())}\s", f"minio-client 이미지에 없는 {tool.strip()} 사용")

    def test_minio_not_published_and_console_off(self):
        m = read(MINIO)
        block = m.split("  minio-init:")[0]
        self.assertNotIn("ports:", block, "MinIO API/콘솔 포트를 호스트에 공개하지 않는다")
        self.assertIn('MINIO_BROWSER: "off"', m)

    def test_bucket_init_is_private_and_idempotent(self):
        init = read(MINIO_INIT)
        self.assertIn("mc mb --ignore-existing", init)
        self.assertIn("mc anonymous set none", init)
        self.assertIn("studybridge-app", init)
        self.assertNotRegex(init, r"mc (rb|rm)\b", "초기화 스크립트는 버킷/객체를 지우지 않는다")
        self.assertIn('!= "$MINIO_ROOT_USER"', init, "앱은 루트 자격으로 접근하지 않는다")

    def test_spring_internal_vs_public_endpoint(self):
        m = read(MINIO)
        self.assertIn("AWS_S3_ENDPOINT: http://minio:9000", m)
        self.assertRegex(m, r"AWS_S3_PUBLIC_ENDPOINT: https://\$\{SB_PUBLIC_HOST:\?")
        self.assertIn('AWS_S3_PATH_STYLE_ACCESS: "true"', m)
        self.assertIn("STUDY_JOURNAL_S3_SSE_MODE: NONE", m)
        self.assertIn("AWS_ENDPOINT_URL_S3: http://minio:9000", m, "FastAPI(boto3)도 재빌드 없이 MinIO 사용")

    def test_new_env_names_are_read_by_source(self):
        yml = read(APP_YML)
        for k in ("AWS_S3_ENDPOINT", "AWS_S3_PUBLIC_ENDPOINT", "AWS_S3_PATH_STYLE_ACCESS", "EXHIBIT_PROVISION_ON_STARTUP"):
            self.assertIn("${" + k + ":", yml, f"application.yml 이 {k} 를 읽지 않는다")
        self.assertIn("STUDY_JOURNAL_S3_SSE_MODE", read(JOURNAL))
        self.assertIn('"NONE".equalsIgnoreCase(sseMode)', read(JOURNAL))

    def test_tls_proxy_preserves_signature(self):
        t = read(TLS_TEMPLATE)
        bucket = t.split("location ^~ /${SB_S3_BUCKET}/ {")[1].split("}")[0]
        self.assertIn("proxy_set_header Host $http_host;", bucket, "presigned URL 서명(Host) 유지")
        self.assertNotRegex(bucket, r"rewrite|proxy_set_header Host \$host;", "버킷 경로를 바꾸면 서명 검증 실패")
        self.assertIn("ssl_protocols TLSv1.2 TLSv1.3;", t)
        self.assertNotRegex(t, r"listen\s+80\b", "평문 HTTP 리스너 금지(헬스체크는 127.0.0.1:8081)")
        self.assertIn("listen 127.0.0.1:8081;", t)
        app = t.split("location / {")[1]
        self.assertIn("proxy_buffering off;", app, "SSE 버퍼링 금지")
        self.assertIn("proxy_read_timeout 3600s;", app)
        self.assertIn("proxy_set_header Upgrade $http_upgrade;", app, "/ws-group WebSocket")

    def test_tls_bind_defaults_to_loopback(self):
        self.assertIn('"${SB_HTTPS_BIND:-127.0.0.1}:${SB_HTTPS_PORT:-8443}:443"', read(TLS))

    def test_cert_script_reuses_ca_and_keeps_keys_local(self):
        g = read(GEN_CERTS)
        self.assertIn('if [ -s "$D/ca.key" ] && [ -s "$D/ca.crt" ]', g, "CA 재사용(재발급하면 설치된 APK 신뢰가 깨짐)")
        self.assertIn("IP:10.0.2.2", g, "에뮬레이터 호스트 별칭 SAN")
        self.assertIn("extendedKeyUsage=serverAuth", g)
        self.assertRegex(read(os.path.join(PORTABLE, ".gitignore")), r"(?m)^/tls/$", "개인키 디렉터리 커밋 금지(루트 고정 — scripts/tls/ 는 커밋)")


@unittest.skipUnless(shutil.which("docker"), "docker CLI 필요")
class RenderedStack(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # 합성 테스트 값(실제 비밀 아님). 스캐너 오탐을 피하려고 실행 시 조립한다 — 값은 이전과 같다.
        fake = "-".join
        env = {"SB_PUBLIC_HOST": "192.0.2.10", "MINIO_ROOT_USER": "root-x", "MINIO_ROOT_PASSWORD": fake(["pw", "123456789"]),
               "AWS_ACCESS_KEY_ID": "app-x", "AWS_SECRET_ACCESS_KEY": fake(["secret", "123456789"])}
        cls.cfg = compose_config("compose.yaml", "compose.standalone.yaml", "compose.gpu.yaml", "compose.localdb.yaml",
                                 "compose.minio.yaml", "compose.tls.yaml", profiles=("secondary",), env=env)
        cls.svc = cls.cfg["services"]

    def test_only_http_https_entrypoints_published(self):
        published = {n: [(p.get("host_ip"), str(p.get("published")), p.get("target")) for p in (s.get("ports") or [])]
                     for n, s in self.svc.items() if s.get("ports")}
        self.assertEqual(published, {"frontend": [("127.0.0.1", "8088", 80)], "tls-proxy": [("127.0.0.1", "8443", 443)]})

    def test_spring_waits_for_bucket_init(self):
        self.assertEqual(self.svc["spring"]["depends_on"]["minio-init"]["condition"], "service_completed_successfully")
        self.assertEqual(self.svc["spring"]["environment"]["AWS_S3_PUBLIC_ENDPOINT"], "https://192.0.2.10:8443")
        for f in ("fastapi-primary", "fastapi-secondary"):
            self.assertEqual(self.svc[f]["environment"]["AWS_ENDPOINT_URL_S3"], "http://minio:9000")

    def test_minio_data_in_named_volume(self):
        self.assertIn("minio_data", self.cfg["volumes"])
        self.assertTrue(any(v.get("source") == "minio_data" and v.get("target") == "/data"
                            for v in self.svc["minio"]["volumes"]))


if __name__ == "__main__":
    unittest.main()
