#!/usr/bin/env python3
"""StudyBridge Portable 통합 연동 검사 — 웹·Android 앱이 쓰는 HTTPS 공개 주소 하나로 실제 API 계약을 확인한다.

  python -I portable_api_check.py --base https://<서버>:8443 --ca ../../tls/ca.crt --state <state.json> [--phase full|persist]

- full   : 회원가입·로그인·JWT 갱신/로그아웃·CORS(Android 오리진)·SSE·자료보관함(MinIO 업로드/다운로드/권한/삭제)·프로필 사진·
           플래너(+PDF)·오답노트 목록·마인드맵·그룹스터디(+STOMP WebSocket 채팅)·그룹퀴즈 조회·게시판(+PDF 첨부)·학습리포트.
           만든 리소스를 --state 에 저장한다(테스트 전용 합성 계정·데이터).
- persist: 컨테이너 재시작 뒤 --state 의 리소스(DB 행 + MinIO 객체)가 그대로인지 확인한다.
- LLM 추론을 일으키는 요청은 보내지 않는다(학습메이트는 로컬 인사 라우팅 DIRECT_REPLY 로 SSE 경로만 확인).
- 결과: PASS / FAIL / BLOCKED / NOT TESTED 를 표준출력 표 + --report(JSON) 로 남긴다. FAIL 이 하나라도 있으면 종료 코드 1.
표준 라이브러리만 쓴다(설치 불필요).
"""
import argparse
import base64
import datetime as dt
import hashlib
import json
import os
import socket
import ssl
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

ANDROID_ORIGIN = "https://localhost"  # Capacitor Android WebView 오리진

# ── 테스트 픽스처(합성) ──────────────────────────────────────────────────────────


def tiny_pdf(text: str) -> bytes:
    """텍스트 한 줄짜리 유효 PDF(외부 라이브러리 없이)."""
    stream = f"BT /F1 18 Tf 40 760 Td ({text}) Tj ET".encode("latin-1")
    objs = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
        b"<< /Length %d >>\nstream\n" % len(stream) + stream + b"\nendstream",
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    ]
    out, offsets = bytearray(b"%PDF-1.4\n"), []
    for i, o in enumerate(objs, 1):
        offsets.append(len(out))
        out += b"%d 0 obj\n" % i + o + b"\nendobj\n"
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
    for off in offsets:
        out += b"%010d 00000 n \n" % off
    out += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, xref)
    return bytes(out)


TINY_PNG = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
)

# ── HTTP 클라이언트 ─────────────────────────────────────────────────────────────


class Resp:
    def __init__(self, status, headers, body):
        self.status, self.headers, self.body = status, headers, body

    def json(self):
        return json.loads(self.body.decode("utf-8")) if self.body else None

    def text(self, n=300):
        return self.body[:n].decode("utf-8", "replace")


class Client:
    def __init__(self, base, ca, origin=ANDROID_ORIGIN):
        self.base = base.rstrip("/")
        self.ctx = ssl.create_default_context(cafile=ca) if ca else ssl.create_default_context()
        self.origin = origin
        self.token = None

    def request(self, method, path, body=None, headers=None, auth=True, url=None, timeout=60):
        h = {"Origin": self.origin} if self.origin else {}
        h.update(headers or {})
        if auth and self.token:
            h["Authorization"] = "Bearer " + self.token
        data = body
        if isinstance(body, (dict, list)):
            data = json.dumps(body).encode("utf-8")
            h.setdefault("Content-Type", "application/json")
        req = urllib.request.Request(url or self.base + path, data=data, method=method, headers=h)
        try:
            with urllib.request.urlopen(req, context=self.ctx, timeout=timeout) as r:
                return Resp(r.status, dict(r.headers), r.read())
        except urllib.error.HTTPError as e:
            return Resp(e.code, dict(e.headers), e.read())

    def multipart(self, path, fields, files, method="POST"):
        boundary = "----sb" + uuid.uuid4().hex
        buf = bytearray()
        for k, v in fields.items():
            buf += f"--{boundary}\r\nContent-Disposition: form-data; name=\"{k}\"\r\n\r\n{v}\r\n".encode("utf-8")
        for k, (fname, ctype, data) in files.items():
            buf += (f"--{boundary}\r\nContent-Disposition: form-data; name=\"{k}\"; filename=\"{fname}\"\r\n"
                    f"Content-Type: {ctype}\r\n\r\n").encode("utf-8") + data + b"\r\n"
        buf += f"--{boundary}--\r\n".encode()
        return self.request(method, path, bytes(buf), {"Content-Type": f"multipart/form-data; boundary={boundary}"})

    def sse(self, path, body, timeout=60):
        """SSE 를 끝(done)까지 읽어 (status, content-type, [(event, data)]) 반환."""
        h = {"Origin": self.origin, "Accept": "text/event-stream", "Content-Type": "application/json",
             "Authorization": "Bearer " + self.token}
        req = urllib.request.Request(self.base + path, data=json.dumps(body).encode(), method="POST", headers=h)
        events, ev, data = [], None, []
        with urllib.request.urlopen(req, context=self.ctx, timeout=timeout) as r:
            ctype = r.headers.get("Content-Type", "")
            for raw in r:
                line = raw.decode("utf-8").rstrip("\r\n")
                if line == "":
                    if ev or data:
                        events.append((ev or "message", "\n".join(data)))
                        if ev == "done":
                            break
                    ev, data = None, []
                elif line.startswith(":"):
                    continue
                elif line.startswith("event:"):
                    ev = line[6:].strip()
                elif line.startswith("data:"):
                    data.append(line[5:].lstrip())
            return r.status, ctype, events


