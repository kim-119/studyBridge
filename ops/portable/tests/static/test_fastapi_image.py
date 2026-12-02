"""FastAPI 이미지 정적 계약 테스트 (빌드 없이 실행 가능).

근거: 2026-12-01 조사 — 기존 fastapi/Dockerfile 은 main.py 등 4개 파일만 COPY 하고 app/ 패키지를 빠뜨려
`from app...` import 에서 기동 실패하며, CMD 도 stream 라우트가 없는 main:app 이다.
"""
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import dockerignore as di  # noqa: E402
import import_closure as ic  # noqa: E402

PORTABLE = os.path.abspath(os.path.join(HERE, "..", ".."))
REPO = os.path.abspath(os.path.join(PORTABLE, "..", ".."))
FASTAPI = os.path.join(REPO, "fastapi")
DOCKERFILE = os.path.join(PORTABLE, "docker", "fastapi.Dockerfile")
IGNORE = DOCKERFILE + ".dockerignore"
LEGACY = os.path.join(FASTAPI, "Dockerfile")


def read(p):
    with open(p, encoding="utf-8") as fh:
        return fh.read()


def copied_sources(dockerfile_text):
    """COPY <src...> <dst> 의 src 목록(컨텍스트 기준). --from 스테이지 복사는 제외."""
    srcs = []
    for line in dockerfile_text.splitlines():
        s = line.strip()
        if not s.upper().startswith("COPY ") or "--from=" in s:
            continue
        parts = [p for p in s.split()[1:] if not p.startswith("--")]
        srcs.extend(parts[:-1])
    return srcs


class LegacyDockerfileDefect(unittest.TestCase):
    """회귀 근거 고정: 기존 Dockerfile 이 실제로 결함을 가진다는 사실을 테스트로 남긴다."""

    def test_legacy_misses_app_package(self):
        srcs = copied_sources(read(LEGACY))
        self.assertNotIn("app", [s.rstrip("/") for s in srcs])
        files, _ = ic.closure(FASTAPI)
        self.assertTrue(any(f.startswith("app/") for f in files),
                        "main/hotfix_main 이 app/ 패키지를 import 해야 이 결함이 의미가 있다")

    def test_legacy_runs_main_not_hotfix(self):
        self.assertRegex(read(LEGACY), r'"main:app"')


class PortableFastapiDockerfile(unittest.TestCase):
    def setUp(self):
        self.text = read(DOCKERFILE)
        self.rules = di.load(IGNORE)

    def test_entrypoint_is_hotfix_main(self):
        cmd = [l for l in self.text.splitlines() if l.startswith("CMD ")]
        self.assertEqual(len(cmd), 1, cmd)
        self.assertIn('"hotfix_main:app"', cmd[0])

    def test_python_version_pinned_to_ai07_runtime(self):
        # ai07/EC2 운영 venv = Python 3.12.3
        self.assertRegex(self.text, r"(?m)^FROM python:3\.12\.3-slim-bookworm")

    def test_healthcheck_present(self):
        self.assertRegex(self.text, r"(?m)^HEALTHCHECK ")
        self.assertIn("/health", self.text)

    def test_runs_as_non_root(self):
        self.assertRegex(self.text, r"(?m)^USER\s+(?!root)\S+")

    def test_every_statically_imported_module_reaches_image(self):
        """hotfix_main 의 정적 import 폐포에 든 로컬 파일이 모두 (1) COPY 대상이고 (2) dockerignore 로 걸러지지 않는다."""
        files, _ = ic.closure(FASTAPI)
        srcs = [s.rstrip("/") for s in copied_sources(self.text)]
        missing = []
        for f in sorted(files):
            ctx_path = f"fastapi/{f}"
            covered = any(ctx_path == s or ctx_path.startswith(s + "/") for s in srcs)
            if not covered or di.is_excluded(ctx_path, self.rules):
                missing.append(ctx_path)
        self.assertEqual(missing, [], f"이미지에 들어가지 않는 런타임 모듈: {missing[:15]}")

    def test_sse_and_multiagent_modules_included(self):
        for p in ("fastapi/multi_chat_stream_compat.py", "fastapi/hotfix_main.py",
                  "fastapi/app/services/multi_agent_service.py", "fastapi/app/vision/__init__.py",
                  "fastapi/app/policies/agent_personality_profiles.yaml"):
            self.assertFalse(di.is_excluded(p, self.rules), p)

    def test_runtime_data_files_included(self):
        # app/api/training_status_routes.py, app/training/auto_retrain_runner.py 가 런타임에 읽는다.
        for p in ("fastapi/training_status.json", "fastapi/auto_retrain_config.json"):
            self.assertFalse(di.is_excluded(p, self.rules), p)
            self.assertTrue(any(p == s for s in copied_sources(self.text)), f"COPY 누락: {p}")


