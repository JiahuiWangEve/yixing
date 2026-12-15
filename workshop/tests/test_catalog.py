"""Offline catalog lifecycle: isolated copies; never mutate the player's actual cards."""

import shutil
import sys
import tempfile
import unittest
from copy import deepcopy
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "workshop"))
import agent
import catalog as c


class CatalogTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        shutil.copytree(ROOT / "cards", self.root / "cards")
        self.store = c.Store(self.root)
        self.start = self.store.load()
        self.first = next(r for r in self.start["official"] if r["side"] == "玩家")
        self.sample = {
            "name": "测试样牌",
            "effect": "抽两张",
            "role": "马",
            "cost": 1,
            "type": "辅助",
        }

    def apply(self, op, **args):
        previous = self.store.load()
        data = deepcopy(previous)
        labels = c.mutate(data, dict(op=op, **args))
        self.store.save(previous, data, op, labels)
        self.assertEqual(self.store.load(), data)
        return data

    def test_batch_and_validation(self):
        data = self.apply("新建", rows=[self.sample, {"effect": "待定想法"}], batch="新增灵感")
        a, b = data["submissions"][:2]
        self.assertEqual(a["status"], "待实现")
        self.assertEqual(b["batch"], "新增灵感")
        self.assertEqual(b["pool"], {"将": [0, 0], "马": [0, 1], "炮车": [0, 0]})
        self.assertNotEqual(a["id"], b["id"])
        self.assertEqual(self.start["official"], data["official"])
        for bad in [
            {"effect": "   "},
            dict(self.sample, implemented=True),
            dict(self.sample, cost=-1),
            dict(self.sample, cost=True),
        ]:
            with self.assertRaises(ValueError):
                self.apply("新建", rows=[self.sample, bad])
        self.assertEqual(self.store.load(), data)
        for size in (0, 201):
            with self.assertRaises(ValueError):
                self.apply("新建", rows=[self.sample] * size)

    def test_drafts_only_touch_runtime(self):
        before = {p: p.read_bytes() for p in (self.root / "cards").rglob("*") if p.is_file()}
        data = self.apply("存草稿", rows=[dict(effect="")])
        draft = data["drafts"][0]
        self.assertEqual(data["history"], self.start["history"])
        self.assertTrue(self.store.path("drafts").exists())
        self.assertEqual(before, {p: p.read_bytes() for p in before})
        with self.assertRaises(ValueError):
            self.apply("提交草稿", key=draft["key"], row={"effect": "  "})
        data = self.apply("提交草稿", key=draft["key"], row=self.sample)
        self.assertFalse(data["drafts"])
        self.assertEqual(data["submissions"][0]["id"], draft["id"])
        self.assertEqual(data["history"][0]["action"], "提交草稿")
        with self.assertRaises(ValueError):
            self.apply("删除草稿", key=draft["key"])

    def test_approval_is_not_implementation(self):
        row = c.new_item(self.sample, "试验", source="AI")
        data = deepcopy(self.start)
        data["candidates"].insert(0, row)
        c.mutate(data, {"op": "通过", "keys": [row["key"]]})
        self.assertEqual(row["status"], "待实现")
        self.assertEqual(self.start["official"], data["official"])
        row.update(implemented=True, status="待验收")
        with self.assertRaises(ValueError):
            c.mutate(data, {"op": "通过", "keys": [row["key"]]})
        row.update(proof="已测试")
        c.mutate(data, {"op": "通过", "keys": [row["key"]]})
        self.assertEqual(data["official"][-1]["id"], row["id"])
        self.assertEqual(data["archive"][0]["status"], "已入库")
        c.verify(data)

    def test_handoff_requires_review_before_and_after_development(self):
        data = deepcopy(self.start)
        item = agent.apply(data, dict(op="新增", batch="测试", row=self.sample))
        key = item["key"]
        with self.assertRaises(ValueError):
            agent.apply(data, dict(op="开发中", key=key))
        c.mutate(data, dict(op="通过", keys=[key]))
        agent.apply(data, dict(op="提问", key=key, questions=["是否每回合限一次？"]))
        with self.assertRaises(ValueError):
            agent.apply(data, dict(op="交付", key=key, proof="提前交付"))
        c.mutate(data, dict(op="回答", key=key, answers=["是"]))
        agent.apply(data, dict(op="开发中", key=key))
        with self.assertRaises(ValueError):
            agent.apply(data, dict(op="交付", key=key, proof=""))
        agent.apply(
            data, dict(op="交付", key=key, proof="测试记录", row={"effect": "抽两张，每回合一次"})
        )
        self.assertEqual(item["status"], "待验收")
        self.assertEqual(item["original"]["effect"], self.sample["effect"])
        self.assertEqual(self.start["official"], data["official"])
        c.mutate(data, dict(op="通过", keys=[key]))
        self.assertEqual(data["official"][-1]["effect"], "抽两张，每回合一次")
        c.verify(data)

    def test_questions_and_review_actions(self):
        data = self.apply("新建", rows=[self.sample])
        row = data["submissions"][0]
        key = row["key"]
        data["questions"].append(dict(key=key, ask="使用次数？", answer=""))
        row.update(status="待确认")
        c.mutate(data, dict(op="搁置", keys=[key]))
        c.mutate(data, dict(op="恢复", keys=[key]))
        self.assertEqual(row["status"], "待确认")
        with self.assertRaises(ValueError):
            c.mutate(data, dict(op="回答", key=key, answers=[]))
        row.update(status="待验收", proof="已测试", implemented=True)
        with self.assertRaises(ValueError):
            c.mutate(data, dict(op="通过", keys=[key]))
        row.update(status="待确认")
        c.mutate(data, dict(op="回答", key=key, answers=["每回合一次"]))
        self.assertEqual(row["status"], "待实现")
        self.assertEqual(data["questions"][-1]["answer"], "每回合一次")
        with self.assertRaises(ValueError):
            c.mutate(data, dict(op="退回修改", keys=[key], feedback=" "))
        c.mutate(data, dict(op="退回修改", keys=[key], feedback="减一点费用"))
        self.assertFalse(row["implemented"])
        c.mutate(data, dict(op="否决", keys=[key]))
        self.assertEqual(data["archive"][0]["feedback"], "减一点费用")
        self.assertEqual(data["archive"][0]["status"], "已否决")
        c.verify(data)

    def test_updates_need_review_and_preserve_original(self):
        # A review batch may already cover every official ID. Exercise proposal
        # creation and duplicate rejection on a fresh card in this temp store.
        orig = dict(self.first, id="fixture_update", name="改牌测试样牌")
        data = deepcopy(self.start)
        data["official"].append(orig)
        data["pools"][orig["id"]] = deepcopy(data["pools"][self.first["id"]])
        self.start = self.store.save(self.start, data, "测试准备", [orig["name"]], record=False)
        proposal = dict(id=orig["id"], row=dict(c.fields(orig), cost=7))
        data = self.apply("提案", items=[proposal])
        self.assertEqual(data["official"], self.start["official"])
        req = data["changes"][0]
        self.assertEqual(req["base"], orig)
        with self.assertRaises(ValueError):
            self.apply("提案", items=[proposal])
        changed = deepcopy(data)
        changed["pools"][orig["id"]]["将"] = [98, 99]
        with self.assertRaises(ValueError):
            c.mutate(changed, dict(op="通过", keys=[req["key"]]))
        data = self.apply("通过", keys=[req["key"]])
        self.assertEqual(next(x for x in data["official"] if x["id"] == orig["id"])["cost"], 7)
        proposal["row"]["effect"] = "此处新增了一项机制"
        data = self.apply("提案", items=[proposal], approve=True)
        self.assertFalse(data["changes"][0]["implemented"])
        self.assertEqual(data["changes"][0]["status"], "待实现")
        self.assertEqual(
            next(x for x in data["official"] if x["id"] == orig["id"])["effect"], orig["effect"]
        )

    def test_reject_invalid_pools_and_duplicates(self):
        for mutate in [
            lambda d: d["official"].append(deepcopy(self.first)),
            lambda d: d["pools"].pop(self.first["id"]),
            lambda d: d["pools"][self.first["id"]].pop("马"),
            lambda d: d["pools"][self.first["id"]].update(将=[-1, 0]),
        ]:
            data = deepcopy(self.start)
            mutate(data)
            with self.assertRaises(ValueError):
                self.store.save(self.start, data, "无效", [])
        self.assertEqual(self.store.load(), self.start)

    def test_stale_write_rejected(self):
        new = self.apply("新建", rows=[self.sample])
        other = deepcopy(self.start)
        c.mutate(other, dict(op="存草稿", rows=[self.sample]))
        with self.assertRaises(ValueError):
            self.store.save(self.start, other, "旧版本", [])
        self.assertNotEqual(c.revision(new), c.revision(self.start))
        self.assertEqual(self.store.load(), new)

    def test_resume_after_interrupted_save(self):
        real = c.write

        def fail(path, value):
            if path == self.store.path("history"):
                raise OSError("模拟写入失败")
            real(path, value)

        with patch.object(c, "write", fail), self.assertRaises(OSError):
            self.apply("新建", rows=[self.sample])
        recovered = c.Store(self.root)
        self.assertEqual(recovered.load(), self.start)
        self.assertFalse(recovered.pending.exists())


if __name__ == "__main__":
    unittest.main()
