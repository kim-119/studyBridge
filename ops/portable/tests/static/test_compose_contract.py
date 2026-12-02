"""Compose 배선/환경변수 계약 테스트.

* `docker compose config` 로 병합 결과를 얻는다(컨테이너·이미지·네트워크를 만들지 않는 읽기 전용 명령).
* 모든 환경변수 이름은 실제 소스가 읽는 이름이어야 한다 — 새 변수명 임의 생성 금지.
"""
import json
import os
import re
import shutil
import subprocess
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PORTABLE = os.path.abspath(os.path.join(HERE, "..", ".."))
REPO = os.path.abspath(os.path.join(PORTABLE, "..", ".."))
ENV_EXAMPLE = os.path.join(PORTABLE, ".env.example")

# 라이브러리/런타임이 읽는 표준 환경변수(우리 소스가 아니라 도구가 소비) — 근거는 ARCHITECTURE.md §환경변수.
STANDARD_ENV = {
    "fastapi": {"NVIDIA_DRIVER_CAPABILITIES", "PYTHONUNBUFFERED", "PYTHONDONTWRITEBYTECODE", "TZ", "HF_HOME", "HF_HUB_OFFLINE",
                "TRANSFORMERS_OFFLINE", "SENTENCE_TRANSFORMERS_HOME"},
    "spring": {"TZ", "JAVA_TOOL_OPTIONS", "SPRING_DATASOURCE_URL", "SPRING_DATASOURCE_USERNAME",
               "SPRING_DATASOURCE_PASSWORD", "SPRING_DATA_REDIS_HOST", "SPRING_DATA_REDIS_PORT"},
    "ollama": {"OLLAMA_HOST", "OLLAMA_MODELS", "OLLAMA_KEEP_ALIVE", "OLLAMA_MAX_LOADED_MODELS",
               "OLLAMA_NUM_PARALLEL", "OLLAMA_CONTEXT_LENGTH", "OLLAMA_MAX_QUEUE", "TZ", "NVIDIA_VISIBLE_DEVICES"},
}


def compose_config(*files, profiles=(), env=None):
    cmd = ["docker", "compose", "--project-directory", PORTABLE, "--env-file", ENV_EXAMPLE]
    for f in files:
        cmd += ["-f", os.path.join(PORTABLE, f)]
    for p in profiles:
        cmd += ["--profile", p]
    cmd += ["config", "--format", "json"]
    # compose 는 UTF-8 로 출력한다. 로캘(ko-KR=cp949)로 디코드하면 config/fastapi.env 의 한글 값에서 깨진다(Windows 실측).
    out = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", timeout=60, env={**os.environ, **(env or {})})
    if out.returncode != 0:
        raise AssertionError(f"compose config 실패: {' '.join(files)}\n{out.stderr}")
    return json.loads(out.stdout)


def source_text(paths, exts):
    buf = []
    for base in paths:
        for root, dirs, files in os.walk(base):
            dirs[:] = [d for d in dirs if d not in ("tests", "__pycache__", ".venv", "node_modules", "build")]
            for f in files:
                if f.endswith(exts):
                    with open(os.path.join(root, f), encoding="utf-8", errors="ignore") as fh:
                        buf.append(fh.read())
    return "\n".join(buf)


FASTAPI_SRC = None
SPRING_SRC = None


def fastapi_reads(key):
    global FASTAPI_SRC
    if FASTAPI_SRC is None:
        FASTAPI_SRC = source_text([os.path.join(REPO, "fastapi", "app")], (".py",)) + "\n" + "\n".join(
            open(os.path.join(REPO, "fastapi", f), encoding="utf-8").read()
            for f in ("main.py", "hotfix_main.py", "multi_chat_stream_compat.py", "extract_compat.py", "quiz_text_compat.py"))
    return re.search(r"[\"']" + re.escape(key) + r"[\"']", FASTAPI_SRC) is not None


def spring_reads(key):
    global SPRING_SRC
    if SPRING_SRC is None:
        SPRING_SRC = source_text([os.path.join(REPO, "backend", "src", "main")], (".java", ".yml", ".yaml", ".properties"))
    if ("${" + key) in SPRING_SRC or re.search(r"[\"']" + re.escape(key) + r"[\"']", SPRING_SRC):
        return True
    # Spring Boot relaxed binding: OPENVIDU_URL → openvidu.url (@Value("${openvidu.url:...}"))
    relaxed = key.lower().replace("_", ".")
    if ("${" + relaxed + ":") in SPRING_SRC or ("${" + relaxed + "}") in SPRING_SRC:
        return True
    # 환경변수 조회(SystemEnvironmentPropertySource)는 '.' 와 '-' 를 모두 '_' 로 바꿔 대문자로 찾는다:
    #  OPENVIDU_SCREEN_SHARE_ENFORCER_ENABLED → openvidu.screen-share.enforcer-enabled (2026-12-01 런타임 바인딩 실측)
    props = set(re.findall(r"\$\{([a-z0-9][a-z0-9.\-]*)[:}]", SPRING_SRC))
    return any(re.sub(r"[.\-]", "_", p).upper() == key for p in props)


