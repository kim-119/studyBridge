"""HF 임베딩 모델 복원/검증 (ADR-0002) — FastAPI 이미지 안에서 실행한다(huggingface_hub 포함).

  python -I hf_restore.py --manifest MODEL_MANIFEST.json --hf-home /models/hf [--download]

* --download: MODEL_MANIFEST 의 고정 revision(40자리 커밋)으로 목록에 있는 파일만 받는다(main 을 따라가지 않음).
  받은 뒤 refs/main 을 그 revision 으로 쓴다 — 앱은 이름(revision 기본 main)으로 로드하므로, 이게 없으면 오프라인에서
  못 찾고 온라인이면 허브의 최신 main 으로 바뀔 수 있다. refs/main 이 이미 다른 커밋이면 덮어쓰지 않고 실패한다.
* 검증(항상): 파일별 크기 + LFS 파일은 sha256, 일반 파일은 git blob sha1 을 MODEL_MANIFEST 값과 대조(네트워크 없음).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
from typing import Callable, List, Optional


def _repo_dir(hub: str, repo: str) -> str:
    return os.path.join(hub, "models--" + repo.replace("/", "--"))


def _digest(path: str, algo: str, git_size: Optional[int] = None) -> str:
    h = hashlib.new(algo)
    if git_size is not None:
        h.update(b"blob %d\0" % git_size)
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def verify(entry: dict, hub: str) -> List[str]:
    """문제 목록을 돌려준다(빈 목록 = 통과)."""
    problems: List[str] = []
    base = _repo_dir(hub, entry["repo"])
    rev = entry["revision"]
    refs = os.path.join(base, "refs", "main")
    try:
        with open(refs) as fh:
            got = fh.read().strip()
        if got != rev:
            problems.append(f"refs/main={got[:12]} != pinned {rev[:12]}")
    except FileNotFoundError:
        problems.append("refs/main 없음")
    snap = os.path.join(base, "snapshots", rev)
    for f in entry["files"]:
        p = os.path.join(snap, *f["path"].split("/"))
        real = os.path.realpath(p)
        if not os.path.isfile(real):
            problems.append(f"{f['path']}: 없음")
            continue
        size = os.path.getsize(real)
        if size != f["size"]:
            problems.append(f"{f['path']}: size {size} != {f['size']}")
            continue
        if "sha256" in f:
            got = _digest(real, "sha256")
            want = f["sha256"]
        else:
            got = _digest(real, "sha1", git_size=size)
            want = f["git_oid"]
        if got != want:
            problems.append(f"{f['path']}: digest {got[:12]} != {want[:12]}")
    return problems


def _hub_download(repo_id: str, revision: str, allow_patterns: List[str], cache_dir: str) -> None:
    from huggingface_hub import snapshot_download  # 이미지 안에서만 필요
    snapshot_download(repo_id=repo_id, revision=revision, allow_patterns=allow_patterns, cache_dir=cache_dir)


def download(entry: dict, hub: str, downloader: Callable = _hub_download) -> None:
    base = _repo_dir(hub, entry["repo"])
    rev = entry["revision"]
    refs = os.path.join(base, "refs", "main")
    if os.path.exists(refs):
        with open(refs) as fh:
            cur = fh.read().strip()
        if cur != rev:
            raise SystemExit(f"refs/main 이 다른 커밋({cur[:12]}) — 기존 캐시를 덮어쓰지 않는다(빈 볼륨에서 다시)")
    downloader(repo_id=entry["repo"], revision=rev,
               allow_patterns=[f["path"] for f in entry["files"]], cache_dir=hub)
    os.makedirs(os.path.dirname(refs), exist_ok=True)
    with open(refs, "w") as fh:
        fh.write(rev)


def main(argv: Optional[List[str]] = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--hf-home", required=True)
    ap.add_argument("--download", action="store_true")
    a = ap.parse_args(argv)
    with open(a.manifest, encoding="utf-8-sig") as fh:
        man = json.load(fh)
    hub = os.path.join(a.hf_home, "hub")
    rc = 0
    for entry in (h for h in man["hf_models"] if h.get("required")):
        if a.download:
            download(entry, hub)
        problems = verify(entry, hub)
        total = sum(f["size"] for f in entry["files"])
        if problems:
            rc = 1
            print(f"FAIL {entry['repo']}@{entry['revision'][:12]}")
            for p in problems:
                print("   - " + p)
        else:
            print(f"OK   {entry['repo']}@{entry['revision'][:12]} files={len(entry['files'])} bytes={total}")
    return rc


if __name__ == "__main__":
    sys.exit(main())
