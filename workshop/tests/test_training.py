"""Training editor bridge. The integration test needs the repository's Godot 4.6.3."""

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "workshop"))
import catalog
import training
import trial_rules


class TrainingTests(unittest.TestCase):
    def setUp(self):
        self.spec = dict(
            role="马", energy=5, lives=2, hand=["sword", "chain_assault"], deck=["advance"]
        )
        self.cards = [
            dict(id=cid, implemented=True, cost=cost)
            for cid, cost in [
                ("sword", 0),
                ("chain_assault", 2),
                ("advance", 1),
                ("decoy_card", 0),
                ("__free_king", 0),
            ]
        ]

    def test_bad_card_or_parameter_rejected(self):
        self.cards.append(dict(id="idea", implemented=False))
        for bad in [
            dict(hand=["other"]),
            dict(hand=["idea"]),
            dict(energy=-1),
            dict(lives=0),
            dict(role="通用"),
            dict(deck=["decoy_card"]),
            dict(hand=["__free_king"]),
            dict(hand=["decoy_card"] * 2),
            dict(hand=["sword"] * 201),
        ]:
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                training._validate({**self.spec, **bad}, self.cards)
        self.cards[0]["cost"] = '0], "abc": ["oops", 1'
        with self.assertRaises(ValueError):
            training._validate(self.spec, self.cards)

    def test_trial_rules(self):
        def enemy(cid, role="通用", **args):
            return dict(id=cid, name="试验", implemented=True, side="敌策", role=role, **args)

        cards = self.cards + [
            enemy("enemy_019"),
            enemy("enemy_021", cap=3),
            enemy("enemy_035", "马"),
            enemy("enemy_038", "炮车"),
            enemy("enemy_012", enabled=False),
            enemy("enemy_009"),
            enemy("enemy_008"),
            enemy("enemy_013"),
        ]
        for bad in [
            dict(rules=["enemy_019"]),
            dict(rules=["enemy_019"], seal="spear"),
            dict(rules=["enemy_021"] * 4),
            dict(rules=["enemy_038"]),
            dict(rules=["enemy_012"]),
            dict(rules=["enemy_009"]),
            dict(rules=["enemy_008"]),
            dict(rules=["enemy_013"]),
            dict(rules=["sword"]),
            dict(hand=["enemy_019"]),
            dict(rules="enemy_021"),
            dict(rules=[[]]),
        ]:
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                training._validate({**self.spec, **bad}, cards)
        rules = ["enemy_021"] * 3 + ["enemy_035", "enemy_019"]
        data, _ = training._validate(dict(self.spec, rules=rules, seal="sword"), cards)
        self.assertTrue(data["fixed_role"])
        self.assertEqual(data["seal"], "sword")
        self.assertEqual(data["rules"], rules)

    def test_approval_is_separate_from_trial(self):
        old = dict(
            id="enemy_011",
            role="通用",
            side="敌策",
            implemented=True,
            name="护驾",
            effect="所有士和象初始生命加 1。",
        )
        proposal = dict(
            old,
            implemented=False,
            status="待审查",
            enabled=True,
            effect=trial_rules.PROTOTYPES["enemy_011"],
        )
        spec = dict(self.spec, rules=["enemy_011"])
        self.assertTrue(trial_rules.prototype(proposal))
        self.assertFalse(trial_rules.prototype(dict(proposal, effect="完全不同的效果")))
        self.assertFalse(trial_rules.prototype(dict(proposal, status="已否决")))
        for cards, bonus in [([old, proposal], 1), ([old, dict(proposal, implemented=True)], 3)]:
            data, _ = training._validate(spec, self.cards + cards)
            self.assertEqual(data["escort_bonus"], bonus)
        guard = dict(
            id="guard",
            cost=1,
            implemented=True,
            side="玩家",
            consume=True,
            effect="下个玩家回合开始前无法移动，抵御3次受击；消耗",
        )
        spec = dict(self.spec, role="将", hand=["guard"])
        data, costs = training._validate(spec, self.cards + [guard])
        self.assertEqual(costs["guard"], 1)
        self.assertTrue(data["stationary_guard"])
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            training._prepare(ROOT, folder, data, costs)
            self.assertIn("抵挡3次受击", (folder / "card_description.gd").read_text("utf8"))
            self.assertIn('"guard": ["固守", 1,', (folder / "main.gd").read_text("utf8"))

    def test_missing_engine(self):
        with patch.object(training, "_engine", return_value=None):
            self.assertFalse(training.info(ROOT)["available"])
            with self.assertRaises(RuntimeError):
                training.launch(ROOT, self.spec, self.cards)

    def test_enemy_schedule_only_exposes_valid_runtime_rounds(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            (root / "game").mkdir()
            path = root / "game/nine_data.gd"
            self.assertEqual(training.nine_schedule(root), {})
            cards = {
                "禁军": {"id": "guards", "kind": "敌策", "stages": [3]},
                "宫卫": {"id": "old", "kind": "敌策", "stages": []},
                "试验": {"id": "invalid", "kind": "敌策", "stages": [9]},
                "剑": {"id": "player", "kind": "战斗牌", "stages": [1]},
            }
            path.write_text("const CARDS = " + json.dumps(cards), encoding="utf8")
            self.assertEqual(training.nine_schedule(root), {"guards": [3], "old": []})

    def test_nine_trial_matches_one_delivered_version(self):
        with tempfile.TemporaryDirectory() as work, patch.object(training, "_run") as launch:
            root = Path(work)
            game = root / "game"
            game.mkdir()
            (game / "nine.tscn").touch()
            old = dict(id="sword", name="剑", effect="旧效果", enabled=True, implemented=True)
            new = dict(old, effect="新效果", status="待验收", key="request_1")
            other = dict(old, id="spear")
            data = dict(official=[old, other], submissions=[], candidates=[], changes=[new])
            signatures = {c["id"]: training._signature(c) for c in (other, new)}
            (game / "nine_data.gd").write_text(
                "const WORKSHOP = " + json.dumps(signatures), encoding="utf8"
            )
            self.assertEqual(
                training.nine_matches(root, data),
                {"official": ["spear"], "pending": ["request_1"]},
            )
            for change in [
                dict(status="搁置"),
                dict(status="已否决"),
                dict(status="待实现"),
                dict(implemented=False),
                dict(enabled=False),
                dict(effect="改过了"),
                dict(detail="改过了"),
                dict(cost=2),
                dict(params={"牌库": "状态牌"}),
            ]:
                with self.subTest(change=change), self.assertRaises(ValueError):
                    training.launch_nine(
                        root, dict(data, changes=[dict(new, **change)]), "sword", "request_1"
                    )
            for args in [("sword",), ("spear", "request_1"), ("sword", "missing"), ("--/bad",)]:
                with self.subTest(args=args), self.assertRaises(ValueError):
                    training.launch_nine(root, data, *args)
            launch.assert_not_called()
            training.launch_nine(root, data)
            self.assertEqual(launch.call_args.args[2], ["res://nine.tscn"])
            training.launch_nine(root, data, "sword", "request_1")
            self.assertEqual(
                launch.call_args.args[2], ["res://nine.tscn", "--", "--nine-card=sword"]
            )
            training.launch_nine(root, data, "spear")
            self.assertEqual(launch.call_args.args[2][-1], "--nine-card=spear")

    def test_nine_approval_keeps_old_editor_playable(self):
        old = dict(
            id="sword", name="剑", side="玩家", effect="旧效果", cost=1, enabled=True, implemented=True
        )
        new = dict(old, effect="新效果", proof="九战已交付", cost=2)
        status = dict(new, id="nine_only", name="状态牌")
        enemy = dict(new, id="nine_enemy", name="新敌策", side="敌策")
        old_pool = catalog.pool_for("将")
        data = dict(
            official=[new, status, enemy],
            pools={c["id"]: {} for c in [new, status, enemy]},
            archive=[dict(new, status="已入库", base=old, basePool=old_pool)],
            changes=[],
            candidates=[],
            submissions=[],
        )
        self.assertEqual(
            training.legacy_items(ROOT, data), [dict(old, previous=True, pool=old_pool)]
        )

    def test_nine_scene_in_disposable_project(self):
        binary = training._engine(ROOT)
        if not binary or not (ROOT / "game/nine.tscn").exists():
            self.skipTest("Requires game/nine.tscn and Godot 4.6.3 standard")
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            with patch.object(trial_rules, "install") as install:
                training._prepare_nine(ROOT, folder)
                install.assert_not_called()
            self.assertIn("YixingWorkshopNine", (folder / "project.godot").read_text("utf8"))
            self.assertEqual((folder / "main.gd").read_bytes(), (ROOT / "game/main.gd").read_bytes())
            cmd = [binary, "--headless", "--path", folder]
            subprocess.run(
                [*cmd, "--import"], cwd=folder, check=True, timeout=100, stdout=subprocess.DEVNULL
            )
            for cid in (None, "chain_assault", "missing_id"):
                args = ["--", "--nine-card=" + cid] if cid else []
                marker = folder / "preview-ready.json"
                marker.unlink(missing_ok=True)
                result = subprocess.run(
                    [*cmd, "--quit-after", "12", "res://nine.tscn", *args],
                    cwd=folder,
                    capture_output=True,
                    encoding="utf-8",
                    timeout=25,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertNotIn("ERROR:", result.stderr)
                error = json.loads(marker.read_text("utf8"))["error"]
                self.assertEqual(bool(error), cid == "missing_id", error)

    def test_editor_and_play(self):
        binary = training._engine(ROOT)
        if not binary or not (ROOT / "game/project.godot").exists():
            self.skipTest("Requires game/ and Godot 4.6.3 standard")
        original = (ROOT / "game/main.gd").read_bytes()
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            data, costs = training._validate(self.spec, self.cards)
            training._prepare(ROOT, folder, data, costs)
            self.assertIn("YixingWorkshopPreview", (folder / "project.godot").read_text("utf8"))
            cmd = [binary, "--headless", "--path", folder]
            subprocess.run(
                [*cmd, "--import"], cwd=folder, check=True, timeout=100, stdout=subprocess.DEVNULL
            )
            subprocess.run(
                [
                    *cmd,
                    "--script",
                    "res://training_entry.gd",
                    "--quit-after",
                    "100",
                    "--",
                    "--smoke-test",
                ],
                cwd=folder,
                check=True,
                timeout=25,
            )
            marker = json.loads((folder / "preview-ready.json").read_text("utf8"))
            self.assertEqual(
                marker,
                {
                    "error": "",
                    "hand": self.spec["hand"],
                    "screen": "training_editor",
                    "costs": {"sword": 0, "chain_assault": 2},
                },
            )
            shutil.copyfile(Path(__file__).with_name("trial_checks.gd"), folder / "trial_checks.gd")
            result = subprocess.run(
                [*cmd, "--script", "res://trial_checks.gd", "--quit-after", "150"],
                cwd=folder,
                capture_output=True,
                encoding="utf-8",
                timeout=40,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertNotIn("ERROR:", result.stderr)
            self.assertRegex(result.stdout, r"WORKSHOP assertions [0-9]+ failed 0")
        self.assertEqual((ROOT / "game/main.gd").read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