@unittest.skipUnless(shutil.which("docker"), "docker CLI 필요(compose config 만 사용)")
class StandaloneWiring(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # secondary 프로필은 install.sh --secondary 가 FASTAPI_SECONDARY_BASE_URL 을 채워 켠다(.env.example 기본은 비움 = secondary 비활성).
        cls.cfg = compose_config("compose.yaml", "compose.standalone.yaml", "compose.localdb.yaml", profiles=("secondary",),
                                 env={"FASTAPI_SECONDARY_BASE_URL": "http://fastapi-secondary:8000"})
        cls.svc = cls.cfg["services"]

    def env(self, name):
        return self.svc[name].get("environment", {}) or {}

    def test_expected_services(self):
        for s in ("frontend", "spring", "redis", "fastapi-primary", "fastapi-secondary", "ollama", "ollama-vision", "postgres"):
            self.assertIn(s, self.svc, s)

    def test_spring_to_fastapi_uses_service_names(self):
        e = self.env("spring")
        self.assertEqual(e["FASTAPI_PRIMARY_BASE_URL"], "http://fastapi-primary:8000")
        self.assertEqual(e["FASTAPI_BASE_URL"], "http://fastapi-primary:8000")
        self.assertEqual(e["FASTAPI_SECONDARY_BASE_URL"], "http://fastapi-secondary:8000")
        self.assertEqual(e["FASTAPI_EXTRACTION_URL"], "http://fastapi-primary:8000/api/extract")

    def test_fastapi_dependencies_use_service_names(self):
        for s in ("fastapi-primary", "fastapi-secondary"):
            e = self.env(s)
            self.assertEqual(e["OLLAMA_BASE_URL"], "http://ollama:11434")
            self.assertEqual(e["VISION_OLLAMA_BASE_URL"], "http://ollama-vision:11434")
            self.assertTrue(e["REDIS_URL"].startswith("redis://redis:6379/"), e["REDIS_URL"])
            for k in ("AI_DATABASE_URL", "VECTOR_DATABASE_URL"):  # DATABASE_URL 은 소스 미사용(운영 .env 잔재)
                self.assertRegex(e[k], r"^postgresql://[^@]+@postgres:5432/", k)

    def test_no_host_loopback_or_tunnel_addresses(self):
        bad = []
        for name, s in self.svc.items():
            for k, v in (s.get("environment") or {}).items():
                if v and re.search(r"host\.docker\.internal|localhost|127\.0\.0\.1|:18000|:15432|:16379", str(v)):
                    if k in ("OLLAMA_HOST",):  # ollama 서버 bind 주소(0.0.0.0) 외에는 없어야 한다
                        continue
                    bad.append(f"{name}.{k}={v}")
            if s.get("extra_hosts"):
                bad.append(f"{name}.extra_hosts")
        self.assertEqual(bad, [])

    def test_no_ssh_autossh_socat(self):
        dump = json.dumps(self.cfg)
        for w in ("autossh", "socat", "ssh -", "openssh"):
            self.assertNotIn(w, dump)

    def test_internal_services_not_published(self):
        for s in ("fastapi-primary", "fastapi-secondary", "ollama", "ollama-vision", "redis", "postgres", "spring"):
            for p in self.svc[s].get("ports", []) or []:
                self.assertEqual(p.get("host_ip"), "127.0.0.1", f"{s} 포트가 외부 노출됨: {p}")

    def test_same_ai_server_api_key_on_both_sides(self):
        k = self.env("spring")["AI_SERVER_API_KEY"]
        self.assertTrue(k)
        for s in ("fastapi-primary", "fastapi-secondary"):
            self.assertEqual(self.env(s)["AI_SERVER_API_KEY"], k)

    def test_healthchecks_everywhere(self):
        for s in ("spring", "redis", "fastapi-primary", "fastapi-secondary", "ollama", "ollama-vision", "postgres", "frontend"):
            self.assertIn("healthcheck", self.svc[s], s)

    def test_env_names_exist_in_source(self):
        unknown = []
        for name, s in self.svc.items():
            kind = "fastapi" if name.startswith("fastapi") else "spring" if name == "spring" else \
                "ollama" if name.startswith("ollama") else None
            if not kind:
                continue
            for k in (s.get("environment") or {}):
                if k in STANDARD_ENV[kind]:
                    continue
                ok = fastapi_reads(k) if kind == "fastapi" else spring_reads(k) if kind == "spring" else False
                if not ok:
                    unknown.append(f"{name}:{k}")
        self.assertEqual(unknown, [], "소스가 읽지 않는 환경변수(임의 생성 금지)")

    def test_model_volumes_separate_from_images(self):
        vols = self.cfg.get("volumes", {})
        for v in ("ollama_models", "ollama_vision_models", "hf_cache", "redis_data", "postgres_data"):
            self.assertIn(v, vols)


@unittest.skipUnless(shutil.which("docker"), "docker CLI 필요")
class StandaloneDefaults(unittest.TestCase):
    def test_secondary_disabled_by_default(self):
        cfg = compose_config("compose.yaml", "compose.standalone.yaml")
        self.assertNotIn("fastapi-secondary", cfg["services"])
        self.assertEqual(cfg["services"]["spring"]["environment"].get("FASTAPI_SECONDARY_BASE_URL", ""), "")

    def test_rds_mode_has_no_local_postgres(self):
        cfg = compose_config("compose.yaml", "compose.standalone.yaml")
        self.assertNotIn("postgres", cfg["services"])


@unittest.skipUnless(shutil.which("docker"), "docker CLI 필요")
class RemoteWiring(unittest.TestCase):
    """remote(as-is) 모드: 기존 ai07 SSH 터널(:18000) + EC2 secondary(:8000)를 그대로 사용."""

    @classmethod
    def setUpClass(cls):
        cls.svc = compose_config("compose.yaml", "compose.remote.yaml")["services"]

    def test_no_ai_containers(self):
        for s in ("fastapi-primary", "fastapi-secondary", "ollama", "ollama-vision"):
            self.assertNotIn(s, self.svc)

    def test_spring_points_to_existing_tunnel(self):
        e = self.svc["spring"]["environment"]
        self.assertEqual(e["FASTAPI_PRIMARY_BASE_URL"], "http://host.docker.internal:18000")
        self.assertEqual(e["FASTAPI_SECONDARY_BASE_URL"], "http://host.docker.internal:8000")
        self.assertIn("host.docker.internal=host-gateway", self.svc["spring"].get("extra_hosts", []) or
                      [f"{k}={v}" for k, v in (self.svc["spring"].get("extra_hosts") or {}).items()])


@unittest.skipUnless(shutil.which("docker"), "docker CLI 필요")
class GpuOverlay(unittest.TestCase):
    """GPU 는 Ollama 가 추론에 쓰고, FastAPI 는 GPU 가드(app/ai_gateway/gpu_guard.py)의 nvidia-smi 텔레메트리용으로만 붙인다."""

    @staticmethod
    def devices(s):
        return (((s.get("deploy") or {}).get("resources") or {}).get("reservations") or {}).get("devices")

    def test_gpu_mode(self):
        svc = compose_config("compose.yaml", "compose.standalone.yaml", "compose.gpu.yaml", profiles=("secondary",),
                             env={"FASTAPI_SECONDARY_BASE_URL": "http://fastapi-secondary:8000"})["services"]
        for name, s in svc.items():
            devs = self.devices(s)
            if name in ("ollama", "ollama-vision"):
                self.assertTrue(devs and "gpu" in devs[0].get("capabilities", []), name)
            elif name.startswith("fastapi"):
                self.assertTrue(devs, name)
                self.assertEqual(s["environment"].get("NVIDIA_DRIVER_CAPABILITIES"), "utility", name)
                self.assertEqual(s["environment"].get("AI_GW_GPU_GUARD"), "true", name)
            else:
                self.assertFalse(devs, name)

    def test_cpu_mode_disables_gpu_guard(self):
        # 텔레메트리가 없으면 비전 신규 적재를 거부(AI_GW_UNKNOWN_TELEMETRY_VISION=deny)하므로 CPU 모드에선 가드를 끈다.
        svc = compose_config("compose.yaml", "compose.standalone.yaml")["services"]
        self.assertEqual(svc["fastapi-primary"]["environment"].get("AI_GW_GPU_GUARD"), "false")
        self.assertFalse(self.devices(svc["fastapi-primary"]))


class EnvExample(unittest.TestCase):
    def test_no_real_secrets(self):
        text = open(ENV_EXAMPLE, encoding="utf-8").read()
        self.assertNotRegex(text, r"sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|tvly-[A-Za-z0-9]{10,}")
        for line in text.splitlines():
            m = re.match(r"^([A-Z0-9_]*(PASSWORD|SECRET|API_KEY|ACCESS_KEY)[A-Z0-9_]*)=(.*)$", line)
            if m:
                self.assertRegex(m.group(3), r"^(|change-me.*|CHANGE_ME.*|\$\{.*)$", m.group(1))

    def test_docker_namespace_is_personal(self):
        text = open(ENV_EXAMPLE, encoding="utf-8").read()
        self.assertIn("SB_REGISTRY_NAMESPACE=kimdohyen", text)
        self.assertNotIn("jaehyeon2k", text)


if __name__ == "__main__":
    unittest.main()