# ── 최소 WebSocket(STOMP over SockJS raw websocket) — 모바일 앱(useGroupSocket)과 같은 경로 ──────────


class WS:
    def __init__(self, base, ca, path, origin=ANDROID_ORIGIN):
        u = urllib.parse.urlparse(base)
        self.host, self.port = u.hostname, u.port or 443
        ctx = ssl.create_default_context(cafile=ca) if ca else ssl.create_default_context()
        raw = socket.create_connection((self.host, self.port), timeout=15)
        self.s = ctx.wrap_socket(raw, server_hostname=self.host)
        key = base64.b64encode(os.urandom(16)).decode()
        req = (f"GET {path} HTTP/1.1\r\nHost: {u.netloc}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
               f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\nOrigin: {origin}\r\n\r\n")
        self.s.sendall(req.encode())
        head = b""
        while b"\r\n\r\n" not in head:
            chunk = self.s.recv(1)
            if not chunk:
                raise ConnectionError("handshake closed")
            head += chunk
        self.status_line = head.split(b"\r\n", 1)[0].decode()
        if " 101 " not in self.status_line:
            raise ConnectionError(self.status_line)

    def _recv_exact(self, n):
        b = b""
        while len(b) < n:
            c = self.s.recv(n - len(b))
            if not c:
                raise ConnectionError("closed")
            b += c
        return b

    def recv(self):
        h = self._recv_exact(2)
        ln = h[1] & 0x7F
        if ln == 126:
            ln = struct.unpack(">H", self._recv_exact(2))[0]
        elif ln == 127:
            ln = struct.unpack(">Q", self._recv_exact(8))[0]
        payload = self._recv_exact(ln)
        return h[0] & 0x0F, payload.decode("utf-8", "replace")

    def send_text(self, text):
        p = text.encode("utf-8")
        mask = os.urandom(4)
        hdr = bytearray([0x81])
        if len(p) < 126:
            hdr.append(0x80 | len(p))
        elif len(p) < 65536:
            hdr.append(0x80 | 126); hdr += struct.pack(">H", len(p))
        else:
            hdr.append(0x80 | 127); hdr += struct.pack(">Q", len(p))
        self.s.sendall(bytes(hdr) + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(p)))

    def sockjs_send(self, frame):
        self.send_text(json.dumps([frame]))

    def wait_for(self, predicate, timeout=15):
        end = time.time() + timeout
        self.s.settimeout(timeout)
        while time.time() < end:
            op, msg = self.recv()
            if op == 8:
                raise ConnectionError("server closed: " + msg)
            if msg.startswith("a["):
                for frame in json.loads(msg[1:]):
                    if predicate(frame):
                        return frame
            elif predicate(msg):
                return msg
        raise TimeoutError("frame not received")

    def close(self):
        try:
            self.s.close()
        except OSError:
            pass


# ── 검사 실행기 ────────────────────────────────────────────────────────────────


