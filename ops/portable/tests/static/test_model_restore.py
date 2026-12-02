"""모델 복원 계약 (ADR-0002): 공식 레지스트리/허브에서 받되 운영 digest·revision 과 같을 때만 채택한다.

* Ollama: 공식 pull 후 `ollama list` ID + 모든 blob SHA-256 + MODEL_MANIFEST 레이어 집합을 검증한다.
* HF: 고정 revision 의 파일만 받고, 파일별 LFS sha256 / git blob sha1 을 MODEL_MANIFEST 값과 오프라인 대조한다.
"""
import glob
import hashlib
import importlib.util
import json
import os
import re
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PORTABLE = os.path.abspath(os.path.join(HERE, "..", ".."))
SCRIPTS = os.path.join(PORTABLE, "scripts")
MANIFEST = os.path.join(PORTABLE, "MODEL_MANIFEST.json")
HF_RESTORE = os.path.join(SCRIPTS, "lib", "hf_restore.py")


def read(path):
    with open(path, encoding="utf-8-sig") as fh:
        return fh.read()


def load_hf_restore():
    spec = importlib.util.spec_from_file_location("hf_restore", HF_RESTORE)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def git_blob_sha1(data: bytes) -> str:
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


class Manifest(unittest.TestCase):
    def setUp(self):
        self.m = json.loads(read(MANIFEST))

    def test_required_hf_model_pins_every_file(self):
        req = [h for h in self.m["hf_models"] if h.get("required")]
        self.assertTrue(req)
        for h in req:
            self.assertRegex(h["revision"], r"^[0-9a-f]{40}$")
            files = h.get("files")
            self.assertTrue(files, f"{h['repo']}: 파일별 digest 목록(files) 필요")
            for f in files:
                self.assertIn("path", f)
                self.assertIsInstance(f["size"], int)
                self.assertTrue(("sha256" in f) ^ ("git_oid" in f), f)
                if "sha256" in f:
                    self.assertRegex(f["sha256"], r"^[0-9a-f]{64}$")
                else:
                    self.assertRegex(f["git_oid"], r"^[0-9a-f]{40}$")
            self.assertEqual(sum(f["size"] for f in files), h["snapshot_bytes"])
            # snapshot_files(최상위 이름) 와 files 가 같은 집합이어야 한다
            tops = sorted({f["path"].split("/")[0] for f in files})
            self.assertEqual(tops, sorted(h["snapshot_files"]))

    def test_ollama_models_restore_policy_is_official_pull_first(self):
        for m in self.m["ollama_models"]:
            if not m.get("required"):
                continue
            self.assertIn("공식", m["restore"], m["name"])
            self.assertRegex(m["tag_digest"], r"^sha256:[0-9a-f]{64}$")


