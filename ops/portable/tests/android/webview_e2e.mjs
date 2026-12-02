#!/usr/bin/env node
// StudyBridge Portable — Android 앱(실제 APK) ↔ Portable Docker 백엔드 E2E.
//   node webview_e2e.mjs --apk <apk> --api https://<서버>:8443 --out <증빙 폴더> [--adb <adb 경로>] [--serial emulator-5554]
// 앱 WebView(오리진 https://localhost)에 Chrome DevTools Protocol 로 붙어서
//  · 실제 화면(회원가입·로그인·홈·자료보관함·플래너·게시판) 조작 + 스크린샷
//  · 앱 네트워크 스택 그대로(NSC 사설 CA 신뢰, CORS, mixed content 차단) API·SSE·WebSocket·MinIO presigned 다운로드
// 를 확인한다. Portable APK 는 디버그 빌드라 WebView 디버깅이 켜져 있다(운영 릴리스에는 해당 없음).
// 외부 패키지 없이 Node 22+ 내장 fetch/WebSocket 만 쓴다. LLM 추론을 일으키는 요청은 보내지 않는다.
import { execFileSync } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const args = Object.fromEntries(process.argv.slice(2).reduce((acc, v, i, a) => (v.startsWith('--') ? [...acc, [v.slice(2), a[i + 1]]] : acc), []));
const ADB = args.adb || 'adb';
const SERIAL = args.serial || 'emulator-5554';
const API = (args.api || '').replace(/\/+$/, '');
const OUT = args.out || '.';
const PKG = 'kr.co.studybridge.app.portable';
const ACT = 'kr.co.studybridge.app.MainActivity';
const BUCKET = args.bucket || 'studybridge-materials';
mkdirSync(OUT, { recursive: true });

const results = [];
const record = (id, item, status, detail = '') => {
  results.push({ id, item, status, detail });
  console.log(`[${status.padEnd(10)}] ${id} ${item} — ${detail}`);
};
const adb = (...a) => execFileSync(ADB, ['-s', SERIAL, ...a], { encoding: 'utf8', maxBuffer: 64 << 20 });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const shot = (name) => {
  const png = execFileSync(ADB, ['-s', SERIAL, 'exec-out', 'screencap', '-p'], { maxBuffer: 64 << 20 });
  writeFileSync(join(OUT, `${name}.png`), png);
  return `${name}.png`;
};