class Checks:
    def __init__(self, args):
        self.a = args
        self.results = []
        self.st = {}
        self.public = args.base.rstrip("/")
        self.bucket_prefix = f"{self.public}/{args.bucket}/"

    def record(self, cid, name, status, detail=""):
        self.results.append({"id": cid, "item": name, "status": status, "detail": detail})
        print(f"[{status:10}] {cid} {name} — {detail}", flush=True)

    def run(self, cid, name, fn):
        try:
            out = fn()
            if isinstance(out, tuple):
                self.record(cid, name, out[0], out[1])
            else:
                self.record(cid, name, "PASS", out or "")
        except AssertionError as e:
            self.record(cid, name, "FAIL", str(e))
        except Exception as e:  # noqa: BLE001 — 예외도 실패로 기록하고 계속 진행
            self.record(cid, name, "FAIL", f"{type(e).__name__}: {e}")

    def client(self, origin=ANDROID_ORIGIN):
        return Client(self.public, self.a.ca, origin)

    def presigned_ok(self, url, expect_sha=None, expect_prefix=None):
        assert url and url.startswith(self.bucket_prefix), f"presigned URL 이 공개 주소/버킷이 아님: {str(url)[:80]}"
        assert "minio" not in url, "내부 서비스명(minio)이 URL 에 노출됨"
        q = urllib.parse.parse_qs(urllib.parse.urlparse(url).query)
        assert q.get("X-Amz-SignedHeaders") == ["host"], "Host 서명 아님"
        r = self.client().request("GET", "", url=url, auth=False)
        assert r.status == 200, f"presigned GET {r.status} {r.text(120)}"
        if expect_prefix:
            assert r.body.startswith(expect_prefix), f"내용 형식 불일치({r.body[:8]!r})"
        if expect_sha:
            assert hashlib.sha256(r.body).hexdigest() == expect_sha, "다운로드 바이트가 업로드와 다름"
        return r, q

    # ── full 단계 ──
    def full(self):
        c = self.client()
        st = self.st
        run_id = dt.datetime.now().strftime("%m%d%H%M%S")
        st["email"] = f"pt{run_id}@portable.test"
        st["password"] = "Sb!" + uuid.uuid4().hex[:9]
        st["email_b"] = f"pu{run_id}@portable.test"

        def tls_and_spa():
            r = c.request("GET", "/", auth=False)
            assert r.status == 200 and b"<div id=\"root\"" in r.body, f"SPA {r.status}"
            assert "max-age" in r.headers.get("Strict-Transport-Security", ""), "HSTS 없음"
            return f"HTTPS 200(사설 CA 검증), SPA index, HSTS={r.headers.get('Strict-Transport-Security')}"
        self.run("A01", "HTTPS(TLS 검증)·SPA 제공", tls_and_spa)

        def cors():
            r = c.request("OPTIONS", "/api/users/login", auth=False, headers={
                "Access-Control-Request-Method": "POST", "Access-Control-Request-Headers": "authorization,content-type"})
            allow = r.headers.get("Access-Control-Allow-Origin")
            assert r.status == 200 and allow in ("*", ANDROID_ORIGIN), f"preflight {r.status} ACAO={allow}"
            return f"preflight 200, Access-Control-Allow-Origin={allow}, methods={r.headers.get('Access-Control-Allow-Methods')}"
        self.run("A02", "CORS(Android WebView 오리진 https://localhost)", cors)

        def register():
            body = {"email": st["email"], "password": st["password"], "passwordConfirm": st["password"],
                    "displayName": "포터블" + run_id[-3:], "major": "컴퓨터공학"}
            r = c.request("POST", "/api/users/register", body, auth=False)
            assert r.status == 200, f"{r.status} {r.text()}"
            st["user_id"] = r.json()["id"]
            dup = c.request("POST", "/api/users/register", body, auth=False)
            assert dup.status == 400, f"중복 가입이 {dup.status}"
            rb = c.request("POST", "/api/users/register", {**body, "email": st["email_b"], "displayName": "보조" + run_id[-3:]}, auth=False)
            assert rb.status == 200, f"보조 계정 {rb.status}"
            return f"가입 200(id={st['user_id']}), 중복 이메일 400"
        self.run("A03", "회원가입(+중복 거부)", register)

        def login():
            bad = c.request("POST", "/api/users/login", {"email": st["email"], "password": "wrong-pass-1!"}, auth=False)
            assert bad.status == 401, f"오비밀번호 {bad.status}"
            r = c.request("POST", "/api/users/login", {"email": st["email"], "password": st["password"]}, auth=False)
            assert r.status == 200, f"{r.status} {r.text()}"
            j = r.json()
            assert j.get("accessToken") and j.get("refreshToken"), "토큰 없음"
            c.token, st["refresh"] = j["accessToken"], j["refreshToken"]
            no = c.request("GET", "/api/folders", auth=False)
            ok = c.request("GET", "/api/users/profile")
            assert no.status == 401 and ok.status == 200, f"무토큰 {no.status} / 토큰 {ok.status}"
            return "로그인 200(access+refresh), 오비밀번호 401, 무토큰 401, Bearer 200"
        self.run("A04", "로그인·인증(Bearer)", login)

        def refresh():
            # 일반 계정 refresh JWT 는 jti 가 없고 iat 가 초 단위 → 같은 초 안에 다시 발급하면 문자열이 같다(기존 구현).
            # 회전을 관찰하려면 초 경계를 넘긴 뒤 갱신한다.
            time.sleep(1.2)
            r = c.request("POST", "/api/users/refresh", {"refreshToken": st["refresh"]}, auth=False)
            assert r.status == 200, f"{r.status} {r.text()}"
            j = r.json()
            old = st["refresh"]
            assert j["refreshToken"] != old, "새 refresh 토큰이 이전과 같음(회전 안 됨)"
            c.token, st["refresh"] = j["accessToken"], j["refreshToken"]
            again = c.request("POST", "/api/users/refresh", {"refreshToken": old}, auth=False)
            assert again.status == 401, f"재사용된 이전 refresh 가 {again.status}"
            assert c.request("GET", "/api/users/profile").status == 200, "새 access 토큰 거부"
            return "refresh 200(회전), 이전 refresh 재사용 401, 새 access 200"
        self.run("A05", "JWT Refresh(토큰 회전)", refresh)

        def multi_device():
            # 웹과 Android 가 같은 계정으로 동시에 로그인해도 서로의 refresh 토큰을 무효화하지 않아야 한다(기기별 세션).
            web = self.client(origin=self.public)
            time.sleep(1.2)
            r = web.request("POST", "/api/users/login", {"email": st["email"], "password": st["password"]}, auth=False)
            assert r.status == 200, f"웹 로그인 {r.status}"
            web.token, web_refresh = r.json()["accessToken"], r.json()["refreshToken"]
            app_r = c.request("POST", "/api/users/refresh", {"refreshToken": st["refresh"]}, auth=False)
            assert app_r.status == 200, f"웹 로그인 뒤 앱 refresh 가 {app_r.status} — 기기별 세션이 아니다(계정당 1개)"
            c.token, st["refresh"] = app_r.json()["accessToken"], app_r.json()["refreshToken"]
            web_r = web.request("POST", "/api/users/refresh", {"refreshToken": web_refresh}, auth=False)
            assert web_r.status == 200, f"앱 refresh 뒤 웹 refresh 가 {web_r.status}"
            web.token = web_r.json()["accessToken"]
            st["web_refresh"] = web_r.json()["refreshToken"]
            st["web_token"] = web.token
            return "웹·앱 동시 로그인 → 각자 refresh 200(서로 무효화 안 함), 같은 계정 데이터 접근"
        self.run("A06", "웹·앱 동시 로그인(기기별 refresh 세션)", multi_device)

        def sse():
            r = c.request("POST", "/api/agent-rooms", {"roomName": "portable-sse", "agents": [
                {"name": "도우미", "role": "tutor", "persona": "학생의 질문을 돕는 튜터"}]})
            assert r.status in (200, 201), f"방 생성 {r.status} {r.text()}"
            room = r.json()["roomId"]
            try:
                t0 = time.time()
                status, ctype, events = c.sse(f"/api/agent-rooms/{room}/chat/stream", {"message": "안녕하세요"})
                names = [e for e, _ in events]
                assert status == 200 and "text/event-stream" in ctype, f"{status} {ctype}"
                assert "route_message" in names and names[-1] == "done", f"이벤트 {names}"
                return f"200 {ctype}, events={names}, {time.time() - t0:.2f}s (로컬 인사 라우팅 — LLM 미호출)"
            finally:
                c.request("DELETE", f"/api/agent-rooms/{room}")
        self.run("A07", "SSE 스트리밍(학습메이트 채팅 경로, TLS→nginx×2→Spring)", sse)
        self.record("A08", "학습메이트 AI 답변(qwen3:14b 추론)", "NOT TESTED",
                    "모델 미설치 + 이 PC 에서 추론 금지(사용자 지시). 파이프라인 연결(FastAPI→Ollama /api/tags)만 별도 확인")

        def folder_upload_download():
            f = c.request("POST", "/api/folders", {"name": "포터블 테스트", "parentId": None, "domain": "LEARNING_MATERIAL"})
            assert f.status in (200, 201), f"폴더 {f.status} {f.text()}"
            st["folder_id"] = f.json().get("folderId") or f.json().get("id")
            pdf = tiny_pdf(f"StudyBridge portable {run_id}")
            st["material_sha"] = hashlib.sha256(pdf).hexdigest()
            r = c.multipart("/api/materials/upload", {"title": "포터블 업로드 " + run_id, "materialType": "PDF",
                                                      "folderId": str(st["folder_id"])},
                            {"file": (f"portable-{run_id}.pdf", "application/pdf", pdf)})
            assert r.status == 200, f"업로드 {r.status} {r.text()}"
            st["material_id"] = r.json()["materialId"]
            d = c.request("GET", f"/api/materials/{st['material_id']}")
            assert d.status == 200, f"상세 {d.status}"
            url = d.json().get("s3PresignedUrl")
            _, q = self.presigned_ok(url, st["material_sha"], b"%PDF")
            items = c.request("GET", f"/api/materials/items?parentId={st['folder_id']}&domain=LEARNING_MATERIAL")
            ids = [m.get("materialId") for m in (items.json() or {}).get("materials", [])]
            assert st["material_id"] in ids, "폴더 목록에 자료 없음"
            st["material_url"] = url
            return (f"업로드 200(id={st['material_id']}) → presigned {url.split('?')[0]} GET 200, SHA-256 일치, "
                    f"X-Amz-Expires={q.get('X-Amz-Expires', ['?'])[0]}s, 폴더 목록 반영")
        self.run("B01", "자료보관함 PDF 업로드·다운로드(MinIO)", folder_upload_download)

        def presign_security():
            url = st["material_url"]
            tampered = url.replace("X-Amz-Signature=", "X-Amz-Signature=00")
            t = self.client().request("GET", "", url=tampered, auth=False)
            assert t.status == 403, f"변조 서명 {t.status}"
            noq = self.client().request("GET", "", url=url.split("?")[0], auth=False)
            assert noq.status == 403, f"서명 없는 GET {noq.status}"
            cors = self.client().request("GET", "", url=url, auth=False)
            acao = cors.headers.get("Access-Control-Allow-Origin")
            assert acao in ("*", ANDROID_ORIGIN), f"MinIO CORS(오리진 {ANDROID_ORIGIN}) ACAO={acao}"
            return f"변조 서명 403, 서명 없음 403, CORS ACAO={acao}"
        self.run("B02", "Presigned URL 서명 검증·CORS", presign_security)

        def access_control():
            other = self.client()
            r = other.request("POST", "/api/users/login", {"email": st["email_b"], "password": st["password"]}, auth=False)
            assert r.status == 200
            other.token = r.json()["accessToken"]
            st["token_b"] = other.token
            g = other.request("GET", f"/api/materials/{st['material_id']}")
            assert g.status in (403, 404), f"타인 자료 상세가 {g.status}"
            dl = other.request("DELETE", f"/api/materials/{st['material_id']}")
            assert dl.status in (403, 404), f"타인 자료 삭제가 {dl.status}"
            return f"다른 사용자: 상세 {g.status}, 삭제 {dl.status}"
        self.run("B03", "파일 접근 권한(다른 사용자 차단)", access_control)

        def delete_flow():
            pdf = tiny_pdf("delete me")
            r = c.multipart("/api/materials/upload", {"title": "삭제용", "materialType": "PDF"},
                            {"file": ("delete.pdf", "application/pdf", pdf)})
            assert r.status == 200, f"업로드 {r.status}"
            mid = r.json()["materialId"]
            url = c.request("GET", f"/api/materials/{mid}").json().get("s3PresignedUrl")
            self.presigned_ok(url)
            d = c.request("DELETE", f"/api/materials/{mid}")
            assert d.status == 200, f"삭제 {d.status}"
            gone = self.client().request("GET", "", url=url, auth=False)
            assert gone.status == 404, f"삭제 후 객체 GET {gone.status}"
            return "삭제 200 → DB 행 제거 + MinIO 객체 404(NoSuchKey)"
        self.run("B04", "파일 삭제(DB+MinIO 객체)", delete_flow)

        def profile_photo():
            r = c.multipart("/api/users/profile/image", {}, {"file": ("me.png", "image/png", TINY_PNG)})
            assert r.status == 200, f"{r.status} {r.text()}"
            key = r.json()["s3Key"]
            u = c.request("PUT", "/api/users/profile", {"displayName": "포터블" + run_id[-3:], "major": "컴퓨터공학", "photoUrl": key})
            assert u.status == 200, f"프로필 저장 {u.status} {u.text()}"
            p = c.request("GET", "/api/users/profile").json()
            self.presigned_ok(p.get("photoUrl"), hashlib.sha256(TINY_PNG).hexdigest())
            st["photo_key"] = key
            return f"업로드 200 → users.photo_url=key({key.split('/')[0]}/…) → 조회 presigned GET 200, 바이트 일치"
        self.run("B05", "프로필 사진 업로드·조회", profile_photo)

        def planner():
            today = dt.date.today()
            body = {"title": "포터블 플래너", "plannerType": "USER", "plannerDate": today.isoformat(),
                    "year": today.year, "month": today.month, "day": today.day, "goalTime": "03:00",
                    "content": "MinIO 연동 점검", "timeTableJson": json.dumps({"9": [True, True, False, False, False, False]})}
            r = c.request("POST", "/api/planners", body)
            assert r.status in (200, 201), f"생성 {r.status} {r.text()}"
            pid = r.json()["id"]
            st["planner_id"] = pid
            u = c.request("PUT", f"/api/planners/{pid}", {**body, "content": "수정됨"})
            assert u.status == 200 and u.json().get("content") == "수정됨", f"수정 {u.status}"
            lst = c.request("GET", "/api/planners")
            assert pid in [p.get("id") for p in lst.json()], "목록에 없음"
            return f"생성·수정·목록 OK(id={pid})"
        self.run("C01", "학습 플래너 CRUD", planner)

        def planner_pdf():
            pid = st["planner_id"]
            g = c.request("POST", f"/api/planners/{pid}/pdf")
            assert g.status == 200, f"PDF 생성 {g.status} {g.text()}"
            d = c.request("GET", f"/api/planners/{pid}/download-url")
            assert d.status == 200, f"download-url {d.status} {d.text()}"
            url = d.json()["downloadUrl"]
            r, _ = self.presigned_ok(url, None, b"%PDF")
            st["planner_pdf_sha"] = hashlib.sha256(r.body).hexdigest()
            return f"PDF 생성 200 → download-url → GET 200 %PDF ({len(r.body)} bytes, {r.headers.get('Content-Disposition', '')[:40]})"
        self.run("C02", "플래너 PDF 생성·다운로드(MinIO)", planner_pdf)

        def review_notes():
            r = c.request("GET", "/api/review-notes")
            assert r.status == 200 and isinstance(r.json(), list), f"{r.status}"
            return ("PASS", "목록 200. 생성(from-quiz)은 FastAPI 퀴즈 생성(LLM)이 선행돼야 해 아래 C04 참조")
        self.run("C03", "오답노트 목록", review_notes)
        self.record("C04", "오답노트 생성·PDF 다운로드", "NOT TESTED",
                    "퀴즈 생성이 qwen3:14b 추론 필요(모델 미설치·추론 금지). PDF 저장 경로(uploadBytes→MinIO)는 C02 와 동일 코드")

        def mindmap():
            body = {"title": "포터블 마인드맵", "keywords": "minio,portable", "folderId": st.get("folder_id"),
                    "sourceType": "MANUAL", "sourceId": None, "nodeCount": 2, "edgeCount": 1,
                    "rawGraphJson": json.dumps({"nodes": [{"id": "a", "label": "MinIO"}, {"id": "b", "label": "S3"}],
                                                "edges": [{"source": "a", "target": "b"}]}),
                    "obsidianMarkdown": "# MinIO\n- [[S3]]", "canvasJson": "{}"}
            r = c.request("POST", "/api/materials/mindmap", body)
            assert r.status == 200, f"{r.status} {r.text()}"
            j = r.json()
            st["mindmap_id"] = j.get("materialId")
            g = c.request("GET", f"/api/materials/{st['mindmap_id']}")
            assert g.status == 200 and g.json().get("materialType") == "MINDMAP", f"조회 {g.status}"
            return f"저장 200(MINDMAP id={st['mindmap_id']}), 조회 200. 시맨틱 그래프 생성(FastAPI LLM)은 NOT TESTED"
        self.run("C05", "마인드맵 저장·조회", mindmap)

        def group_study():
            today = dt.date.today()
            r = c.multipart("/api/groups", {
                "title": "포터블 그룹", "description": "Android 연동 점검", "startDate": today.isoformat(),
                "endDate": (today + dt.timedelta(days=30)).isoformat(), "capacity": "4", "isPublic": "true",
                "studyType": "GENERAL", "targetStudyMinutes": "240"},
                {"image": ("cover.png", "image/png", TINY_PNG)})
            assert r.status == 201, f"생성 {r.status} {r.text()}"
            gid = r.json().get("id")
            st["group_id"] = gid
            other = self.client()
            other.token = st["token_b"]
            a = other.request("POST", f"/api/groups/{gid}/apply", {"introduction": "참여합니다", "joinAnswer": "", "nickname": "보조"})
            assert a.status == 200, f"참여 {a.status} {a.text()}"
            m = c.request("GET", f"/api/groups/{gid}/members")
            assert m.status == 200 and len(m.json()) >= 2, f"멤버 {m.status}"
            detail = c.request("GET", f"/api/groups/{gid}").json() or {}
            cover = next((v for v in detail.values() if isinstance(v, str) and v.startswith(self.bucket_prefix)), None)
            if cover:
                self.presigned_ok(cover, hashlib.sha256(TINY_PNG).hexdigest())
            return f"그룹 생성 201(id={gid}, 커버 이미지 MinIO {'presigned GET 200' if cover else 'URL 미노출'}), 공개 그룹 참여 200, 멤버 {len(m.json())}명"
        self.run("D01", "그룹스터디 생성·참여(+커버 이미지)", group_study)

        def group_chat_ws():
            gid = st["group_id"]
            ws = WS(self.public, self.a.ca, f"/ws-group/{uuid.uuid4().int % 1000:03d}/{uuid.uuid4().hex[:8]}/websocket")
            try:
                assert ws.wait_for(lambda f: f == "o", 10) == "o"
                ws.sockjs_send("CONNECT\naccept-version:1.2,1.1\nheart-beat:10000,10000\nAuthorization:Bearer "
                               + c.token + "\n\n\x00")
                connected = ws.wait_for(lambda f: f.startswith("CONNECTED"), 10)
                hb = next((l for l in connected.split("\n") if l.startswith("heart-beat:")), "heart-beat:?")
                ws.sockjs_send(f"SUBSCRIBE\nid:sub-0\ndestination:/topic/group/{gid}/chat\n\n\x00")
                text = "포터블 WebSocket 채팅 " + run_id
                payload = json.dumps({"senderId": str(st["user_id"]), "senderName": "포터블", "content": text}, ensure_ascii=False)
                ws.sockjs_send(f"SEND\ndestination:/pub/group/{gid}/chat\ncontent-type:application/json\n\n{payload}\x00")
                msg = ws.wait_for(lambda f: f.startswith("MESSAGE") and text in f, 10)
            finally:
                ws.close()
            hist = c.request("GET", f"/api/groups/{gid}/chats/history")
            assert hist.status == 200 and any(h.get("content") == text for h in hist.json()), "채팅 이력에 저장 안 됨"
            st["chat_text"] = text
            return f"wss {ws.status_line.split(' ', 1)[1]} → STOMP CONNECTED({hb}) → MESSAGE 수신, 이력 API 저장 확인"
        self.run("D02", "그룹 채팅(STOMP over WSS, 앱과 같은 SockJS 경로)", group_chat_ws)

        def group_quiz():
            gid = st["group_id"]
            q = c.request("GET", f"/api/groups/{gid}/quizzes")
            s = c.request("GET", f"/api/groups/{gid}/quiz/session")
            assert q.status == 200 and s.status == 200, f"quizzes {q.status} session {s.status}"
            return ("PASS", f"퀴즈 목록 200({len(q.json() or [])}개), 세션 조회 200. 퀴즈 생성(PDF→FastAPI LLM)은 D04 NOT TESTED")
        self.run("D03", "그룹퀴즈 조회", group_quiz)
        self.record("D04", "그룹퀴즈 생성·진행", "NOT TESTED",
                    "퀴즈 생성이 FastAPI→qwen3:14b 추론 필요(모델 미설치·추론 금지). FastAPI 의 MinIO PDF 접근(boto3)은 P2-14 에서 head_bucket 200 확인")
        self.record("D05", "그룹 화상(OpenVidu/TURN)", "BLOCKED",
                    "Windows Docker Desktop 은 coturn host network 미지원(media 프로필), 공인 IP·TURN 필요")

        def board():
            pdf = tiny_pdf("board attachment")
            r = c.multipart("/api/blogs", {"title": "포터블 게시글", "content": "MinIO 첨부 테스트"},
                            {"pdf": ("attach.pdf", "application/pdf", pdf)})
            assert r.status in (200, 201), f"작성 {r.status} {r.text()}"
            bid = r.json()["blogId"]
            st["blog_id"] = bid
            g = c.request("GET", f"/api/blogs/{bid}")
            self.presigned_ok(g.json().get("pdfPresignedUrl"), hashlib.sha256(pdf).hexdigest())
            cm = c.request("POST", f"/api/blogs/{bid}/comments", {"content": "댓글 테스트"})
            assert cm.status in (200, 201), f"댓글 {cm.status} {cm.text()}"
            cid = cm.json().get("commentId")
            lst = c.request("GET", "/api/blogs?sort=latest")
            assert any(b.get("blogId") == bid for b in lst.json()), "목록에 없음"
            dc = c.request("DELETE", f"/api/blogs/{bid}/comments/{cid}")
            assert dc.status in (200, 204), f"댓글 삭제 {dc.status}"
            return f"작성 200(id={bid}, PDF 첨부 MinIO presigned GET 200), 댓글 작성·삭제, 목록 반영"
        self.run("E01", "게시판 CRUD(+PDF 첨부)", board)

        def report():
            s = c.request("POST", "/api/timers/start", {"supportsHeartbeat": True})
            assert s.status in (200, 201), f"start {s.status} {s.text()}"
            h = c.request("POST", "/api/timers/heartbeat")
            time.sleep(2)
            e = c.request("POST", "/api/timers/end", {"reason": "portable-test"})
            assert e.status in (200, 204), f"end {e.status}"
            t = c.request("GET", "/api/study-time/today")
            w = c.request("GET", "/api/study-time/weekly")
            assert t.status == 200 and w.status == 200, f"today {t.status} weekly {w.status}"
            return f"타이머 start {s.status}/heartbeat {h.status}/end {e.status}, 오늘·주간 집계 200 (weekly keys={sorted((w.json() or {}).keys())[:4]})"
        self.run("E02", "학습리포트(타이머·집계)", report)

        def logout():
            r = c.request("POST", "/api/users/logout")
            assert r.status == 200, f"{r.status}"
            again = c.request("POST", "/api/users/refresh", {"refreshToken": st["refresh"]}, auth=False)
            assert again.status == 401, f"로그아웃 후 refresh {again.status}"
            return "로그아웃 200 → refresh 401 (access 토큰은 만료까지 유효 — 기존 동작)"

        def token_types():
            # refresh 토큰은 Bearer(일반 API)로, access 토큰은 /refresh 로 쓸 수 없다
            bad = self.client()
            bad.token = st["web_refresh"]
            a = bad.request("GET", "/api/users/profile")
            assert a.status == 401, f"refresh 토큰을 Bearer 로 보냈는데 {a.status}"
            ok = self.client()
            r = ok.request("POST", "/api/users/login", {"email": st["email_b"], "password": st["password"]}, auth=False)
            b = ok.request("POST", "/api/users/refresh", {"refreshToken": r.json()["accessToken"]}, auth=False)
            assert b.status == 401, f"access 토큰으로 refresh 했는데 {b.status}"
            return "refresh 토큰 Bearer 사용 401, access 토큰으로 refresh 401"
        self.run("A10", "JWT 토큰 유형 분리", token_types)

        def logout_one_device():
            web = self.client(origin=self.public)
            web.token = st["web_token"]
            lo = web.request("POST", "/api/users/logout")
            assert lo.status == 200, f"웹 로그아웃 {lo.status}"
            w = web.request("POST", "/api/users/refresh", {"refreshToken": st["web_refresh"]}, auth=False)
            assert w.status == 401, f"로그아웃한 웹 세션 refresh 가 {w.status}"
            a = c.request("POST", "/api/users/refresh", {"refreshToken": st["refresh"]}, auth=False)
            assert a.status == 200, f"웹 로그아웃 뒤 앱 세션 refresh 가 {a.status}"
            c.token, st["refresh"] = a.json()["accessToken"], a.json()["refreshToken"]
            return "웹 로그아웃 → 웹 refresh 401, 앱 세션은 유지(200)"
        self.run("A11", "기기별 로그아웃(다른 기기 유지)", logout_one_device)

        def test_api_closed():
            anon = self.client()
            r1 = anon.request("GET", "/api/test/performance/db/0", auth=False)
            r2 = c.request("GET", "/api/test/performance/db/0")
            assert r1.status in (401, 404) and r2.status in (403, 404), f"익명 {r1.status} / 일반 사용자 {r2.status}"
            return f"/api/test/performance/db/0(읽기 전용 탐침) 익명 {r1.status}, 일반 사용자 {r2.status}(차단)"
        self.run("A12", "테스트 API 차단(/api/test/**)", test_api_closed)
        self.run("A09", "로그아웃", logout)
        st.pop("token_b", None)

    # ── persist 단계(재시작 후) ──
    def persist(self):
        st = self.st
        c = self.client()
        r = c.request("POST", "/api/users/login", {"email": st["email"], "password": st["password"]}, auth=False)
        if r.status != 200:
            self.record("R01", "재시작 후 로그인(DB 영속)", "FAIL", f"{r.status} {r.text()}")
            return
        c.token = r.json()["accessToken"]
        self.record("R01", "재시작 후 로그인(DB 영속)", "PASS", f"user id={r.json()['id']}")

        def material():
            d = c.request("GET", f"/api/materials/{st['material_id']}")
            assert d.status == 200, f"{d.status}"
            self.presigned_ok(d.json().get("s3PresignedUrl"), st["material_sha"], b"%PDF")
            return "자료 행 + MinIO 객체 유지(SHA-256 일치)"
        self.run("R02", "재시작 후 자료보관함 파일(MinIO 볼륨 영속)", material)

        def planner_pdf():
            d = c.request("GET", f"/api/planners/{st['planner_id']}/download-url")
            assert d.status == 200, f"{d.status}"
            r2, _ = self.presigned_ok(d.json()["downloadUrl"], None, b"%PDF")
            return f"플래너 PDF 유지({len(r2.body)} bytes)"
        self.run("R03", "재시작 후 플래너 PDF", planner_pdf)

        def profile():
            p = c.request("GET", "/api/users/profile").json()
            self.presigned_ok(p.get("photoUrl"), hashlib.sha256(TINY_PNG).hexdigest())
            return "프로필 사진 유지"
        self.run("R04", "재시작 후 프로필 사진", profile)

        def group_and_board():
            h = c.request("GET", f"/api/groups/{st['group_id']}/chats/history")
            assert h.status == 200 and any(m.get("content") == st["chat_text"] for m in h.json()), "채팅 이력 없음"
            b = c.request("GET", f"/api/blogs/{st['blog_id']}")
            assert b.status == 200, f"게시글 {b.status}"
            self.presigned_ok(b.json().get("pdfPresignedUrl"))
            m = c.request("GET", f"/api/materials/{st['mindmap_id']}")
            assert m.status == 200, f"마인드맵 {m.status}"
            return "그룹 채팅 이력·게시글(+첨부)·마인드맵 유지"
        self.run("R05", "재시작 후 그룹 채팅·게시판·마인드맵", group_and_board)


