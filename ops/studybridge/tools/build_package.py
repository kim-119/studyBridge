#!/usr/bin/env python3
"""StudyBridge 통합 배포 패키지 조립(빌드 PC 전용, 패키지에는 들어가지 않는다).

  python -I tools/build_package.py --out <빈 폴더>/StudyBridge \
      --images <ops/portable/images> --images <새 이미지 폴더> --apk <APK> --build-info <build-info.json> \
      [--sample <database/sample 폴더>] [--zip <zip 경로>]

규칙: 출력 폴더가 비어 있지 않으면 중단(덮어쓰지 않음). .env·tls·state·backups·config/fastapi.env 는 복사하지 않는다.
이미지 tar 는 원본 SHA256SUMS 와 대조한 뒤에만 복사한다(재빌드 없음). 마지막에 비밀·개인키 혼입 검사 후 SHA256SUMS 생성.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import sys
import tarfile
import zipfile

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # ops/studybridge
SKIP_DIRS = {"tools", "tls", "state", "backups", "__pycache__", "images"}
SKIP_FILES = {".env", "fastapi.env"}
BOM = b"\xef\xbb\xbf"


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def copy_template(out):
    for root, dirs, files in os.walk(HERE):
        rel = os.path.relpath(root, HERE)
        dirs[:] = [d for d in dirs if not (rel == "." and d in SKIP_DIRS) and d != "__pycache__"]
        for f in files:
            if f in SKIP_FILES or f.endswith((".pyc",)):
                continue
            src = os.path.join(root, f)
            dst = os.path.join(out, rel, f)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            data = open(src, "rb").read()
            if f.endswith(".ps1"):                      # PowerShell 5.1: BOM 정확히 1개, CRLF
                data = BOM + data.lstrip(BOM).replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
            elif f.endswith((".sh", ".sql", ".yaml", ".conf", ".template", ".tsv", ".py", ".example", ".html")) or f == ".env.example":
                data = data.replace(b"\r\n", b"\n")      # 컨테이너가 읽는 파일은 LF
            with open(dst, "wb") as fh:
                fh.write(data)


def copy_images(out, src_dirs):
    """images.lock.tsv 의 tar 를 여러 원본 폴더(각자 SHA256SUMS 보유) 중 있는 곳에서 찾아, 체크섬 대조 후 복사한다."""
    lock = [l.split("	") for l in open(os.path.join(HERE, "images", "images.lock.tsv"), encoding="utf-8").read().splitlines()
            if l.strip() and not l.startswith("#")]
    sums = {}
    for d in src_dirs:
        for line in open(os.path.join(d, "SHA256SUMS"), encoding="utf-8"):
            if line.strip():
                h, n = line.split(None, 1)
                sums.setdefault(n.strip().lstrip("*"), (h, d))
    os.makedirs(os.path.join(out, "images"), exist_ok=True)
    for key, ref, source, iid, tar, tag in lock:
        if tar not in sums:
            raise SystemExit(f"이미지 tar 원본 없음: {tar} (폴더: {src_dirs})")
        want, d = sums[tar]
        s = os.path.join(d, tar)
        got = sha256(s)
        if want != got:
            raise SystemExit(f"이미지 tar 무결성 불일치: {tar} (SHA256SUMS {want} / 실제 {got})")
        shutil.copyfile(s, os.path.join(out, "images", tar))
        print(f"  image {key:<13} {tar} {os.path.getsize(s)/1048576:.0f}MB sha256 {got[:16]}…")
    shutil.copyfile(os.path.join(HERE, "images", "images.lock.tsv"), os.path.join(out, "images", "images.lock.tsv"))


def make_release(out, apk, build_info):
    rel = os.path.join(out, "app", "release")
    os.makedirs(rel, exist_ok=True)
    bi = json.load(open(build_info, encoding="utf-8"))
    shutil.copyfile(apk, os.path.join(rel, "StudyBridge-latest.apk"))
    shutil.copyfile(apk, os.path.join(rel, "StudyBridge-1.0.apk"))
    shutil.copyfile(build_info, os.path.join(rel, "build-info.json"))
    h = sha256(apk)
    if bi.get("sha256") != h:
        raise SystemExit(f"build-info 의 sha256 과 APK 가 다르다: {bi.get('sha256')} / {h}")
    meta = {
        "platform": "android", "packageName": "kr.co.studybridge.app.portable", "versionCode": 1, "versionName": "1.0",
        "apkVersionName": "1.0-portable",
        "downloadUrl": "/downloads/android/StudyBridge-latest.apk", "versionedDownloadUrl": "/downloads/android/StudyBridge-1.0.apk",
        "releaseDate": "2026-12-01T19:16:53+09:00",
        "releaseNotes": ["StudyBridge Portable 빌드(feature/android-portable " + bi.get("sourceCommit", "") + ")",
                         "접속 서버: " + bi.get("apiBaseUrl", "") + " — 다른 서버는 재빌드 필요"],
        "forceUpdate": False, "minimumSupportedVersionCode": 1, "sha256": h, "fileSize": os.path.getsize(apk),
        "apiBaseUrl": bi.get("apiBaseUrl"), "sourceCommit": bi.get("sourceCommit"),
    }
    with open(os.path.join(rel, "version.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(meta, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    names = sorted(n for n in os.listdir(rel) if n != "SHA256SUMS")
    with open(os.path.join(rel, "SHA256SUMS"), "w", encoding="utf-8", newline="\n") as fh:
        for n in names:
            fh.write(f"{sha256(os.path.join(rel, n))}  {n}\n")
    print(f"  apk {os.path.basename(apk)} → app/release (sha256 {h[:16]}…, {os.path.getsize(apk)} bytes)")


def pack_android_source(out, src):
    dst = os.path.join(out, "app", "android-source.tar.gz")
    with tarfile.open(dst, "w:gz") as tf:
        tf.add(src, arcname="android-source")
    print(f"  android source → app/android-source.tar.gz ({os.path.getsize(dst)/1048576:.1f}MB)")


SECRET = re.compile(rb"-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----|sk-(?:proj-)?[A-Za-z0-9_-]{32,}|AKIA[0-9A-Z]{16}|tvly-[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{36}")


def safety_check(out):
    bad = []
    for root, _, files in os.walk(out):
        for f in files:
            p = os.path.join(root, f)
            rel = os.path.relpath(p, out).replace(os.sep, "/")
            if f == ".env" or f.endswith((".key", ".pem")) or rel.startswith(("tls/", "state/", "backups/")) or rel == "config/fastapi.env":
                bad.append("PATH " + rel)
            if f.endswith((".tar", ".apk", ".gz", ".zip")):
                continue
            data = open(p, "rb").read()
            for m in SECRET.finditer(data):
                bad.append(f"CONTENT {rel}: {m.group(0)[:6]!r}")
    if bad:
        raise SystemExit("패키지에 비밀/개인키 의심 항목:\n  " + "\n  ".join(bad))


def write_sums(out):
    rows = []
    for root, _, files in os.walk(out):
        for f in files:
            p = os.path.join(root, f)
            rel = os.path.relpath(p, out).replace(os.sep, "/")
            if rel == "SHA256SUMS":
                continue
            rows.append((rel, sha256(p)))
    rows.sort()
    with open(os.path.join(out, "SHA256SUMS"), "w", encoding="utf-8", newline="\n") as fh:
        for rel, h in rows:
            fh.write(f"{h}  {rel}\n")
    return len(rows)


def make_zip(src_dir, zpath):
    if os.path.exists(zpath):
        raise SystemExit(f"zip 이 이미 있다(덮어쓰지 않음): {zpath}")
    base = os.path.dirname(src_dir)
    with zipfile.ZipFile(zpath, "w", allowZip64=True) as zf:
        for root, _, files in os.walk(src_dir):
            for f in sorted(files):
                p = os.path.join(root, f)
                arc = os.path.relpath(p, base).replace(os.sep, "/")
                stored = f.endswith((".tar", ".apk", ".gz", ".zip", ".png", ".jpg"))
                zf.write(p, arc, compress_type=zipfile.ZIP_STORED if stored else zipfile.ZIP_DEFLATED)
    print(f"zip: {zpath} ({os.path.getsize(zpath)/1048576:.1f}MB) sha256 {sha256(zpath)}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--images", required=True, action="append", help="이미지 tar 원본 폴더(SHA256SUMS 포함). 여러 번 지정 가능")
    ap.add_argument("--apk", required=True)
    ap.add_argument("--build-info", required=True)
    ap.add_argument("--sample", default="")
    ap.add_argument("--zip", default="")
    a = ap.parse_args()
    if os.path.exists(a.out) and os.listdir(a.out):
        raise SystemExit(f"출력 폴더가 비어 있지 않다(덮어쓰지 않음): {a.out}")
    os.makedirs(a.out, exist_ok=True)
    print("템플릿 복사"); copy_template(a.out)
    print("이미지(검증 후 복사)"); copy_images(a.out, a.images)
    # Android 소스는 넣지 않는다 — 소스에 운영 TURN 자격증명이 하드코딩돼 있다(2026-12-01 확인). 재빌드는 Git 브랜치에서(docs/ANDROID_APP.md)
    print("Android 릴리스"); make_release(a.out, a.apk, a.build_info)
    if a.sample:
        # 합성 샘플(백업 형식: db-studybridge.dump + storage/<버킷>/… + SHA256SUMS) — 무결성 확인 후 복사
        for line in open(os.path.join(a.sample, "SHA256SUMS"), encoding="utf-8"):
            if line.strip():
                h, n = line.split(None, 1)
                if sha256(os.path.join(a.sample, n.strip().lstrip("*"))) != h:
                    raise SystemExit(f"샘플 무결성 불일치: {n.strip().lstrip('*')}")
        dst = os.path.join(a.out, "database", "sample")
        shutil.copytree(a.sample, dst, dirs_exist_ok=True)
        n = sum(len(fs) for _, _, fs in os.walk(a.sample))
        print(f"  sample → database/sample ({n}개 파일, SHA256SUMS 확인)")
    safety_check(a.out)
    n = write_sums(a.out)
    print(f"패키지: {a.out} (파일 {n}개 + SHA256SUMS)")
    if a.zip:
        make_zip(a.out, a.zip)


if __name__ == "__main__":
    sys.exit(main())