class HfRestoreVerifier(unittest.TestCase):
    """hf_restore.py 의 검증 로직을 가짜 HF 캐시로 시험(네트워크 없음)."""

    REPO = "intfloat/fake-e5"
    REV = "d" * 40

    def _entry(self, files):
        return {"repo": self.REPO, "revision": self.REV, "required": True,
                "files": files, "snapshot_bytes": sum(f["size"] for f in files),
                "snapshot_files": sorted({f["path"].split("/")[0] for f in files})}

    def _populate(self, hub, contents, *, refs_main=None):
        base = os.path.join(hub, "models--intfloat--fake-e5")
        snap = os.path.join(base, "snapshots", self.REV)
        for path, data in contents.items():
            p = os.path.join(snap, *path.split("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as fh:
                fh.write(data)
        if refs_main is not None:
            os.makedirs(os.path.join(base, "refs"), exist_ok=True)
            with open(os.path.join(base, "refs", "main"), "w") as fh:
                fh.write(refs_main)
        return base

    def setUp(self):
        self.mod = load_hf_restore()
        self.tmp = tempfile.TemporaryDirectory()
        self.hub = os.path.join(self.tmp.name, "hub")
        self.big = b"\x00weights" * 100
        self.small = b'{"a": 1}\n'
        self.files = [
            {"path": "model.safetensors", "size": len(self.big), "sha256": hashlib.sha256(self.big).hexdigest()},
            {"path": "1_Pooling/config.json", "size": len(self.small), "git_oid": git_blob_sha1(self.small)},
        ]

    def tearDown(self):
        self.tmp.cleanup()

    def test_valid_cache_passes(self):
        self._populate(self.hub, {"model.safetensors": self.big, "1_Pooling/config.json": self.small},
                       refs_main=self.REV)
        problems = self.mod.verify(self._entry(self.files), self.hub)
        self.assertEqual(problems, [])

    def test_tampered_lfs_file_fails(self):
        self._populate(self.hub, {"model.safetensors": self.big[:-1] + b"X", "1_Pooling/config.json": self.small},
                       refs_main=self.REV)
        problems = self.mod.verify(self._entry(self.files), self.hub)
        self.assertTrue(any("model.safetensors" in p for p in problems), problems)

    def test_tampered_git_file_fails(self):
        self._populate(self.hub, {"model.safetensors": self.big, "1_Pooling/config.json": b'{"a": 2}\n'},
                       refs_main=self.REV)
        problems = self.mod.verify(self._entry(self.files), self.hub)
        self.assertTrue(any("1_Pooling/config.json" in p for p in problems), problems)

    def test_missing_file_fails(self):
        self._populate(self.hub, {"model.safetensors": self.big}, refs_main=self.REV)
        problems = self.mod.verify(self._entry(self.files), self.hub)
        self.assertTrue(any("1_Pooling/config.json" in p for p in problems), problems)

    def test_refs_main_must_point_to_pinned_revision(self):
        # 앱은 이름(revision=main)으로 로드하므로 refs/main 이 고정 revision 을 가리켜야 같은 모델이 뜬다
        self._populate(self.hub, {"model.safetensors": self.big, "1_Pooling/config.json": self.small},
                       refs_main="e" * 40)
        problems = self.mod.verify(self._entry(self.files), self.hub)
        self.assertTrue(any("refs/main" in p for p in problems), problems)

    def test_download_uses_pinned_revision_and_only_listed_files_then_writes_refs(self):
        calls = {}

        def fake_download(repo_id, revision, allow_patterns, cache_dir):
            calls.update(repo_id=repo_id, revision=revision, allow_patterns=sorted(allow_patterns),
                         cache_dir=cache_dir)
            self._populate(cache_dir, {"model.safetensors": self.big, "1_Pooling/config.json": self.small})

        self.mod.download(self._entry(self.files), self.hub, downloader=fake_download)
        self.assertEqual(calls["revision"], self.REV)
        self.assertEqual(calls["repo_id"], self.REPO)
        self.assertEqual(calls["allow_patterns"], ["1_Pooling/config.json", "model.safetensors"])
        self.assertEqual(self.mod.verify(self._entry(self.files), self.hub), [])

    def test_download_refuses_when_refs_main_points_elsewhere(self):
        self._populate(self.hub, {}, refs_main="e" * 40)
        with self.assertRaises(SystemExit):
            self.mod.download(self._entry(self.files), self.hub, downloader=lambda **k: None)


class RestoreScripts(unittest.TestCase):
    def setUp(self):
        self.ps1 = read(os.path.join(SCRIPTS, "restore-models.ps1"))
        self.sh = read(os.path.join(SCRIPTS, "restore.sh"))

    def test_ps1_offers_official_pull_for_text_vision_and_hf(self):
        for p in ("PullText", "PullVision", "PullHf"):
            self.assertRegex(self.ps1, rf"\[switch\]\${p}\b", p)

    def test_ps1_pull_verifies_blobs_and_manifest_layers(self):
        # ollama list ID 12자리만 보지 않는다 — 블롭 실제 해시와 MODEL_MANIFEST 레이어 집합까지
        self.assertRegex(self.ps1, r"function Invoke-OfficialPull")
        body = self.ps1.split("function Invoke-OfficialPull", 1)[1]
        self.assertIn("Test-Blobs", body)
        self.assertIn("Test-ModelLayers", body)

    def test_ps1_waits_for_ollama_instead_of_fixed_sleep(self):
        self.assertNotRegex(self.ps1, r"Start-Sleep\s+-Seconds\s+3\b")
        self.assertIn("Wait-Ollama", self.ps1)

    def test_ps1_never_runs_two_ollama_servers_on_one_volume(self):
        # 실행 중인 스택의 ollama 와 임시 ollama 가 같은 모델 디렉터리에 동시에 쓰지 않게:
        # 볼륨을 쓰는 실행 중 Ollama 가 있으면 그 컨테이너로 pull(install.ps1 → restore-models.ps1 순서 지원,
        # restore.sh --pull 의 compose exec 와 같은 방식), Ollama 가 아닌 컨테이너가 쓰고 있으면 중단.
        body = self.ps1.split("function Invoke-OfficialPull", 1)[1].split("\nfunction ", 1)[0]
        self.assertRegex(body, r"--filter\s+\"?volume=")
        self.assertIn("ollama --version", body)            # 사용 중 컨테이너가 Ollama 인지 확인
        self.assertRegex(body, r"if \(\$own\)\s*\{\s*docker stop")  # 자기가 띄운 임시 서버만 멈춘다

    def test_hf_pull_uses_shared_verifier_with_pinned_revision(self):
        self.assertIn("hf_restore.py", self.ps1)
        self.assertIn("hf_restore.py", self.sh)
        self.assertNotRegex(self.ps1 + self.sh, r"revision\s*=\s*['\"]main['\"]")

    def test_sh_pull_also_verifies_blobs(self):
        body = self.sh.split("restore_models()", 1)[1].split("restore_hf()", 1)[0]
        pull = body.split("else", 1)[0]
        self.assertIn("verify_blobs", pull)


if __name__ == "__main__":
    unittest.main()