def main():
    # Windows 한글 콘솔(cp949)에서도 깨지지 않게(-I 모드는 PYTHONIOENCODING 을 무시한다)
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True, help="공개 HTTPS 주소, 예) https://10.30.4.163:8443")
    ap.add_argument("--ca", default="", help="사설 CA PEM(ops/portable/tls/ca.crt). 공인 인증서면 생략")
    ap.add_argument("--bucket", default="studybridge-materials")
    ap.add_argument("--state", required=True, help="full 단계가 만든 리소스 기록(JSON, state/ 아래 권장)")
    ap.add_argument("--phase", choices=["full", "persist"], default="full")
    ap.add_argument("--report", default="", help="결과 JSON 경로")
    a = ap.parse_args()
    chk = Checks(a)
    if a.phase == "full":
        chk.full()
        with open(a.state, "w", encoding="utf-8") as f:
            json.dump(chk.st, f, ensure_ascii=False, indent=1)
    else:
        with open(a.state, encoding="utf-8") as f:
            chk.st = json.load(f)
        chk.persist()
    counts = {}
    for r in chk.results:
        counts[r["status"]] = counts.get(r["status"], 0) + 1
    print("SUMMARY", json.dumps(counts, ensure_ascii=False))
    if a.report:
        with open(a.report, "w", encoding="utf-8") as f:
            json.dump({"base": a.base, "phase": a.phase, "at": dt.datetime.now().isoformat(timespec="seconds"),
                       "counts": counts, "results": chk.results}, f, ensure_ascii=False, indent=1)
    return 1 if counts.get("FAIL") else 0


if __name__ == "__main__":
    sys.exit(main())
