"""운영 스크립트 안전 계약: 문법, 금지 명령, 레지스트리/태그 규칙."""
import glob
import os
import re
import shutil
import subprocess
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PORTABLE = os.path.abspath(os.path.join(HERE, "..", ".."))
SCRIPTS = os.path.join(PORTABLE, "scripts")
REQUIRED = ["install.sh", "install.ps1", "backup.sh", "restore.sh", "verify.sh", "push.sh", "pull.sh", "rollback.sh"]

FORBIDDEN = [
    (r"down\s+(-[a-zA-Z]*v\b|--volumes)", "docker compose down -v 금지"),
    (r"system\s+prune", "docker system prune 금지"),
    (r"volume\s+(rm|prune)", "볼륨 삭제 금지"),
    (r"image\s+prune", "이미지 prune 금지"),
    (r"push\s+--force|push\s+-f\b", "git 강제 push 금지"),
    (r"systemctl\s+(restart|stop|disable|enable|start)", "systemd 조작 금지(운영 서버 보호)"),
    (r"iptables|ufw\s", "방화벽 변경 금지"),
    (r"docker\s+login", "공용 서버 인증 변경 금지 — 로그인은 사용자가 격리 환경에서 직접"),
    (r"jaehyeon2k", "기존 계정 참조 금지"),
]


def strip_comments(text):
    return "\n".join(l for l in text.splitlines() if not l.lstrip().startswith("#"))


def read(path):
    with open(path, encoding="utf-8-sig") as fh:
        return fh.read()


def find_bash():
    """실제로 bash 를 실행할 수 있는 경로. Windows 의 System32\\bash.exe 는 WSL 릴레이라
    기본 배포판(docker-desktop 등)에 /bin/bash 가 없으면 실패하므로 제외하고 Git Bash 를 찾는다.
    (subprocess 의 'bash' 는 CreateProcess 검색 순서상 System32 를 PATH 보다 먼저 본다.)"""
    if os.name != "nt":
        return shutil.which("bash")
    sysroot = os.path.normcase(os.environ.get("SystemRoot", r"C:\Windows"))
    for d in os.environ.get("PATH", "").split(os.pathsep):
        cand = os.path.join(d, "bash.exe")
        nc = os.path.normcase(os.path.abspath(cand))
        if os.path.isfile(cand) and not nc.startswith(sysroot) and "windowsapps" not in nc:
            return cand
    for cand in (r"C:\Program Files\Git\bin\bash.exe", r"C:\Program Files\Git\usr\bin\bash.exe"):
        if os.path.isfile(cand):
            return cand
    return None


def find_pwsh():
    """PowerShell 7. SB_PWSH 로 경로를 지정할 수 있다(포터블 설치 등)."""
    p = os.environ.get("SB_PWSH")
    return p if p and os.path.isfile(p) else shutil.which("pwsh")


