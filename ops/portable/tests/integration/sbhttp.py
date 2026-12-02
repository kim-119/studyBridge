"""통합/E2E 테스트 공용 HTTP·SSE 유틸 (표준 라이브러리만)."""
from __future__ import annotations

import json
import os
import socket
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Dict, Iterator, Optional, Tuple

# 운영 도메인/운영 호스트로 테스트 트래픽(계정 생성·LLM 호출)을 보내지 않는다.
FORBIDDEN_HOSTS = {"studybridge.co.kr", "www.studybridge.co.kr", "m.studybridge.co.kr"} | {
    h.strip() for h in os.environ.get("SB_FORBIDDEN_HOSTS", "").split(",") if h.strip()}  # 운영 IP 등 추가 차단


def guard_target(url: str) -> None:
    host = urllib.parse.urlparse(url).hostname or ""
    if host in FORBIDDEN_HOSTS:
        raise RuntimeError(f"운영 대상({host})에는 통합/E2E 테스트를 실행하지 않는다")


def request(method: str, url: str, body=None, headers: Optional[Dict[str, str]] = None,
            timeout: float = 15.0, raw: bool = False) -> Tuple[int, Dict[str, str], object]:
    guard_target(url)
    data = None
    hdrs = dict(headers or {})
    if body is not None:
        if isinstance(body, (bytes, str)):
            data = body.encode() if isinstance(body, str) else body
        else:
            data = json.dumps(body).encode()
            hdrs.setdefault("Content-Type", "application/json")
    req = urllib.request.Request(url, data=data, method=method, headers=hdrs)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            payload = r.read()
            return r.status, dict(r.headers), payload if raw else _decode(payload)
    except urllib.error.HTTPError as e:
        payload = e.read()
        return e.code, dict(e.headers or {}), payload if raw else _decode(payload)


def _decode(b: bytes):
    try:
        return json.loads(b.decode() or "null")
    except ValueError:
        return b.decode(errors="replace")


def sse_events(url: str, body, headers: Dict[str, str], first_event_timeout: float,
               total_timeout: float) -> Iterator[Tuple[str, str, float]]:
    """(event, data, 경과초) 를 순서대로 낸다. 첫 이벤트까지 first_event_timeout 을 넘기면 TimeoutError."""
    guard_target(url)
    hdrs = {"Accept": "text/event-stream", "Content-Type": "application/json", **headers}
    req = urllib.request.Request(url, data=json.dumps(body).encode(), method="POST", headers=hdrs)
    t0 = time.monotonic()
    resp = urllib.request.urlopen(req, timeout=first_event_timeout)
    ctype = resp.headers.get("Content-Type", "")
    if "text/event-stream" not in ctype:
        raise AssertionError(f"SSE 가 아님: status={resp.status} content-type={ctype}")
    sock = resp.fp.raw._sock if hasattr(resp.fp, "raw") else None
    event, data = "message", []
    got_first = False
    while True:
        if sock is not None:
            sock.settimeout(first_event_timeout if not got_first else max(1.0, total_timeout - (time.monotonic() - t0)))
        try:
            line = resp.readline()
        except socket.timeout:
            raise TimeoutError("첫 SSE 이벤트 시간 초과" if not got_first else "SSE 전체 시간 초과")
        if not line:
            return
        line = line.decode("utf-8", errors="replace").rstrip("\r\n")
        if line.startswith(":"):
            continue  # heartbeat 주석
        if line == "":
            if data:
                got_first = True
                yield event, "\n".join(data), time.monotonic() - t0
            event, data = "message", []
            if time.monotonic() - t0 > total_timeout:
                raise TimeoutError("SSE 전체 시간 초과")
            continue
        if line.startswith("event:"):
            event = line[6:].strip()
        elif line.startswith("data:"):
            data.append(line[5:].lstrip())


def env(name: str, default: Optional[str] = None) -> str:
    v = os.environ.get(name, default)
    if v is None:
        raise RuntimeError(f"환경변수 {name} 필요")
    return v
