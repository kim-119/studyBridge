"""FastAPI 단독 실행용 환경변수 양식(config/fastapi.runtime.env.example) 계약.

* 모든 키는 FastAPI 소스가 실제로 읽는 이름이어야 한다(임의 생성 금지 — compose 계약과 같은 규칙).
* compose.standalone.yaml 이 FastAPI 에 주입하는 연결 키를 빠짐없이 담아야 한다(양식만 보고도 같은 구성이 되도록).
* 비밀 값은 비워 둔다.
"""
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_compose_contract as cc  # noqa: E402

PORTABLE = cc.PORTABLE
TEMPLATE = os.path.join(PORTABLE, "config", "fastapi.runtime.env.example")
SECRET_KEYS = ("AI_SERVER_API_KEY", "OPENAI_API_KEY", "TAVILY_API_KEY", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY")


def template_pairs():
    pairs = {}
    with open(TEMPLATE, encoding="utf-8") as fh:
        for line in fh:
            m = re.match(r"^([A-Z0-9_]+)=(.*)$", line.rstrip("\n"))
            if m:
                pairs[m.group(1)] = m.group(2)
    return pairs


class FastapiRuntimeEnvTemplate(unittest.TestCase):
    def setUp(self):
        self.pairs = template_pairs()

    def test_every_key_is_read_by_fastapi_source(self):
        unknown = [k for k in self.pairs if k not in cc.STANDARD_ENV["fastapi"] and not cc.fastapi_reads(k)]
        self.assertEqual(unknown, [], "FastAPI 소스가 읽지 않는 키")

    def test_covers_every_connection_key_compose_injects(self):
        # compose config 는 env_file(config/fastapi.env, 있으면 튜닝 213키)까지 합치므로 쓰지 않는다 —
        # compose.standalone.yaml 에 '명시된' FastAPI environment 블록(&fastapi-env)만 대조한다.
        with open(os.path.join(PORTABLE, "compose.standalone.yaml"), encoding="utf-8") as fh:
            text = fh.read()
        block = re.search(r"environment: &fastapi-env\n(.*?)\n  [a-z_]+:", text, re.S).group(1)
        injected = set(re.findall(r"(?m)^    ([A-Z0-9_]+):", block))
        self.assertIn("AI_SERVER_API_KEY", injected)                  # 블록 파싱 자체 확인
        missing = sorted(k for k in injected if k not in self.pairs and k != "TZ")
        self.assertEqual(missing, [], "compose 가 주입하는 FastAPI 키가 양식에 없음")

    def test_secrets_are_blank(self):
        filled = [k for k in SECRET_KEYS if self.pairs.get(k, "")]
        self.assertEqual(filled, [], "양식에 비밀 값이 들어 있음")

    def test_db_urls_are_placeholders(self):
        for k in ("AI_DATABASE_URL", "VECTOR_DATABASE_URL"):
            self.assertIn("<", self.pairs[k], f"{k} 는 자리표시자여야 함(실제 비밀번호 금지)")


if __name__ == "__main__":
    unittest.main()
