#!/usr/bin/env python3
"""이미지 비밀 스캔 (컨테이너는 실행하지 않는다)
  평탄화: docker export <created-container> | image_scan.py <label>
  레이어: docker save <image> -o x.tar && image_scan.py --docker-save x.tar <label>
          — 아래 레이어에 들어갔다가 위 레이어에서 whiteout 으로 지워진 파일도 push 시 그대로 올라가므로 레이어마다 검사

검사:
  1. 경로: *.pem/*.key/.env*/id_*/.ssh/.git/.venv(앱 경로)/가중치/로그 — 특히 studybridge2026.pem
  2. 내용: 앱 경로(/app, /usr/share/nginx/html)의 텍스트와 jar 안 설정 파일에서 실제 키 패턴
     (공식 문서용 더미 AKIAIOSFODNN7EXAMPLE 등은 허용 목록)
출력: 위반 목록(값은 앞 6자만), 종료코드 0=깨끗 1=위반
"""
import io
import json
import os
import re
import sys
import tarfile
import zipfile

APP_PREFIXES = ("app/", "usr/share/nginx/html/")
PATH_BAD = re.compile(
    r"(^|/)studybridge2026\.pem$|\.pem$|\.key$|\.p12$|\.pfx$|\.jks$|\.keystore$|"
    r"(^|/)\.env($|\.(?!example$))|(^|/)id_(rsa|ed25519|ecdsa|dsa)(\.pub)?$|(^|/)\.ssh/|"
    r"(^|/)\.git/|(^|/)authorized_keys|(^|/)known_hosts$|\.(gguf|safetensors|ckpt)$")
# 시스템 경로의 공개 CA 인증서 등은 정상(예: etc/ssl/certs/*.pem, python certifi)
PATH_OK = re.compile(r"^(etc/ssl/|usr/share/ca-certificates/|usr/lib/ssl/|etc/pki/|"
                     r"opt/venv/lib/python3\.12/site-packages/(certifi|pip/_vendor/certifi|botocore|tornado/test|"
                     r"httplib2|grpc|kiwipiepy|tavily|requests)/|usr/lib/python3[^/]*/test/|opt/java/openjdk/|"
                     # 베이스 python 이미지의 시스템 pip 내장 certifi(공개 CA 묶음, 개인키 0 — 2026-12-01 확인)
                     r"usr/local/lib/python3\.\d+/site-packages/(certifi|pip/_vendor/certifi)/)")
SECRET = re.compile(rb"(sk-(?:proj-)?[A-Za-z0-9_-]{32,}|AKIA[0-9A-Z]{16}|tvly-[A-Za-z0-9]{20,}|"
                    rb"-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----|xox[bp]-[0-9A-Za-z-]{20,}|"
                    rb"ghp_[A-Za-z0-9]{36})")
DUMMY = {b"AKIAIOSFODNN7EXAMPLE"}
TEXT_EXT = re.compile(r"\.(py|js|mjs|css|html|json|yaml|yml|txt|md|properties|conf|env|cfg|ini|sh|jsonl)$")


def scan_bytes(name, data, violations):
    for m in SECRET.finditer(data):
        tok = m.group(0)
        if tok in DUMMY or tok.startswith(b"sk-ABCDEFGHI"):
            continue
        violations.append(f"CONTENT {name}: {tok[:6].decode(errors='replace')}…")


def scan_tar(tf):
    """열린 tarfile(스트림 모드 가능)을 검사해 (항목 수, 위반 목록)을 돌려준다."""
    violations = []
    n = 0
    for m in tf:
        n += 1
        name = m.name[2:] if m.name.startswith("./") else m.name
        # whiteout(.wh.<이름>)은 삭제 표시 — 경로 검사는 원래 이름으로(삭제된 비밀 파일 흔적도 보고)
        base = os.path.basename(name)
        shown = os.path.join(os.path.dirname(name), base[4:]).replace(os.sep, "/") if base.startswith(".wh.") else name
        if PATH_BAD.search(name) and not PATH_OK.search(name):
            violations.append(f"PATH {name}")
        elif shown != name and PATH_BAD.search(shown) and not PATH_OK.search(shown):
            violations.append(f"WHITEOUT {name} (아래 레이어에 {shown} 존재)")
        if not m.isfile():
            continue
        limit = 400 * 1024 * 1024 if name.endswith(".jar") else 8 * 1024 * 1024
        if m.size > limit:
            continue
        if name.startswith(APP_PREFIXES) and (TEXT_EXT.search(name) or name.endswith(".jar")):
            data = tf.extractfile(m).read()
            if name.endswith(".jar"):
                try:
                    z = zipfile.ZipFile(io.BytesIO(data))
                    for zi in z.namelist():
                        if re.search(r"\.(yml|yaml|properties|json)$", zi):
                            scan_bytes(f"{name}!{zi}", z.read(zi), violations)
                except zipfile.BadZipFile:
                    violations.append(f"JAR-UNREADABLE {name}")
            else:
                scan_bytes(name, data, violations)
    return n, violations


def scan_docker_save(path):
    """docker save 아카이브(docker-archive / containerd OCI 겸용)의 레이어를 순서대로 검사.
    반환: [(레이어 경로, 항목 수, 위반 목록), ...]"""
    report = []
    with tarfile.open(path, "r:") as outer:
        manifest = json.load(outer.extractfile("manifest.json"))
        layers = [l for img in manifest for l in img["Layers"]]
        for layer in layers:
            with tarfile.open(fileobj=outer.extractfile(layer), mode="r|*") as tf:
                n, v = scan_tar(tf)
            report.append((layer, n, v))
    return report


def main(argv):
    if len(argv) >= 2 and argv[0] == "--docker-save":
        label = argv[2] if len(argv) > 2 else argv[1]
        report = scan_docker_save(argv[1])
        bad = 0
        for layer, n, v in report:
            bad += len(v)
            print(f"[layer-scan] {label} {layer[-19:]}: entries={n} violations={len(v)}")
            for x in v[:200]:
                print("  " + x)
        print(f"[layer-scan] {label}: layers={len(report)} violations={bad}")
        return 1 if bad else 0
    label = argv[0] if argv else "image"
    tf = tarfile.open(fileobj=sys.stdin.buffer, mode="r|")
    n, violations = scan_tar(tf)
    print(f"[image-scan] {label}: entries={n} violations={len(violations)}")
    for v in violations[:200]:
        print("  " + v)
    return 1 if violations else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
