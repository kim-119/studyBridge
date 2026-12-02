"""Docker(BuildKit) .dockerignore 판정 시뮬레이터 — 테스트 전용, 표준 라이브러리만 사용.

moby/patternmatcher 규칙을 따른다:
  * 패턴은 컨텍스트 루트 기준 상대경로, 앞의 '/' 는 무시, filepath.Clean 적용.
  * '*' 는 '/' 를 넘지 않고, '**' 는 0개 이상의 디렉터리를 매칭한다.
  * '!' 로 시작하면 재포함(negation). 같은 경로에 여러 패턴이 맞으면 마지막 패턴이 이긴다.
  * 패턴이 상위 디렉터리에 맞으면 그 하위 파일도 맞은 것으로 본다(MatchesOrParentMatches).
실제 빌드 결과와의 최종 대조는 Phase 5 에서 이미지 파일 스캔(verify.sh image-scan)으로 한다.
"""
from __future__ import annotations

import os
import posixpath
import re
from dataclasses import dataclass
from typing import Iterable, Iterator, List


@dataclass(frozen=True)
class Rule:
    raw: str
    negate: bool
    regex: re.Pattern
    dir_prefix: str  # negation 패턴의 고정 접두(가지치기 판단용)


def _to_regex(pattern: str) -> re.Pattern:
    out, i, n = [], 0, len(pattern)
    while i < n:
        c = pattern[i]
        if c == "*":
            if i + 1 < n and pattern[i + 1] == "*":
                # '**/' → 0개 이상 디렉터리, 끝의 '**' → 무엇이든
                if i + 2 < n and pattern[i + 2] == "/":
                    out.append("(?:.*/)?")
                    i += 3
                    continue
                out.append(".*")
                i += 2
                continue
            out.append("[^/]*")
        elif c == "?":
            out.append("[^/]")
        elif c == "[":
            j = pattern.find("]", i)
            if j == -1:
                out.append(re.escape(c))
            else:
                body = pattern[i + 1:j]
                if body.startswith("!"):
                    body = "^" + body[1:]
                out.append("[" + body + "]")
                i = j
        elif c == "\\" and i + 1 < n:
            out.append(re.escape(pattern[i + 1]))
            i += 1
        else:
            out.append(re.escape(c))
        i += 1
    return re.compile("^" + "".join(out) + "$")


def parse(text: str) -> List[Rule]:
    rules: List[Rule] = []
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        negate = line.startswith("!")
        if negate:
            line = line[1:].strip()
        line = posixpath.normpath(line.lstrip("/"))
        if line in (".", ""):
            continue
        fixed = re.split(r"[*?\[]", line, maxsplit=1)[0]
        rules.append(Rule(line, negate, _to_regex(line), fixed))
    return rules


def _parents(path: str) -> List[str]:
    parts = path.split("/")
    return ["/".join(parts[: i + 1]) for i in range(len(parts) - 1)]


def is_excluded(path: str, rules: List[Rule]) -> bool:
    excluded = False
    candidates = _parents(path) + [path]
    for r in rules:
        if any(r.regex.match(c) for c in candidates):
            excluded = not r.negate
    return excluded


def _may_reinclude_under(dirpath: str, rules: List[Rule]) -> bool:
    for r in rules:
        if not r.negate:
            continue
        p = r.dir_prefix
        if p == "" or p.startswith(dirpath + "/") or dirpath.startswith(p.rstrip("/")) or "**" in r.raw:
            return True
    return False


def included_files(context_root: str, rules: List[Rule]) -> Iterator[str]:
    """컨텍스트로 전송될 파일 목록(상대경로). 재포함 가능성이 없는 제외 디렉터리는 가지치기한다."""
    for dirpath, dirnames, filenames in os.walk(context_root):
        rel_dir = os.path.relpath(dirpath, context_root).replace(os.sep, "/")
        rel_dir = "" if rel_dir == "." else rel_dir
        keep = []
        for d in dirnames:
            rel = f"{rel_dir}/{d}" if rel_dir else d
            if os.path.islink(os.path.join(dirpath, d)):
                continue
            if is_excluded(rel, rules) and not _may_reinclude_under(rel, rules):
                continue
            keep.append(d)
        dirnames[:] = keep
        for f in filenames:
            rel = f"{rel_dir}/{f}" if rel_dir else f
            if not is_excluded(rel, rules):
                yield rel


def load(path: str) -> List[Rule]:
    with open(path, encoding="utf-8") as fh:
        return parse(fh.read())


SECRET_PATTERNS: Iterable[str] = (
    r"(^|/)\.env($|\.)",            # .env, .env.local, .env.bak-* (.env.example 은 별도 허용)
    r"\.pem$", r"\.key$", r"\.p12$", r"\.pfx$", r"\.jks$", r"\.keystore$",
    r"(^|/)id_(rsa|ed25519|ecdsa|dsa)(\.pub)?$",
    r"(^|/)\.ssh/", r"(^|/)\.git/", r"(^|/)\.venv/", r"(^|/)node_modules/",
    r"(^|/)known_hosts$", r"(^|/)authorized_keys", r"credentials(\.json)?$",
    r"\.log$", r"(^|/)logs/", r"(^|/)audit_reports/",
    r"\.(gguf|safetensors|pt|pth|onnx|ckpt)$",
    r"(^|/)__pycache__/", r"\.pyc$",
)
SECRET_RE = re.compile("|".join(SECRET_PATTERNS))


def forbidden(path: str) -> bool:
    if path.endswith(".env.example"):
        return False
    return bool(SECRET_RE.search(path))