class BuildContextHygiene(unittest.TestCase):
    """실제 작업트리(미추적/무시 파일 포함)를 시뮬레이션해 비밀·대용량 파일이 컨텍스트에 실리지 않음을 확인."""

    def test_pem_in_fastapi_dir_is_excluded(self):
        rules = di.load(IGNORE)
        for p in ("fastapi/studybridge2026.pem", "fastapi/app/studybridge2026.pem",
                  "fastapi/.env", "fastapi/.env.bak-20260915", "fastapi/app/.env",
                  "fastapi/app/x/id_ed25519", "fastapi/app/model.safetensors",
                  "fastapi/app/__pycache__/a.cpython-312.pyc", "fastapi/app/services/x.py.bak_fix_1",
                  "fastapi/.venv/bin/python", ".git/config", "fastapi/logs/a.log"):
            self.assertTrue(di.is_excluded(p, rules), p)

    def test_real_worktree_context_has_no_forbidden_files(self):
        rules = di.load(IGNORE)
        inc = list(di.included_files(REPO, rules))
        bad = [p for p in inc if di.forbidden(p)]
        self.assertEqual(bad, [], bad[:20])
        self.assertTrue(any(p == "fastapi/hotfix_main.py" for p in inc))
        # 최소 컨텍스트: fastapi 런타임 + lock 파일 외에는 없어야 한다.
        outside = [p for p in inc if not (p.startswith("fastapi/") or p == "ops/portable/fastapi/requirements.lock")]
        self.assertEqual(outside, [], outside[:20])
        for p in inc:
            self.assertFalse(p.startswith(("fastapi/tests/", "fastapi/docs/", "fastapi/training/",
                                           "fastapi/secret_sauce_engine/", "fastapi/audit_reports/")), p)


if __name__ == "__main__":
    unittest.main()


class SourceLineEndings(unittest.TestCase):
    """이미지에 들어가는 FastAPI 소스는 운영(4db38372, LF)과 같은 바이트여야 한다.
    Git for Windows 기본 autocrlf=true 클론에서 빌드하면 /app 텍스트 385/406개가 CRLF 가 됐다(2026-12-01 실측:
    프롬프트/템플릿을 읽는 코드에 '\r' 이 섞일 수 있음). 저장소 속성으로 LF 를 강제한다."""

    def test_gitattributes_forces_lf_for_fastapi(self):
        with open(os.path.join(REPO, ".gitattributes"), encoding="utf-8") as fh:
            self.assertRegex(fh.read(), r"(?m)^fastapi/\*\*\s+text=auto\s+eol=lf\s*$")

    def test_image_sources_checked_out_with_lf(self):
        crlf = []
        for src in copied_sources(read(DOCKERFILE)):
            path = os.path.join(REPO, src)
            files = [path] if os.path.isfile(path) else [
                os.path.join(d, f) for d, _, fs in os.walk(path) if "__pycache__" not in d for f in fs]
            for f in files:
                with open(f, "rb") as fh:
                    b = fh.read()
                if b"\0" not in b[:4096] and b"\r\n" in b:
                    crlf.append(os.path.relpath(f, REPO))
        self.assertEqual(crlf[:5], [], f"CRLF {len(crlf)}개 — .gitattributes 적용 후 fastapi/ 재체크아웃 필요")