// ── CDP ──
let ws; let seq = 0; const pending = new Map();
async function connectDevtools() {
  const sock = adb('shell', 'cat', '/proc/net/unix').split('\n').map((l) => l.trim().split(/\s+/).pop())
    .filter((n) => n && n.startsWith('@webview_devtools_remote_'));
  const pid = adb('shell', 'pidof', PKG).trim();
  const name = sock.find((n) => n.endsWith(`_${pid}`)) || sock[sock.length - 1];
  if (!name) throw new Error('WebView devtools 소켓 없음(디버그 빌드인지 확인)');
  execFileSync(ADB, ['-s', SERIAL, 'forward', 'tcp:9333', `localabstract:${name.slice(1)}`]);
  for (let i = 0; i < 30; i++) {
    try {
      const targets = await (await fetch('http://127.0.0.1:9333/json')).json();
      const page = targets.find((t) => t.type === 'page' && t.url.startsWith('https://localhost'));
      if (page) {
        ws = new WebSocket(page.webSocketDebuggerUrl);
        await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
        ws.onmessage = (m) => {
          const msg = JSON.parse(m.data);
          if (msg.id && pending.has(msg.id)) { pending.get(msg.id)(msg); pending.delete(msg.id); }
        };
        return page.url;
      }
    } catch { /* WebView 준비 중 */ }
    await sleep(1000);
  }
  throw new Error('https://localhost 페이지 타깃을 찾지 못함');
}
const cdp = (method, params = {}) => new Promise((res) => { const id = ++seq; pending.set(id, res); ws.send(JSON.stringify({ id, method, params })); });
async function evaluate(expression, timeoutMs = 60000) {
  const r = await Promise.race([
    cdp('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true, userGesture: true }),
    sleep(timeoutMs).then(() => ({ result: { exceptionDetails: { text: 'timeout' } } })),
  ]);
  const res = r.result || {};
  if (res.exceptionDetails) throw new Error(res.exceptionDetails.exception?.description || res.exceptionDetails.text);
  return res.result?.value;
}
async function waitFor(expression, timeoutMs = 20000) {
  const end = Date.now() + timeoutMs;
  while (Date.now() < end) {
    try { if (await evaluate(expression, 5000)) return true; } catch { /* 페이지 전환 중 */ }
    await sleep(400);
  }
  throw new Error(`대기 시간 초과: ${expression.slice(0, 80)}`);
}
async function step(id, item, fn) {
  try {
    const out = await fn();
    if (Array.isArray(out)) record(id, item, out[0], out[1]); else record(id, item, 'PASS', out || '');
  } catch (e) { record(id, item, 'FAIL', String(e.message || e).slice(0, 400)); }
}
// 앱은 HashRouter(https://localhost/#/경로) — 해시만 바꿔 화면 전환(페이지 재로드 없음)
const route = () => evaluate(`location.hash.replace(/^#/, '') || '/'`);
const go = async (path) => {
  await evaluate(`location.hash = ${JSON.stringify('#' + path)}; true`);
  await waitFor(`location.hash === ${JSON.stringify('#' + path)}`);
  await evaluate(HELPERS);
  await sleep(1800);
};
// 브라우저 컨텍스트 도우미(입력값 설정은 React 가 인식하도록 native setter + input 이벤트)
const HELPERS = `window.__sb = window.__sb || {
  set(el, v) { const p = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
    Object.getOwnPropertyDescriptor(p, 'value').set.call(el, v); el.dispatchEvent(new Event('input', { bubbles: true })); },
  async sha(buf) { return [...new Uint8Array(await crypto.subtle.digest('SHA-256', buf))].map(b => b.toString(16).padStart(2, '0')).join(''); },
  auth() { return { Authorization: 'Bearer ' + localStorage.getItem('token') }; },
}; true`;

function tinyPdf(text) {
  const stream = `BT /F1 18 Tf 40 760 Td (${text}) Tj ET`;
  const objs = ['<< /Type /Catalog /Pages 2 0 R >>', '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
    `<< /Length ${stream.length} >>\nstream\n${stream}\nendstream`, '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>'];
  let out = '%PDF-1.4\n'; const offs = [];
  objs.forEach((o, i) => { offs.push(out.length); out += `${i + 1} 0 obj\n${o}\nendobj\n`; });
  const x = out.length;
  out += `xref\n0 ${objs.length + 1}\n0000000000 65535 f \n${offs.map((o) => `${String(o).padStart(10, '0')} 00000 n \n`).join('')}`;
  return out + `trailer\n<< /Size ${objs.length + 1} /Root 1 0 R >>\nstartxref\n${x}\n%%EOF\n`;
}

async function main() {
  const runId = new Date().toISOString().replace(/\D/g, '').slice(4, 14);
  const email = `app${runId}@portable.test`;
  const password = `Sb!${randomBytes(4).toString('hex')}9`;
  const state = { email, password };

  await step('W00', 'APK 설치·실행(adb)', async () => {
    if (args.apk) adb('install', '-r', args.apk);
    adb('shell', 'am', 'force-stop', PKG);
    adb('shell', 'am', 'start', '-W', '-n', `${PKG}/${ACT}`);
    const ver = adb('shell', 'dumpsys', 'package', PKG).match(/versionName=(\S+)/)?.[1];
    const url = await connectDevtools();
    await evaluate(HELPERS);
    return `${PKG} ${ver} 실행, WebView 페이지 ${url}`;
  });

  await step('W01', 'WebView 오리진·네이티브 플랫폼', async () => {
    const v = await evaluate(`({ origin: location.origin, platform: window.Capacitor?.getPlatform?.(), native: window.Capacitor?.isNativePlatform?.(), ua: navigator.userAgent.match(/Chrome\\/[\\d.]+/)?.[0] })`);
    if (v.origin !== 'https://localhost' || v.platform !== 'android') throw new Error(JSON.stringify(v));
    return `origin=${v.origin} platform=${v.platform} native=${v.native} WebView ${v.ua}`;
  });

  await step('W02', 'TLS(NSC 사설 CA)·CORS — 앱 네트워크 스택으로 API 호출', async () => {
    const v = await evaluate(`fetch(${JSON.stringify(API + '/api/app/version')}).then(async r => ({ s: r.status, b: await r.text() }))`);
    if (v.s !== 404 || !v.b.includes('NO_RELEASE')) throw new Error(JSON.stringify(v));
    return `${API}/api/app/version → ${v.s} NO_RELEASE (TLS 신뢰·CORS 통과, 자체 업데이트 메타 없음=정상)`;
  });

  await step('W03', '평문 HTTP 차단(mixed content/cleartext)', async () => {
    const v = await evaluate(`fetch(${JSON.stringify(API.replace('https://', 'http://') + '/api/app/version')}).then(r => 'ALLOWED ' + r.status, e => 'BLOCKED ' + e.name)`);
    if (!v.startsWith('BLOCKED')) throw new Error(v);
    return `http:// 요청 → ${v}`;
  });

  await step('W04', '회원가입(실제 화면)', async () => {
    await go('/register');
    shot('01-register-empty');
    await evaluate(`(() => { const f = document.querySelector('form'); const ins = [...f.querySelectorAll('input')];
      const pw = ins.filter(i => i.type === 'password'); const tx = ins.filter(i => i.type === 'text');
      __sb.set(ins.find(i => i.type === 'email'), ${JSON.stringify(email)}); __sb.set(pw[0], ${JSON.stringify(password)}); __sb.set(pw[1], ${JSON.stringify(password)});
      __sb.set(tx[0], '앱사용자'); if (tx[1]) __sb.set(tx[1], '컴퓨터공학');
      const cb = ins.find(i => i.type === 'checkbox'); if (cb && !cb.checked) cb.click(); return true; })()`);
    shot('02-register-filled');
    await evaluate(`document.querySelector('form button[type=submit]').click(); true`);
    await waitFor(`location.hash === '#/login'`, 20000);
    return `가입 후 /login 이동 (${email})`;
  });

  await step('W05', '로그인(실제 화면) → 홈', async () => {
    await sleep(800);
    await evaluate(HELPERS);
    await evaluate(`(() => { const f = document.querySelector('form'); __sb.set(f.querySelector('input[type=email]'), ${JSON.stringify(email)});
      __sb.set(f.querySelector('input[type=password], input[placeholder*="비밀번호"]'), ${JSON.stringify(password)}); return true; })()`);
    shot('03-login-filled');
    await evaluate(`document.querySelector('form button[type=submit]').click(); true`);
    await waitFor(`(location.hash === '#/' || location.hash === '') && !!localStorage.getItem('token') && !!localStorage.getItem('refreshToken')`, 25000);
    await sleep(2500);
    shot('04-home');
    const uid = await evaluate(`localStorage.getItem('userId')`);
    state.userId = uid;
    return `홈 진입, access/refresh 토큰 저장(userId=${uid})`;
  });

  await step('W06', '세션 보안 저장소(Android Keystore) + 앱 재시작 후 자동 로그인', async () => {
    await evaluate(HELPERS);
    const vault = await evaluate(`window.Capacitor.Plugins.StudyBridgeSecureSession.readRefreshToken().then(r => !!r.refreshToken)`);
    if (!vault) throw new Error('보안 저장소에 refresh 토큰 없음');
    adb('shell', 'am', 'force-stop', PKG);
    adb('shell', 'am', 'start', '-W', '-n', `${PKG}/${ACT}`);
    await sleep(1500);
    await connectDevtools();
    await waitFor(`!!localStorage.getItem('token') && !location.hash.startsWith('#/login')`, 25000);
    await evaluate(HELPERS);
    await sleep(2500);
    shot('05-home-after-restart');
    return '보안 저장소 refresh 토큰 확인 → 강제 종료·재실행 후 로그인 유지';
  });

  await step('W07', '자료보관함 PDF 업로드·다운로드(앱 → Spring → MinIO, presigned CORS)', async () => {
    const pdf = tinyPdf(`app upload ${runId}`);
    const v = await evaluate(`(async () => {
      const bytes = new TextEncoder().encode(${JSON.stringify(pdf)});
      const fd = new FormData(); fd.append('title', '앱 업로드 ${runId}'); fd.append('materialType', 'PDF');
      fd.append('file', new Blob([bytes], { type: 'application/pdf' }), 'app-${runId}.pdf');
      const up = await fetch(${JSON.stringify(API)} + '/api/materials/upload', { method: 'POST', headers: __sb.auth(), body: fd });
      if (up.status !== 200) return { err: 'upload ' + up.status + ' ' + (await up.text()).slice(0, 120) };
      const id = (await up.json()).materialId;
      const d = await (await fetch(${JSON.stringify(API)} + '/api/materials/' + id, { headers: __sb.auth() })).json();
      const url = d.s3PresignedUrl;
      const dl = await fetch(url);
      const got = await dl.arrayBuffer();
      return { id, host: new URL(url).host, path: new URL(url).pathname.split('/').slice(0, 3).join('/'), status: dl.status,
               acao: dl.headers.get('access-control-allow-origin'), same: (await __sb.sha(bytes)) === (await __sb.sha(got)) };
    })()`);
    if (v.err || v.status !== 200 || !v.same) throw new Error(JSON.stringify(v));
    state.materialId = v.id;
    return `업로드 id=${v.id} → presigned ${v.host}${v.path}/… GET ${v.status}(CORS ${v.acao}), SHA-256 일치`;
  });

  await step('W08', '자료보관함 화면에 업로드 자료 표시', async () => {
    await go('/archive');
    await waitFor(`document.body.innerText.includes('앱 업로드 ${runId}')`, 20000);
    shot('06-archive');
    return '목록에 "앱 업로드" 표시';
  });

  await step('W09', '자료 상세(PDF 미리보기 — pdf.js 가 presigned URL 을 cross-origin fetch)', async () => {
    await go(`/archive/${state.materialId}`);
    await sleep(4000);
    shot('07-material-detail');
    const v = await evaluate(`({ canvas: document.querySelectorAll('canvas').length, text: document.body.innerText.slice(0, 200) })`);
    if (!(v.canvas > 0)) throw new Error(`PDF 캔버스 없음 — 화면: ${v.text.replace(/\s+/g, ' ').slice(0, 120)}`);
    return `PDF 렌더 canvas ${v.canvas}개(presigned URL cross-origin fetch + pdf.js)`;
  });

  await step('W10', '프로필 사진 업로드·조회(앱)', async () => {
    const v = await evaluate(`(async () => {
      const png = Uint8Array.from(atob('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='), c => c.charCodeAt(0));
      const fd = new FormData(); fd.append('file', new Blob([png], { type: 'image/png' }), 'me.png');
      const up = await fetch(${JSON.stringify(API)} + '/api/users/profile/image', { method: 'POST', headers: __sb.auth(), body: fd });
      if (up.status !== 200) return { err: 'upload ' + up.status };
      const key = (await up.json()).s3Key;
      const put = await fetch(${JSON.stringify(API)} + '/api/users/profile', { method: 'PUT', headers: { ...__sb.auth(), 'Content-Type': 'application/json' },
        body: JSON.stringify({ displayName: '앱사용자', major: '컴퓨터공학', photoUrl: key }) });
      const p = await (await fetch(${JSON.stringify(API)} + '/api/users/profile', { headers: __sb.auth() })).json();
      const img = await fetch(p.photoUrl); const got = await img.arrayBuffer();
      return { put: put.status, get: img.status, same: (await __sb.sha(png)) === (await __sb.sha(got)) };
    })()`);
    if (v.err || v.put !== 200 || v.get !== 200 || !v.same) throw new Error(JSON.stringify(v));
    await go('/mypage');
    shot('08-mypage');
    return `업로드→프로필 저장 ${v.put}→presigned GET ${v.get}, 바이트 일치`;
  });

  await step('W11', '학습 플래너 생성(앱) + 화면 표시', async () => {
    const today = new Date().toISOString().slice(0, 10);
    const v = await evaluate(`fetch(${JSON.stringify(API)} + '/api/planners', { method: 'POST', headers: { ...__sb.auth(), 'Content-Type': 'application/json' },
      body: JSON.stringify({ title: '앱 플래너 ${runId}', plannerType: 'USER', plannerDate: '${today}', content: '앱에서 작성' }) }).then(async r => ({ s: r.status, j: await r.json() }))`);
    if (v.s !== 200 && v.s !== 201) throw new Error(JSON.stringify(v).slice(0, 200));
    state.plannerId = v.j.id; state.plannerTitle = `앱 플래너 ${runId}`;
    await go('/planner');
    // 기본 탭은 '로드맵 플래너' — USER 플래너는 '사용자 플래너' 탭에 있다
    await evaluate(`(() => { const t = [...document.querySelectorAll('button,[role=tab],a,div')].find(e => e.children.length <= 2 && /^사용자 플래너/.test(e.innerText.trim())); t && t.click(); return !!t; })()`);
    await waitFor(`document.body.innerText.includes('앱 플래너 ${runId}')`, 15000);
    shot('09-planner-user-tab');
    return `생성 id=${v.j.id}(앱 fetch) → '사용자 플래너' 탭 목록에 제목 표시`;
  });

  await step('W12', 'SSE 스트리밍(앱 fetch ReadableStream)', async () => {
    const v = await evaluate(`(async () => {
      const room = await (await fetch(${JSON.stringify(API)} + '/api/agent-rooms', { method: 'POST', headers: { ...__sb.auth(), 'Content-Type': 'application/json' },
        body: JSON.stringify({ roomName: 'app-sse', agents: [{ name: '도우미', role: 'tutor', persona: '학생의 질문을 돕는 튜터' }] }) })).json();
      const r = await fetch(${JSON.stringify(API)} + '/api/agent-rooms/' + room.roomId + '/chat/stream', { method: 'POST',
        headers: { ...__sb.auth(), 'Content-Type': 'application/json', Accept: 'text/event-stream' }, body: JSON.stringify({ message: '안녕하세요' }) });
      const rd = r.body.getReader(); const dec = new TextDecoder(); let buf = '';
      while (true) { const { value, done } = await rd.read(); if (done) break; buf += dec.decode(value); if (buf.includes('event:done')) break; }
      await fetch(${JSON.stringify(API)} + '/api/agent-rooms/' + room.roomId, { method: 'DELETE', headers: __sb.auth() });
      return { status: r.status, ctype: r.headers.get('content-type'), events: [...buf.matchAll(/event:(\\w+)/g)].map(m => m[1]) };
    })()`);
    if (v.status !== 200 || !v.events.includes('done')) throw new Error(JSON.stringify(v));
    return `${v.status} ${v.ctype} events=${v.events.join(',')} (로컬 인사 라우팅, LLM 미호출)`;
  });

  await step('W13', '그룹스터디 생성 + WebSocket(STOMP/SockJS) 채팅(앱 WebView 의 wss)', async () => {
    const v = await evaluate(`(async () => {
      const today = new Date(); const end = new Date(Date.now() + 30 * 864e5);
      const fd = new FormData(); Object.entries({ title: '앱 그룹 ${runId}', description: '앱 E2E', startDate: today.toISOString().slice(0, 10),
        endDate: end.toISOString().slice(0, 10), capacity: '4', isPublic: 'true', studyType: 'GENERAL', targetStudyMinutes: '240' }).forEach(([k, v]) => fd.append(k, v));
      const g = await fetch(${JSON.stringify(API)} + '/api/groups', { method: 'POST', headers: __sb.auth(), body: fd });
      if (g.status !== 201) return { err: 'group ' + g.status };
      const gid = (await g.json()).id;
      const text = '앱 WebSocket 채팅 ${runId}';
      const url = ${JSON.stringify(API.replace('https://', 'wss://'))} + '/ws-group/' + String(Math.floor(Math.random() * 1000)).padStart(3, '0') + '/' + Math.random().toString(36).slice(2, 10) + '/websocket';
      const got = await new Promise((resolve) => {
        const ws = new WebSocket(url); const t = setTimeout(() => resolve('timeout'), 15000);
        ws.onmessage = (m) => {
          if (m.data === 'o') ws.send(JSON.stringify(['CONNECT\\naccept-version:1.2\\nheart-beat:10000,10000\\n\\n\\u0000']));
          else if (m.data.startsWith('a[')) for (const f of JSON.parse(m.data.slice(1))) {
            if (f.startsWith('CONNECTED')) {
              ws.send(JSON.stringify(['SUBSCRIBE\\nid:sub-0\\ndestination:/topic/group/' + gid + '/chat\\n\\n\\u0000']));
              ws.send(JSON.stringify(['SEND\\ndestination:/pub/group/' + gid + '/chat\\ncontent-type:application/json\\n\\n' +
                JSON.stringify({ senderId: localStorage.getItem('userId'), senderName: '앱사용자', content: text }) + '\\u0000']));
            } else if (f.startsWith('MESSAGE') && f.includes(text)) { clearTimeout(t); ws.close(); resolve('MESSAGE'); }
          }
        };
        ws.onerror = () => { clearTimeout(t); resolve('ws-error'); };
      });
      const hist = await (await fetch(${JSON.stringify(API)} + '/api/groups/' + gid + '/chats/history', { headers: __sb.auth() })).json();
      return { gid, got, saved: hist.some(h => h.content === text) };
    })()`);
    if (v.err || v.got !== 'MESSAGE' || !v.saved) throw new Error(JSON.stringify(v));
    state.groupId = v.gid;
    await go(`/groupstudy/${v.gid}`);
    await sleep(2500);
    shot('10-group-detail');
    return `그룹 id=${v.gid}, wss STOMP MESSAGE 수신, 채팅 이력 저장`;
  });

  await step('W14', '학습리포트 화면', async () => {
    await go('/study-report');
    await sleep(2500);
    shot('11-report');
    const t = await evaluate(`document.body.innerText.slice(0, 120)`);
    return `화면 표시: ${t.replace(/\s+/g, ' ').slice(0, 80)}`;
  });

  // 웹↔앱 동기화: 앱이 만든 데이터를 서버(=웹이 보는 API)에서, 웹 쪽(호스트)에서 만든 게시글을 앱 화면에서 확인
  await step('W15', '웹↔앱 데이터 동기화(앱 생성→웹 조회, 웹 생성→앱 화면)', async () => {
    const login = await fetch(`${API}/api/users/login`, { method: 'POST', headers: { 'Content-Type': 'application/json', Origin: API },
      body: JSON.stringify({ email, password }) });
    if (login.status !== 200) throw new Error('웹 로그인 ' + login.status);
    const { accessToken } = await login.json();
    const H = { Authorization: `Bearer ${accessToken}`, Origin: API };
    const planners = await (await fetch(`${API}/api/planners`, { headers: H })).json();
    if (!planners.some((p) => p.id === state.plannerId)) throw new Error('앱 플래너가 웹 API 에 없음');
    const fd = new FormData(); fd.append('title', `웹 게시글 ${runId}`); fd.append('content', '웹에서 작성 → 앱에서 확인');
    const post = await fetch(`${API}/api/blogs`, { method: 'POST', headers: H, body: fd });
    if (post.status !== 200 && post.status !== 201) throw new Error('웹 게시글 ' + post.status);
    await go('/knowledge');
    await waitFor(`document.body.innerText.includes('웹 게시글 ${runId}')`, 20000);
    shot('12-knowledge-web-post');
    // 웹에서 같은 계정으로 로그인한 뒤에도 앱의 refresh 토큰(기기별 세션)이 그대로 동작해야 한다 — 앱 코드의 갱신 함수 경로와 같은 요청
    const appRefresh = await evaluate(`fetch(${JSON.stringify(API)} + '/api/users/refresh', { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refreshToken: localStorage.getItem('refreshToken') }) }).then(async r => { const j = r.status === 200 ? await r.json() : {};
      if (j.accessToken) { localStorage.setItem('token', j.accessToken); localStorage.setItem('refreshToken', j.refreshToken); } return r.status; })`);
    if (appRefresh !== 200) throw new Error(`웹 로그인 뒤 앱 refresh ${appRefresh} — 기기별 세션 아님`);
    return '앱 플래너 → 웹 API 조회 OK, 웹 게시글 → 앱 게시판 화면 표시 OK, 웹 로그인 뒤에도 앱 refresh 200(기기별 세션)';
  });

  writeFileSync(join(OUT, 'webview-e2e.json'), JSON.stringify({ api: API, at: new Date().toISOString(), results, state: { email, userId: state.userId } }, null, 1));
  const counts = results.reduce((a, r) => ({ ...a, [r.status]: (a[r.status] || 0) + 1 }), {});
  console.log('SUMMARY', JSON.stringify(counts));
  try { ws?.close(); } catch { /* noop */ }
  process.exit(counts.FAIL ? 1 : 0);
}
main().catch((e) => { console.error(e); process.exit(2); });