class Scripts(unittest.TestCase):
    def test_required_scripts_exist(self):
        for f in REQUIRED:
            self.assertTrue(os.path.isfile(os.path.join(SCRIPTS, f)), f)

    @unittest.skipUnless(find_bash(), "bash 없음")
    def test_bash_syntax(self):
        bash = find_bash()
        for f in glob.glob(os.path.join(SCRIPTS, "**", "*.sh"), recursive=True):
            r = subprocess.run([bash, "-n", f], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, f"{f}: {r.stderr}")

    def test_strict_mode(self):
        for f in glob.glob(os.path.join(SCRIPTS, "*.sh")):
            self.assertIn("set -euo pipefail", read(f), f)

    def test_no_forbidden_commands(self):
        hits = []
        for f in glob.glob(os.path.join(SCRIPTS, "**", "*"), recursive=True):
            if not os.path.isfile(f) or "__pycache__" in f:  # 테스트가 import 하며 생기는 .pyc 는 검사 대상이 아니다
                continue
            body = strip_comments(read(f))
            for pat, why in FORBIDDEN:
                if re.search(pat, body, re.I):
                    hits.append(f"{os.path.basename(f)}: {why}")
        self.assertEqual(hits, [])

    def test_push_guards(self):
        body = read(os.path.join(SCRIPTS, "push.sh"))
        self.assertIn("SB_PUSH_APPROVED", body)          # 명시 승인 없이는 push 안 함
        self.assertIn("--promote-latest", body)          # latest 는 별도 플래그로만
        self.assertIn("image-scan", body)                # push 전 이미지 비밀 스캔
        self.assertRegex(body, r"kimdohyen")

    @unittest.skipUnless(find_pwsh(), "pwsh 없음 — .ps1 구문은 Windows 에서 검증")
    def test_powershell_syntax(self):
        for p in glob.glob(os.path.join(SCRIPTS, "*.ps1")):
            r = subprocess.run([find_pwsh(), "-NoProfile", "-Command",
                                f"$e=$null; $null=[System.Management.Automation.Language.Parser]::ParseFile('{p}',[ref]$null,[ref]$e); if($e){{$e;exit 1}}"],
                               capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, p + r.stdout + r.stderr)

    def test_ps1_files_have_utf8_bom(self):
        # 한글이 든 BOM 없는 UTF-8 .ps1 은 Windows PowerShell 5.1 이 ANSI 코드페이지(ko-KR=CP949)로 읽어
        # 따옴표가 깨진다 → '#Requires -Version 7.0' 안내 대신 엉뚱한 파서 오류(2026-12-01 Windows 실측:
        # diagnose-windows.ps1 32건, install.ps1 3건). BOM 이 있으면 5.1/7 모두 UTF-8 로 읽는다.
        for p in glob.glob(os.path.join(SCRIPTS, "*.ps1")):
            with open(p, "rb") as fh:
                head = fh.read(6)
            self.assertEqual(head[:3], b"\xef\xbb\xbf", f"{os.path.basename(p)}: UTF-8 BOM 필요")
            # BOM 이 두 번이면 두 번째 U+FEFF 가 '#Requires' 앞 문자로 읽혀 param 블록이 깨진다(2026-12-01 실제 발생)
            self.assertNotEqual(head[3:6], b"\xef\xbb\xbf", f"{os.path.basename(p)}: BOM 중복")

    @unittest.skipUnless(os.name == "nt" and shutil.which("powershell"), "Windows PowerShell 5.1 없음")
    def test_ps1_parse_under_windows_powershell_51(self):
        # 5.1 로 잘못 실행해도 파싱은 되어야 #Requires 가 'PowerShell 7 필요'를 정확히 알린다.
        for p in glob.glob(os.path.join(SCRIPTS, "*.ps1")):
            r = subprocess.run(["powershell", "-NoProfile", "-NonInteractive", "-Command",
                                f"$e=$null; $null=[System.Management.Automation.Language.Parser]::ParseFile('{p}',[ref]$null,[ref]$e); if($e){{$e.Count;exit 1}}"],
                               capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, f"{os.path.basename(p)}: 5.1 파서 오류 {r.stdout.strip()}")

    def test_gitattributes_force_lf_for_container_files(self):
        # Git for Windows 기본 core.autocrlf=true 로 받으면 .sh 가 CRLF 가 되어 Linux 컨테이너/ bash 에서
        # 'set: pipefail\r: invalid option' 로 실패한다(2026-12-01 Windows 새 클론에서 실측: 전부 w/crlf).
        # 사용자 git 설정에 의존하지 않도록 저장소가 LF 를 강제해야 한다.
        root = os.path.abspath(os.path.join(PORTABLE, "..", ".."))
        self.assertRegex(read(os.path.join(root, ".gitattributes")), r"(?m)^\*\.sh\s+text\s+eol=lf\s*$")
        self.assertRegex(read(os.path.join(PORTABLE, ".gitattributes")), r"(?m)^\*\s+text=auto\s+eol=lf\s*$")

    def test_container_and_shell_files_checked_out_with_lf(self):
        root = os.path.abspath(os.path.join(PORTABLE, "..", ".."))
        targets = [os.path.join(root, "scripts", "ai-route-gate.sh")]
        for pat in ("**/*.sh", "**/*.py", "**/*.yaml", "docker/*", "docker/nginx/*", "**/*.list", "**/*.Modelfile"):
            targets += glob.glob(os.path.join(PORTABLE, pat), recursive=True)
        crlf = []
        for f in sorted(set(targets)):
            if os.path.isfile(f) and "__pycache__" not in f and os.sep + "state" + os.sep not in f:
                with open(f, "rb") as fh:
                    if b"\r\n" in fh.read():
                        crlf.append(os.path.relpath(f, root))
        self.assertEqual(crlf, [], "CRLF 체크아웃 — .gitattributes 적용 후 재체크아웃 필요")

    def test_source_build_never_reuses_registry_tags(self):
        # local-main 회귀(2026-12-02 실측): --build 이미지가 kimdohyen/*:<운영 SHA> 태그를 덮어써
        # 같은 PC 의 기존 이미지 태그가 소스 빌드본으로 바뀌었다. 소스 빌드는 로컬 전용 네임스페이스로만 태그한다.
        for name in ("install.sh", "install.ps1"):
            body = strip_comments(read(os.path.join(SCRIPTS, name)))
            self.assertIn("SB_LOCAL_BUILD_NAMESPACE", body, name)
            self.assertRegex(body, r"studybridge-local", name)

    def test_restore_db_allows_only_fresh_install(self):
        # local-main 회귀(V30, 2026-12-02): install 직후 Spring 이 public 테이블 45개를 만들어
        # README 대로 "install → restore.sh db" 를 하면 항상 거부됐다. 데이터가 없는 새 설치 DB 만
        # (Spring·FastAPI 정지 후) 비우고 복원하며, 사용자 데이터가 하나라도 있으면 계속 거부해야 한다.
        body = strip_comments(read(os.path.join(SCRIPTS, "restore.sh")))
        END_FN = chr(10) + "}" + chr(10)
        fn = body[body.index("restore_db() {"):]
        fn = fn[:fn.index(END_FN)]
        self.assertIn("is_fresh_install_db", fn)                       # 판정 함수 사용
        guard = body[body.index("is_fresh_install_db() {"):]
        guard = guard[:guard.index(END_FN)]
        self.assertIn("ADMIN_EMAIL", guard)                             # 관리자 1명만 허용
        self.assertIn("table_name = 'users'", guard)                    # users(관리자) 외 모든 테이블 0행
        self.assertIn("'rag'", guard)                                   # initdb 가 만든 rag 스키마도 비어 있어야
        self.assertIn("DROP SCHEMA IF EXISTS rag CASCADE", fn)          # 덤프와 겹치는 rag 객체 제거(단일 트랜잭션 중단 방지)
        self.assertIn("덮어쓰지 않는다", fn)                             # 비어 있지 않으면 여전히 거부
        stop_at = fn.index("stop spring")
        drop_at = fn.index("DROP SCHEMA public CASCADE")
        self.assertLess(stop_at, drop_at, "앱 정지 후에만 스키마 초기화")
        self.assertIn("--single-transaction", fn)                        # 복원 실패 시 반쯤 복원된 상태 방지

    def test_diagnose_is_read_only(self):
        body = strip_comments(read(os.path.join(SCRIPTS, "diagnose-windows.ps1")))
        for bad in (r"'(start|stop|restart|rm|kill|pull|build|push|login)'", r"compose'\s*,\s*@\('(up|down)"):
            self.assertNotRegex(body, bad)


if __name__ == "__main__":
    unittest.main()
