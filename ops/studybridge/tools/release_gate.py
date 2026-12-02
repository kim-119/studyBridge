#!/usr/bin/env python3
"""레지스트리·외부 배포 전 게이트 — 금지 문자열(예: 교체 전 TURN 자격증명)이 산출물 안에 남아 있으면 실패.

  set SB_FORBIDDEN_FILE=<금지 문자열 목록 파일(한 줄에 하나, 저장소·패키지에 넣지 않는다)>
  python -I tools/release_gate.py <docker save tar | APK | 폴더> [...]

* docker save tar: 모든 레이어의 모든 파일을 풀어(압축 해제) 검사
* APK/zip/jar: 모든 항목을 풀어 검사(중첩 jar·zip 포함)
* 폴더: 모든 파일 검사
출력에는 금지 문자열 값을 절대 쓰지 않는다(몇 번째 항목인지와 위치만). 하나라도 발견되면 종료코드 1.
"""
import io
import json
import os
import sys
import tarfile
import zipfile


def load_forbidden():
    path = os.environ.get("SB_FORBIDDEN_FILE", "")
    if not path or not os.path.isfile(path):
        raise SystemExit("SB_FORBIDDEN_FILE 환경변수로 금지 문자열 목록 파일을 지정해야 한다(값은 저장소에 두지 않는다)")
    vals = [l.strip().encode() for l in open(path, encoding="utf-8") if l.strip()]
    if not vals:
        raise SystemExit("금지 문자열 목록이 비어 있다")
    return vals


def scan_bytes(data, where, forbidden, hits, depth=0):
    for i, v in enumerate(forbidden, 1):
        if v in data:
            hits.append(f"#{i} @ {where}")
    if depth < 3 and data[:2] == b"PK":
        try:
            z = zipfile.ZipFile(io.BytesIO(data))
            for n in z.namelist():
                scan_bytes(z.read(n), f"{where}!{n}", forbidden, hits, depth + 1)
        except zipfile.BadZipFile:
            pass


def scan_docker_save(path, forbidden, hits):
    with tarfile.open(path, "r:") as outer:
        manifest = json.load(outer.extractfile("manifest.json"))
        for layer in [l for img in manifest for l in img["Layers"]]:
            with tarfile.open(fileobj=outer.extractfile(layer), mode="r|*") as tf:
                for m in tf:
                    if m.isfile():
                        scan_bytes(tf.extractfile(m).read(), f"{os.path.basename(path)}:{layer[-12:]}:{m.name}", forbidden, hits)


def main(argv):
    forbidden = load_forbidden()
    hits = []
    for target in argv:
        if os.path.isdir(target):
            for r, _, fs in os.walk(target):
                for f in fs:
                    p = os.path.join(r, f)
                    scan_bytes(open(p, "rb").read(), p, forbidden, hits)
        elif tarfile.is_tarfile(target) and not zipfile.is_zipfile(target):
            scan_docker_save(target, forbidden, hits)
        else:
            scan_bytes(open(target, "rb").read(), target, forbidden, hits)
    for h in hits[:100]:
        print("FORBIDDEN", h)
    print(f"release-gate: targets={len(argv)} hits={len(hits)} -> {'FAIL' if hits else 'PASS'}")
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
