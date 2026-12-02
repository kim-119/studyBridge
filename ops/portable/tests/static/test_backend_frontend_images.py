"""Spring/React 이미지 정적 계약."""
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import dockerignore as di  # noqa: E402

PORTABLE = os.path.abspath(os.path.join(HERE, "..", ".."))
REPO = os.path.abspath(os.path.join(PORTABLE, "..", ".."))
D = os.path.join(PORTABLE, "docker")


def read(p):
    with open(p, encoding="utf-8") as fh:
        return fh.read()


class Backend(unittest.TestCase):
    def setUp(self):
        self.text = read(os.path.join(D, "backend.Dockerfile"))
        self.rules = di.load(os.path.join(D, "backend.Dockerfile.dockerignore"))

    def test_multistage_jre_runtime_non_root(self):
        self.assertRegex(self.text, r"FROM eclipse-temurin:21[^\s]*-jdk\S* AS build")
        self.assertRegex(self.text, r"FROM eclipse-temurin:21[^\s]*-jre")
        self.assertRegex(self.text, r"(?m)^USER\s+(?!root)\S+")
        self.assertRegex(self.text, r"(?m)^HEALTHCHECK ")

    def test_no_secret_baked(self):
        for k in ("JWT_SECRET", "DB_PASSWORD", "AWS_SECRET_ACCESS_KEY", "AI_SERVER_API_KEY", "SMTP_PASSWORD"):
            self.assertNotRegex(self.text, rf"^(ENV|ARG)\s+{k}\b", k)

    def test_single_boot_jar_selected(self):
        # build.gradle 의 plain jar 와 섞이지 않게 bootJar 결과만 고정 이름으로 복사
        self.assertIn("-plain.jar", self.text)
        self.assertRegex(self.text, r"/app/app\.jar")

    def test_context_hygiene(self):
        inc = list(di.included_files(REPO, self.rules))
        self.assertTrue(any(p.startswith("backend/src/main/") for p in inc))
        bad = [p for p in inc if di.forbidden(p) or p.startswith(("backend/build/", "backend/.gradle/", "backend/bin/"))]
        self.assertEqual(bad, [], bad[:20])
        self.assertEqual([p for p in inc if not p.startswith("backend/")], [])


class Frontend(unittest.TestCase):
    def setUp(self):
        self.text = read(os.path.join(D, "frontend.Dockerfile"))
        self.rules = di.load(os.path.join(D, "frontend.Dockerfile.dockerignore"))
        self.nginx = read(os.path.join(D, "nginx", "studybridge.conf.template"))

    def test_production_build_served_by_nginx(self):
        self.assertIn("npm ci", self.text)
        self.assertIn("npm run build", self.text)
        self.assertRegex(self.text, r"FROM nginx:\S+")
        self.assertNotIn("npm run dev", self.text)

    def test_vite_env_explicit_because_env_production_is_untracked(self):
        # frontend/.env.production 은 git 미추적 → 깨끗한 checkout 빌드에서 로고/타임아웃이 빠진다.
        for k in ("VITE_API_BASE_URL", "VITE_BACKEND_URL", "VITE_AI_TIMEOUT_MS", "VITE_MAIN_LOGO_URL"):
            self.assertRegex(self.text, rf"ARG {k}=", k)
        self.assertIn("VITE_MAIN_LOGO_URL=/studybridge-main-logo.png", self.text)
        self.assertIn("VITE_AI_TIMEOUT_MS=180000", self.text)

    def test_asis_prebuilt_target(self):
        self.assertRegex(self.text, r"AS runtime-asis")

    def test_nginx_contract_matches_production(self):
        n = self.nginx
        self.assertRegex(n, r"location /api/ \{[^}]*proxy_buffering off;", "SSE: 버퍼링 off")
        self.assertRegex(n, r"location /api/ \{[^}]*proxy_read_timeout 3600s;")
        self.assertRegex(n, r"location /api/ \{[^}]*X-Accel-Buffering no")
        self.assertRegex(n, r"location /ws-group \{[^}]*Upgrade \$http_upgrade")
        self.assertRegex(n, r"try_files \$uri \$uri/ /index\.html;")
        self.assertIn("${SPRING_UPSTREAM}", n)

    def test_context_hygiene(self):
        inc = list(di.included_files(REPO, self.rules))
        bad = [p for p in inc if di.forbidden(p) or p.startswith(("frontend/dist/", "frontend/android/", "frontend/node_modules/"))]
        self.assertEqual(bad, [], bad[:20])
        allowed_outside = ("ops/portable/docker/nginx/", "ops/portable/preserve/ec2/frontend-dist-13dae5e4.tar.gz")
        self.assertEqual([p for p in inc if not p.startswith("frontend/") and not p.startswith(allowed_outside)], [])
        self.assertFalse(any(p.startswith("frontend/.env") for p in inc))


if __name__ == "__main__":
    unittest.main()
