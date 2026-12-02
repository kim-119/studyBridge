"""브라우저 경로(nginx → Spring → FastAPI → Ollama) E2E.

* 테스트 전용 계정을 새로 만든다 → 반드시 테스트 DB(compose.localdb.yaml) 대상에서만 실행.
* LLM 추론(GPU 부하)이 일어나는 테스트는 SB_ALLOW_LLM=1, 컨테이너 중지가 필요한 장애 주입은 verify.sh 가
  SB_ALLOW_DISRUPTIVE=1 일 때만 오케스트레이션한다(이 파일은 상태만 검증).
"""
import os
import time
import unittest
import uuid

import sbhttp

BASE = sbhttp.env("SB_BASE_URL", "http://frontend")
ALLOW_LLM = os.environ.get("SB_ALLOW_LLM") == "1"
EXPECT = os.environ.get("SB_EXPECT", "healthy")  # healthy | upstream_down
FIRST_EVENT_TIMEOUT = float(os.environ.get("SB_FIRST_EVENT_TIMEOUT", "90"))
TOTAL_TIMEOUT = float(os.environ.get("SB_TOTAL_TIMEOUT", "600"))


def make_user():
    sfx = uuid.uuid4().hex[:8]
    email, pw = f"sb-e2e-{sfx}@example.test", f"E2e!{sfx}"
    st, _, b = sbhttp.request("POST", f"{BASE}/api/users/register",
                              body={"email": email, "password": pw, "passwordConfirm": pw, "displayName": f"e2e{sfx[:6]}"})
    assert st in (200, 201), (st, b)
    st, _, b = sbhttp.request("POST", f"{BASE}/api/users/login", body={"email": email, "password": pw})
    assert st == 200 and b.get("accessToken"), (st, b)
    return {"Authorization": f"Bearer {b['accessToken']}"}


def make_room(auth):
    st, _, b = sbhttp.request("POST", f"{BASE}/api/agent-rooms", headers=auth, body={
        "roomName": "portable-e2e", "learningMode": "basic",
        "agents": [{"name": "돌리", "role": "튜터", "persona": "친절한 튜터", "personality": "friendly"}]})
    assert st == 200 and b.get("roomId"), (st, b)
    return b["roomId"], b["agents"][0].get("agentId") or b["agents"][0].get("id")


class FrontendAndAuth(unittest.TestCase):
    def test_spa_served_and_fallback(self):
        st, h, body = sbhttp.request("GET", f"{BASE}/", raw=True)
        self.assertEqual(st, 200)
        self.assertIn(b"<div id=\"root\"", body)
        st, _, body2 = sbhttp.request("GET", f"{BASE}/learning-mate", raw=True)
        self.assertEqual(st, 200, "SPA 라우팅(try_files → index.html) 실패")

    def test_api_proxied_to_spring(self):
        st, _, _ = sbhttp.request("GET", f"{BASE}/api/app/version")
        self.assertIn(st, (200, 404), "nginx /api/ → spring 프록시 실패(502/504?)")


class StudyMateStream(unittest.TestCase):
    """학습메이트(StudyMate) SSE: POST /api/agent-rooms/{id}/chat/stream."""

    @classmethod
    def setUpClass(cls):
        cls.auth = make_user()
        cls.room, cls.agent = make_room(cls.auth)

    def url(self):
        return f"{BASE}/api/agent-rooms/{self.room}/chat/stream"

    def body(self):
        return {"message": "이진 탐색의 시간 복잡도를 한 문장으로 설명해줘", "roomId": self.room, "mode": "basic"}

    @unittest.skipUnless(EXPECT == "upstream_down", "verify.sh 503 재현 단계에서만")
    def test_all_upstreams_down_returns_503_json(self):
        """모든 FastAPI 업스트림이 첫 이벤트 전에 실패 → 503 {code: AI_UPSTREAM_UNAVAILABLE} (Windows 503 재현 기준)."""
        st, h, b = sbhttp.request("POST", self.url(), body=self.body(), headers=self.auth, timeout=120)
        self.assertEqual(st, 503, b)
        self.assertEqual((b or {}).get("code"), "AI_UPSTREAM_UNAVAILABLE", b)

    @unittest.skipUnless(ALLOW_LLM and EXPECT == "healthy", "SB_ALLOW_LLM=1 필요(GPU 추론 발생)")
    def test_first_event_and_done(self):
        events = []
        for ev, data, t in sbhttp.sse_events(self.url(), self.body(), self.auth, FIRST_EVENT_TIMEOUT, TOTAL_TIMEOUT):
            events.append((ev, t))
            if ev == "done":
                break
        self.assertTrue(events, "SSE 이벤트 0건")
        self.assertLess(events[0][1], FIRST_EVENT_TIMEOUT)
        self.assertEqual(events[-1][0], "done")
        self.assertNotIn("error", [e for e, _ in events], events)


class LearningMateChat(unittest.TestCase):
    """질문 중심 학습메이트: POST /api/learning-mate/chat (실패해도 200 + AI_ERROR 로 감싸므로 본문까지 본다)."""

    @unittest.skipUnless(ALLOW_LLM and EXPECT == "healthy", "SB_ALLOW_LLM=1 필요(GPU 추론 발생)")
    def test_question_answer(self):
        auth = make_user()
        t0 = time.monotonic()
        st, _, b = sbhttp.request("POST", f"{BASE}/api/learning-mate/chat", headers=auth, timeout=TOTAL_TIMEOUT,
                                  body={"question": "스택과 큐의 차이는?", "mode": "explain"})
        self.assertEqual(st, 200, b)
        self.assertTrue(b.get("success"), b)
        self.assertNotEqual(b.get("errorCode"), "AI_ERROR", b)
        self.assertTrue(b.get("answer"), b)
        print(f"learning-mate 응답 {time.monotonic() - t0:.1f}s")


if __name__ == "__main__":
    unittest.main()
