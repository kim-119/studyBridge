"""requirements.lock 정합성 — ai07 운영 venv(2026-12-01 메타데이터) 기준 고정 버전 + 런타임 import 충족."""
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import import_closure as ic  # noqa: E402

PORTABLE = os.path.abspath(os.path.join(HERE, "..", ".."))
REPO = os.path.abspath(os.path.join(PORTABLE, "..", ".."))
LOCK = os.path.join(PORTABLE, "fastapi", "requirements.lock")
REQ = os.path.join(REPO, "fastapi", "requirements.txt")


def norm(n):
    return re.sub(r"[-_.]+", "-", n).lower()


def lock_pins():
    pins = {}
    for line in open(LOCK, encoding="utf-8"):
        line = line.split("#", 1)[0].strip()
        if not line or line.startswith("-"):
            continue
        m = re.match(r"^([A-Za-z0-9_.\-]+)(\[[^\]]+\])?==([^\s;]+)", line)
        if not m:
            raise AssertionError(f"고정되지 않은 줄: {line}")
        pins[norm(m.group(1))] = m.group(3)
    return pins


class RequirementsLock(unittest.TestCase):
    def setUp(self):
        self.pins = lock_pins()

    def test_every_requirement_is_pinned(self):
        for line in open(REQ, encoding="utf-8"):
            line = line.split("#", 1)[0].strip()
            if not line:
                continue
            name = re.match(r"^([A-Za-z0-9_.\-]+)", line).group(1)
            self.assertIn(norm(name), self.pins, f"requirements.txt 의 {name} 가 lock 에 없음")

    def test_core_versions_match_ai07_production(self):
        expected = {"fastapi": "0.136.3", "uvicorn": "0.49.0", "pydantic": "2.13.4", "openai": "2.41.0",
                    "sentence-transformers": "5.5.1", "transformers": "5.10.2", "psycopg": "3.3.4",
                    "pgvector": "0.4.2", "pyzmq": "27.1.0", "redis": "8.0.0", "starlette": "1.2.1"}
        for k, v in expected.items():
            self.assertEqual(self.pins.get(k), v, k)

    def test_redis_client_included_even_though_requirements_txt_misses_it(self):
        # app/services/*redis* 가 import redis — requirements.txt 누락(ai07 은 수동 설치 8.0.0).
        self.assertEqual(self.pins.get("redis"), "8.0.0")

    def test_cpu_torch_no_cuda_wheels(self):
        # FastAPI 컨테이너의 torch 는 임베딩/리랭커 CPU 추론용(EMBEDDING_DEVICE=cpu). LLM/비전은 Ollama 컨테이너가 GPU 사용.
        self.assertTrue(self.pins.get("torch", "").endswith("+cpu"), self.pins.get("torch"))
        self.assertEqual([k for k in self.pins if k.startswith("nvidia-") or k == "triton"], [])
        text = open(LOCK, encoding="utf-8").read()
        self.assertIn("--extra-index-url https://download.pytorch.org/whl/cpu", text)

    def test_training_only_packages_excluded(self):
        for k in ("peft", "trl", "bitsandbytes", "accelerate", "datasets", "unsloth"):
            self.assertNotIn(k, self.pins, k)

    def test_runtime_imports_are_satisfied(self):
        _, third = ic.closure(os.path.join(REPO, "fastapi"))
        # lock 에 직접 핀이 없어도 전이 의존성으로 설치되는 import 이름
        transitive_ok = {"starlette", "tokenizers", "numpy", "requests", "httpx", "pydantic"}
        missing = []
        for top in sorted(third):
            if top in ic.OPTIONAL_IMPORTS or top in transitive_ok:
                continue
            dist = norm(ic.IMPORT_TO_DIST.get(top, top))
            if dist not in self.pins:
                missing.append(f"{top}→{dist}")
        self.assertEqual(missing, [])


if __name__ == "__main__":
    unittest.main()
