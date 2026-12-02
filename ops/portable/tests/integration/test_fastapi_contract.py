"""FastAPI 컨테이너 런타임 계약 (추론 없음 — GPU 부하 없음).

실행: verify.sh contract  (compose.test.yaml 의 contract-tests 컨테이너가 같은 네트워크에서 실행)
"""
import os
import re
import unittest

import sbhttp

FASTAPI = sbhttp.env("SB_FASTAPI_URL", "http://fastapi-primary:8000")
SECONDARY = os.environ.get("SB_FASTAPI_SECONDARY_URL", "")
KEY = os.environ.get("AI_SERVER_API_KEY", "")
ROUTE_GATE = os.environ.get("SB_ROUTE_GATE", "/repo/scripts/ai-route-gate.sh")


def required_routes():
    """운영 라우트 게이트(scripts/ai-route-gate.sh REQUIRED_ROUTES)를 단일 출처로 쓴다."""
    text = open(ROUTE_GATE, encoding="utf-8").read()
    block = re.search(r"REQUIRED_ROUTES=\((.*?)\)", text, re.S).group(1)
    return [l.strip() for l in block.splitlines() if l.strip().startswith("/")]


class FastapiRuntime(unittest.TestCase):
    def test_health(self):
        st, _, body = sbhttp.request("GET", f"{FASTAPI}/health")
        self.assertEqual(st, 200, body)
        self.assertEqual(body.get("status"), "ok")

    def test_hotfix_main_route_surface(self):
        st, _, spec = sbhttp.request("GET", f"{FASTAPI}/openapi.json", timeout=30)
        self.assertEqual(st, 200)
        paths = set(spec["paths"])
        missing = [r for r in required_routes() if r not in paths]
        self.assertEqual(missing, [], "운영 필수 라우트 누락(= main:app 구버전 회귀)")
        self.assertIn("/api/ai/multi-chat/stream", paths, "SSE 스트림 라우트(hotfix_main compat) 없음")
        self.assertGreaterEqual(len(paths), 79, f"ai07 운영 79 routes 대비 {len(paths)}")

    def test_internal_auth_contract(self):
        """Authorization: Bearer AI_SERVER_API_KEY — 무인증 401, 오인증 401, 정인증은 인증 통과 후 본문 검증(400)."""
        url = f"{FASTAPI}/api/ai/planner/adaptive"
        st, _, b = sbhttp.request("GET", f"{FASTAPI}/api/ai/planner/adaptive/health")
        self.assertEqual(st, 200)
        if not b.get("enabled"):
            self.skipTest("adaptive 비활성(ADAPTIVE_DISABLED) — 인증 계약 확인 불가")
        self.assertTrue(b.get("authConfigured"), "컨테이너에 AI_SERVER_API_KEY 미주입")
        st, _, _ = sbhttp.request("POST", url, body="not-json", headers={"Content-Type": "application/json"})
        self.assertEqual(st, 401)
        st, _, _ = sbhttp.request("POST", url, body="not-json",
                                  headers={"Content-Type": "application/json", "Authorization": "Bearer wrong"})
        self.assertEqual(st, 401)
        self.assertTrue(KEY, "테스트 컨테이너에 AI_SERVER_API_KEY 필요")
        st, _, body = sbhttp.request("POST", url, body="not-json",
                                     headers={"Content-Type": "application/json", "Authorization": f"Bearer {KEY}"})
        self.assertEqual(st, 400, body)

    @unittest.skipUnless(SECONDARY, "secondary 프로필 아님")
    def test_secondary_same_surface(self):
        st, _, spec = sbhttp.request("GET", f"{SECONDARY}/openapi.json", timeout=30)
        self.assertEqual(st, 200)
        self.assertIn("/api/ai/multi-chat/stream", spec["paths"])


class Dependencies(unittest.TestCase):
    """FastAPI 가 붙는 서비스가 서비스 이름으로 살아 있고 모델이 볼륨에 있는가(추론 없음)."""

    def test_ollama_text_model_present(self):
        st, _, v = sbhttp.request("GET", sbhttp.env("SB_OLLAMA_URL", "http://ollama:11434") + "/api/version")
        self.assertEqual(st, 200)
        st, _, tags = sbhttp.request("GET", sbhttp.env("SB_OLLAMA_URL", "http://ollama:11434") + "/api/tags")
        names = {m["name"] for m in tags.get("models", [])}
        self.assertIn(os.environ.get("OLLAMA_MODEL", "qwen3:14b"), names, f"모델 미적재: {names}")

    def test_ollama_vision_model_present(self):
        base = sbhttp.env("SB_OLLAMA_VISION_URL", "http://ollama-vision:11434")
        st, _, tags = sbhttp.request("GET", base + "/api/tags")
        self.assertEqual(st, 200)
        names = {m["name"] for m in tags.get("models", [])}
        self.assertIn(os.environ.get("VISION_MODEL", "qwen3-vl:4b-instruct"), names, f"비전 모델 미적재: {names}")


if __name__ == "__main__":
    unittest.main()
