"""hotfix_main 에서 정적으로 도달 가능한 로컬 모듈/제3자 import 를 AST 로 계산한다(코드 실행 없음).

함수 내부 지연 import 도 수집하지만, 문자열 기반 동적 import 등은 잡지 못하므로 결과는 '하한(lower bound)'이다.
그래서 Dockerfile 은 이 목록이 아니라 app/ 패키지 전체를 복사하고, 테스트는 '이 목록이 빠짐없이 포함되는가'만 본다.
"""
from __future__ import annotations

import ast
import os
import sys
from typing import Dict, Set, Tuple


def _local_tops(root: str) -> Set[str]:
    tops = set()
    for n in os.listdir(root):
        if n.startswith("."):
            continue
        p = os.path.join(root, n)
        if n.endswith(".py"):
            tops.add(n[:-3])
        elif os.path.isdir(p) and os.path.exists(os.path.join(p, "__init__.py")):
            tops.add(n)
    return tops


def _mod_path(root: str, mod: str):
    p = os.path.join(root, *mod.split("."))
    if os.path.isdir(p) and os.path.exists(os.path.join(p, "__init__.py")):
        return os.path.join(p, "__init__.py")
    if os.path.exists(p + ".py"):
        return p + ".py"
    if os.path.isdir(p):
        return p
    return None


def closure(root: str, entry: str = "hotfix_main") -> Tuple[Set[str], Dict[str, Set[str]]]:
    """(로컬 파일 상대경로 집합, {제3자 top-level 이름: 이를 import 한 모듈 집합})."""
    tops = _local_tops(root)
    seen: Set[str] = set()
    files: Set[str] = set()
    third: Dict[str, Set[str]] = {}
    stack = [entry]
    while stack:
        m = stack.pop()
        if m in seen:
            continue
        seen.add(m)
        path = _mod_path(root, m)
        if path is None or os.path.isdir(path):
            continue
        files.add(os.path.relpath(path, root).replace(os.sep, "/"))
        parts = m.split(".")
        for i in range(1, len(parts)):
            stack.append(".".join(parts[:i]))
        pkg = m if path.endswith("__init__.py") else ".".join(parts[:-1])
        tree = ast.parse(open(path, encoding="utf-8").read(), path)
        for node in ast.walk(tree):
            names = []
            if isinstance(node, ast.Import):
                names = [a.name for a in node.names]
            elif isinstance(node, ast.ImportFrom):
                if node.level:
                    base = pkg.split(".")
                    if node.level > 1:
                        base = base[: len(base) - node.level + 1]
                    b = ".".join(base)
                    mod = f"{b}.{node.module}" if node.module else b
                else:
                    mod = node.module or ""
                names = [mod] + [f"{mod}.{a.name}" for a in node.names]
            for n in names:
                if not n:
                    continue
                top = n.split(".")[0]
                if not top:
                    continue
                if top in tops:
                    if _mod_path(root, n):
                        stack.append(n)
                elif top not in sys.stdlib_module_names and top != "__future__":
                    third.setdefault(top, set()).add(m)
    return files, third


# import 이름 → 배포 패키지 이름(요구사항 파일 기준). 1:1 이 아닌 것만 적는다.
IMPORT_TO_DIST = {
    "PIL": "pillow",
    "fitz": "pymupdf",
    "docx": "python-docx",
    "dotenv": "python-dotenv",
    "yaml": "pyyaml",
    "sentence_transformers": "sentence-transformers",
    "tavily": "tavily-python",
    "zmq": "pyzmq",
}

# 런타임에서 try/except 로 감싼 선택적 import — 설치하지 않으면 기능이 폴백된다(코드 근거는 TEST_REPORT.md).
OPTIONAL_IMPORTS = {
    "tensorflow",   # app/services/study_time_prediction_service.py: 없으면 가중평균 예측 폴백(requirements 주석)
    "asyncpg",      # app/db/postgres.py: 지연 import, ai07 운영 venv 에도 미설치(=운영 미사용 경로)
}
