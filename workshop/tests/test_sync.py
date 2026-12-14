"""Integration with a disposable bare remote. Nothing contacts GitHub."""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import sync_repo as sync


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root, text=True, encoding="utf-8").strip()


class LocalSync(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        home = Path(tmp.name)
        env = patch.dict(os.environ, {"GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"})
        env.start()
        self.addCleanup(env.stop)
        self.remote, self.a, self.b = home / "repo.git", home / "a", home / "b"
        git(home, "init", "-q", "--bare", "-b", "workshop", str(self.remote))
        git(home, "init", "-q", "-b", "workshop", "a")
        git(self.a, "remote", "add", "origin", str(self.remote))
        (self.a / "cards").mkdir()
        (self.a / "cards" / "old.json").write_text("{}")
        (self.a / "game.txt").write_text("untouched")
        git(self.a, "add", ".")
        git(
            self.a,
            "-c",
            "user.name=maker",
            "-c",
            "user.email=maker@localhost",
            "commit",
            "-qm",
            "base",
        )
        git(self.a, "push", "-q", "-u", "origin", "workshop")
        git(home, "clone", "-q", str(self.remote), "b")

    def write(self, root, value=1):
        name = "cards/提案 [1].json"
        (root / name).write_text(json.dumps({"value": value}), encoding="utf-8")
        return name

    def test_submit_update_delete(self):
        name = self.write(self.a)
        (self.a / "game.txt").write_text("local")
        self.assertEqual(sync.status(self.a)["dirty"], [name])
        self.assertEqual(sync.push(self.a, "新增")["ahead"], 0)
        self.assertEqual(sync.check(self.b)["behind"], 1)
        self.assertFalse((self.b / name).exists())
        self.assertEqual(sync.pull(self.b)["behind"], 0)
        self.assertEqual((self.b / name).read_bytes(), (self.a / name).read_bytes())
        self.assertEqual((self.b / "game.txt").read_text(), "untouched")
        (self.a / name).unlink()
        sync.push(self.a, "")
        sync.pull(self.b)
        self.assertFalse((self.b / name).exists())

    def test_history(self):
        name = self.write(self.a)
        sync.push(self.a, "提交 1")
        self.write(self.a, 2)
        sync.push(self.a, "提交 2")
        history = sync.log(self.a, limit=2)
        self.assertEqual([x["message"] for x in history], ["提交 2", "提交 1"])
        self.assertIn("T", history[0]["date"])
        sync.check(self.b)
        self.assertIsNone(sync.read_revision(self.b, "HEAD", name))
        self.assertEqual(sync.read_revision(self.b, "origin/workshop", name), {"value": 2})
        self.assertEqual(sync.read_revision(self.b, history[1]["sha"], name), {"value": 1})
        for revision, path in (("bad", name), ("HEAD", "game.txt"), ("HEAD", "cards/../x.json")):
            with self.assertRaises(RuntimeError):
                sync.read_revision(self.b, revision, path)

    def test_no_overwrites(self):
        name = self.write(self.a)
        self.write(self.b, 2)
        sync.push(self.a, "new")
        with self.assertRaises(RuntimeError):
            sync.push(self.b, "race")
        with self.assertRaises(RuntimeError):
            sync.pull(self.b)
        self.assertEqual(json.loads((self.b / name).read_text())["value"], 2)
        self.assertEqual(sync.status(self.b)["behind"], 1)

    def test_forbid_staged_or_pending_unrelated(self):
        (self.a / "game.txt").write_text("secret")
        git(self.a, "add", "game.txt")
        self.write(self.a)
        with self.assertRaises(RuntimeError):
            sync.push(self.a, "block")
        git(self.a, "-c", "user.name=a", "-c", "user.email=a@local", "commit", "-qm", "noncard")
        with self.assertRaises(RuntimeError):
            sync.push(self.a, "block")
        self.assertEqual(sync.check(self.b)["behind"], 0)

    def test_retry_after_network_error(self):
        original = sync._git

        def fail(root, *args, **kwargs):
            if "push" in args:
                raise RuntimeError("offline")
            return original(root, *args, **kwargs)

        self.write(self.a)
        with patch.object(sync, "_git", fail), self.assertRaises(RuntimeError):
            sync.push(self.a, "first")
        self.assertEqual(sync.status(self.a)["ahead"], 1)
        self.assertFalse(sync.status(self.a)["dirty"])
        self.assertEqual(sync.push(self.a, "retry")["ahead"], 0)
        self.assertEqual(sync.check(self.b)["behind"], 1)

    def test_invalid_repo_branch_or_data(self):
        self.assertFalse(sync.status(self.a.parent)["ready"])
        (self.a / "cards/old.json").write_text("invalid")
        with self.assertRaises(RuntimeError):
            sync.push(self.a, "")
        git(self.a, "checkout", "-qb", "main")
        self.assertFalse(sync.status(self.a)["ready"])
        with self.assertRaises(RuntimeError):
            sync.push(self.a, "")


if __name__ == "__main__":
    unittest.main()
