"""이미지 비밀 스캐너(scripts/lib/image_scan.py) 계약 — 합성 tar 로 검증(Docker 불필요).

평탄화(docker export)만 보면 아래 레이어에 들어갔다가 위 레이어에서 지워진(whiteout) 비밀은 보이지 않지만,
push 하면 그 레이어도 그대로 레지스트리에 올라간다. 그래서 `docker save` 아카이브의 레이어를 하나씩 검사한다.
"""
import importlib.util
import io
import json
import os
import tarfile
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCAN = os.path.abspath(os.path.join(HERE, "..", "..", "scripts", "lib", "image_scan.py"))
FAKE_KEY = b"sk-proj-" + b"Q" * 40          # 실제 키가 아닌 패턴 일치용 더미


def load():
    spec = importlib.util.spec_from_file_location("image_scan", SCAN)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def tar_bytes(files, gz=False):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz" if gz else "w") as tf:
        for name, data in files.items():
            ti = tarfile.TarInfo(name)
            ti.size = len(data)
            tf.addfile(ti, io.BytesIO(data))
    return buf.getvalue()


def docker_save_archive(path, layers):
    """docker save(containerd/OCI 겸용) 형태: blobs/sha256/<n> 레이어 + manifest.json."""
    names = []
    with tarfile.open(path, "w") as outer:
        for i, data in enumerate(layers):
            name = f"blobs/sha256/{i:064x}"
            ti = tarfile.TarInfo(name)
            ti.size = len(data)
            outer.addfile(ti, io.BytesIO(data))
            names.append(name)
        cfg = json.dumps({"architecture": "amd64"}).encode()
        ti = tarfile.TarInfo("blobs/sha256/" + "c" * 64); ti.size = len(cfg); outer.addfile(ti, io.BytesIO(cfg))
        man = json.dumps([{"Config": "blobs/sha256/" + "c" * 64, "RepoTags": ["x:y"], "Layers": names}]).encode()
        ti = tarfile.TarInfo("manifest.json"); ti.size = len(man); outer.addfile(ti, io.BytesIO(man))


class FlattenedScan(unittest.TestCase):
    def setUp(self):
        self.mod = load()

    def scan(self, files):
        with tarfile.open(fileobj=io.BytesIO(tar_bytes(files)), mode="r|") as tf:
            return self.mod.scan_tar(tf)[1]

    def test_clean_app_passes(self):
        self.assertEqual(self.scan({"app/main.py": b"print('hi')\n", "etc/ssl/certs/ca.pem": b"x"}), [])

    def test_key_in_app_detected(self):
        v = self.scan({"app/cfg.py": b"KEY='" + FAKE_KEY + b"'\n"})
        self.assertTrue(any(x.startswith("CONTENT app/cfg.py") for x in v), v)

    def test_documented_dummy_allowed(self):
        self.assertEqual(self.scan({"app/doc.md": b"AKIAIOSFODNN7EXAMPLE"}), [])

    def test_system_python_ca_bundle_allowed_but_other_pem_flagged(self):
        # 베이스 python 이미지의 pip 내장 certifi = 공개 CA 141개, 개인키 0(2026-12-01 실이미지 확인) → 오탐 허용
        v = self.scan({"usr/local/lib/python3.12/site-packages/pip/_vendor/certifi/cacert.pem": b"x",
                       "usr/local/lib/python3.12/site-packages/evil/server.pem": b"x"})
        self.assertEqual(v, ["PATH usr/local/lib/python3.12/site-packages/evil/server.pem"])

    def test_pem_and_root_env_detected(self):
        v = self.scan({"app/studybridge2026.pem": b"x", ".env": b"A=1"})
        self.assertIn("PATH app/studybridge2026.pem", v)
        self.assertIn("PATH .env", v)


class LayerScan(unittest.TestCase):
    """아래 레이어의 비밀을 위 레이어가 whiteout 으로 지운 이미지 — 레이어 검사만 잡는다."""

    def setUp(self):
        self.mod = load()
        self.tmp = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.tmp.name, "save.tar")

    def tearDown(self):
        self.tmp.cleanup()

    def test_secret_deleted_in_upper_layer_is_still_found(self):
        lower = tar_bytes({"app/cfg.py": b"K='" + FAKE_KEY + b"'\n", "app/studybridge2026.pem": b"x"})
        upper = tar_bytes({"app/.wh.cfg.py": b"", "app/.wh.studybridge2026.pem": b""}, gz=True)
        docker_save_archive(self.path, [lower, upper])
        report = self.mod.scan_docker_save(self.path)
        self.assertEqual(len(report), 2)                      # 레이어 2개 모두 검사
        bad = [v for _, _, vs in report for v in vs]
        self.assertTrue(any("app/cfg.py" in v for v in bad), bad)
        self.assertTrue(any("studybridge2026.pem" in v for v in bad), bad)

    def test_clean_layers_pass(self):
        docker_save_archive(self.path, [tar_bytes({"app/a.py": b"x=1\n"}), tar_bytes({"app/b.py": b"y=2\n"}, gz=True)])
        report = self.mod.scan_docker_save(self.path)
        self.assertEqual([vs for _, _, vs in report], [[], []])


if __name__ == "__main__":
    unittest.main()
