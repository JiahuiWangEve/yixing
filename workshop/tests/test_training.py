"""Training editor bridge. The integration test needs the repository's Godot 4.6.3."""

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "workshop"))
import training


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

    def test_missing_engine(self):
        with patch.object(training, "_engine", return_value=None):
            self.assertFalse(training.info(ROOT)["available"])
            with self.assertRaises(RuntimeError):
                training.launch(ROOT, self.spec, self.cards)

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
        self.assertEqual((ROOT / "game/main.gd").read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
