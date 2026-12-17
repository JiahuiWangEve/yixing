"""Launch the shipped nine-battle game or legacy editor in a disposable copy."""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import threading
import time
from functools import lru_cache
from pathlib import Path

import trial_rules
from catalog import ACTIVE, Design, fields, parse

ROLES = {"将": "king", "马": "horse", "炮车": "artillery"}
TEMPORARY = {"treasure_king_step", "treasure_transfer", "decoy_card"}
CARD_SECTIONS = (("main.gd", "CARDS"), ("treasure_system.gd", "TEMP_CARDS"))
COST = re.compile(r'^\s*"([a-z0-9_]+)"\s*:\s*\[\s*"[^"]+"\s*,\s*(\d+)', re.MULTILINE)


@lru_cache(maxsize=10)
def _compatible(path: Path, mtime_ns: int) -> bool:
    # Only use the project-pinned standard version. mtime invalidates the probe.
    result = subprocess.run([str(path), "--version"], capture_output=True, timeout=6)
    return result.returncode == 0 and result.stdout.strip().startswith(b"4.6.3.stable.official.")


def _engine(root: Path) -> Path | None:
    candidates = [
        os.environ.get("YIXING_GODOT"),
        root / "bin/godot.exe",
        root / "bin/godot",
        *sorted((root / "bin").glob("Godot_v4.6.3-stable_*.exe")),
        shutil.which("godot"),
        shutil.which("godot4"),
    ]
    for item in candidates:
        try:
            if item:
                path = Path(item).expanduser().resolve()
                if path.is_file() and _compatible(path, path.stat().st_mtime_ns):
                    return path
        except (OSError, subprocess.TimeoutExpired):
            continue
    return None


def info(root: Path) -> dict:
    if not (root / "game/project.godot").is_file():
        return {"available": False, "message": "请在包含 game 目录的工坊副本中使用演武场。"}
    if not _engine(root):
        return {
            "available": False,
            "message": "未检测到 Godot 4.6.3 标准版。请把引擎放到仓库 bin/godot.exe，或设置 YIXING_GODOT 指向可执行文件。",
        }
    return {
        "available": True,
        "message": "Godot 4.6.3 · 演武场使用独立存档。仅预览已实现的效果及基础费用，姿态和宝物仍会改变费用。",
    }


def _signature(c: dict) -> str:
    row = parse(Design, fields(c))
    keys = ("name", "role", "side", "cost", "type", "effect", "detail", "params", "consume")
    raw = json.dumps({k: row[k] for k in keys}, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


def nine_schedule(root: Path) -> dict[str, list[int]]:
    """Read the actual enemy reward rounds, including trial-only entries."""
    try:
        text = (root / "game/nine_data.gd").read_text("utf8")
        match = re.search(r"^const CARDS\s*=\s*(\{[^\n]*\})\s*$", text, re.M)
        cards = json.loads(match[1]) if match else {}
    except (OSError, ValueError):
        return {}
    if not isinstance(cards, dict):
        return {}
    return {
        card["id"]: card["stages"]
        for card in cards.values()
        if isinstance(card, dict)
        and card.get("kind") == "敌策"
        and isinstance(card.get("id"), str)
        and isinstance(card.get("stages"), list)
        and all(type(n) is int and 1 <= n <= 8 for n in card["stages"])
    }


def nine_matches(root: Path, data: dict) -> dict:
    # Only inspect the pinned, data-only constant. Never evaluate project code.
    path = root / "game/nine_data.gd"
    result = {"official": [], "pending": []}
    if not path.is_file() or not (root / "game/nine.tscn").is_file():
        return result
    try:
        match = re.search(r"^const WORKSHOP\s*=\s*(\{[^\n]*\})\s*$", path.read_text("utf8"), re.M)
        signatures = json.loads(match[1]) if match else {}
    except (OSError, ValueError):
        return result
    if not isinstance(signatures, dict):
        return result
    for group in ("official", *ACTIVE):
        for c in data[group]:
            if not c["implemented"] or not c["enabled"]:
                continue
            if group != "official" and c["status"] != "待验收":
                continue
            if signatures.get(c["id"]) == _signature(c):
                if group == "official":
                    result["official"].append(c["id"])
                else:
                    result["pending"].append(c["key"])
    return result


def legacy_items(root: Path, data: dict) -> list[dict]:
    # The old board editor can only instantiate IDs in its own dictionaries.
    players = set()
    for file, section in CARD_SECTIONS:
        path = root / "game" / file
        if path.is_file():
            source = path.read_text("utf8").partition("const " + section + " = {")[2]
            players.update(k for k, _ in COST.findall(source.partition("\n}")[0]))
    cards = []
    for c in data["official"]:
        if not c["enabled"]:
            continue
        cid, pool = c["id"], data["pools"][c["id"]]
        if cid not in (trial_rules.RULES if c["side"] == "敌策" else players):
            continue
        # A nine-battle replacement can share an ID with an older, different
        # effect. Recover its legacy version for custom boards and starter decks.
        previous = False
        if "九战" in c.get("proof", ""):
            prior = next(
                (
                    r for r in data["archive"]
                    if r["id"] == cid and r["status"] == "已入库" and r.get("base")
                    and "九战" not in r["base"].get("proof", "")
                ),
                None,
            )
            if prior:
                c, pool = prior["base"], prior["basePool"]
                previous = True
            elif c.get("effect") != trial_rules.PROTOTYPES.get(cid):
                continue
        cards.append(dict(c, pool=pool, previous=previous))
    for group in ACTIVE:
        for c in data[group]:
            if not c["enabled"] or not c["implemented"] or c["status"] != "待验收":
                continue
            if c["side"] == "敌策":
                if c["id"] in trial_rules.RULES and (
                    c.get("effect") == trial_rules.PROTOTYPES.get(c["id"])
                    or "九战" not in c.get("proof", "")
                ):
                    cards.append(c)
            elif c["id"] in players and "九战" not in c.get("proof", ""):
                cards.append(c)
    return cards


def _validate(preset: dict, cards: list[dict]) -> tuple[dict, dict]:
    role = preset.get("role")
    if role not in tuple(ROLES):
        raise ValueError("请选择将、马或炮车。")
    data = {"role": ROLES[role]}
    for field in ("energy", "lives"):
        value = preset.get(field)
        if type(value) is not int or not (int(field == "lives") <= value <= 999):
            raise ValueError("命数须为 1–999，气须为 0–999。")
        data[field] = value
    available = {
        c["id"]: c for c in cards if c.get("implemented") is True and c.get("side") != "敌策"
    }
    costs = {}
    for key in ("hand", "deck"):
        pile = preset.get(key, [])
        if not isinstance(pile, list) or len(pile) > 200:
            raise ValueError("手牌和牌堆分别最多 200 张。")
        for cid in pile:
            if not isinstance(cid, str) or cid not in available:
                raise ValueError("预设中有未实现或未知的卡牌，请先从列表移除。")
            if cid.startswith("__free_"):
                raise ValueError("免费步由演武场每回合自动发放，不用加入预设。")
            if cid in TEMPORARY and key == "deck":
                raise ValueError("临时牌只能加入手牌。")
            cost = available[cid].get("cost")
            if cost is not None:
                if type(cost) is not int or not 0 <= cost <= 999:
                    raise ValueError("基础费用须为 0–999 的整数。")
                costs[cid] = cost
        data[key] = pile
    if data["hand"].count("decoy_card") > 1:
        raise ValueError("手牌中最多一张草木皆兵。")
    data["stationary_guard"] = trial_rules.guard_variant(available.get("guard", {}))
    trial_rules.validate(preset, cards, data)
    return data, costs


def _copy_project(root: Path, temp: Path, user_dir: str):
    # No imported cache, previous editor settings or user scripts outside the project.
    shutil.copytree(
        root / "game",
        temp,
        dirs_exist_ok=True,
        ignore=shutil.ignore_patterns(".godot", ".git", "*.tmp", "*.pck", "override.cfg"),
    )
    config = temp / "project.godot"
    text = config.read_text("utf-8")
    if "[application]" not in text:
        raise RuntimeError("缺少游戏配置，无法隔离演武场存档。")
    text = re.sub(
        r"^config/(?:use_custom_user_dir|custom_user_dir_name|name)=.*$",
        "",
        text,
        flags=re.MULTILINE,
    )
    config.write_text(
        text.replace(
            "[application]",
            '[application]\nconfig/name="Yixing Workshop"\n'
            f'config/use_custom_user_dir=true\nconfig/custom_user_dir_name="{user_dir}"',
        ),
        encoding="utf-8",
    )


def _prepare(root: Path, temp: Path, data: dict, costs: dict):
    _copy_project(root, temp, "YixingWorkshopPreview")
    # Change only a numeric literal in the scratch copy. Never insert user text into scripts.
    found = set()

    def patch(m):
        cid = m.group(1)
        if cid not in costs:
            return m[0]
        found.add(cid)
        return m[0][: m.start(2) - m.start()] + str(costs[cid])

    for file, section in CARD_SECTIONS:
        path = temp / file
        src = path.read_text("utf-8")
        head, sep, body = src.partition("const " + section + " = {")
        block, end, tail = body.partition("\n}")
        if sep and end:
            path.write_text(head + sep + COST.sub(patch, block) + end + tail, encoding="utf-8")
    if set(costs) - found:
        raise ValueError("本地 game 版本尚未包含所选卡牌或其费用格式已更改，请先同步对应实现。")
    trial_rules.install(temp, data.get("stationary_guard", False))
    shutil.copyfile(Path(__file__).with_name("training_entry.gd"), temp / "training_entry.gd")
    (temp / "workshop.json").write_text(json.dumps(data), encoding="utf-8")


def _cleanup(process, temp):
    process.wait()
    shutil.rmtree(temp, ignore_errors=True)


def _prepare_nine(root: Path, temp: Path):
    _copy_project(root, temp, "YixingWorkshopNine")
    # Autoload the probe in the temporary project only. Nine uses its own
    # compiled card set, so none of the v0.16 training patches are applied.
    shutil.copyfile(Path(__file__).with_name("nine_ready.gd"), temp / "nine_ready.gd")
    config = temp / "project.godot"
    src = config.read_text("utf8")
    if "[autoload]" not in src:
        src += "\n[autoload]\n"
    config.write_text(
        src.replace("[autoload]", '[autoload]\nWorkshopNineReady="*res://nine_ready.gd"', 1),
        encoding="utf8",
    )


def launch_nine(root: Path, data: dict, cid=None, key=None) -> dict:
    valid = nine_matches(root, data)
    if cid is not None or key is not None:
        if not isinstance(cid, str) or not re.fullmatch(r"[a-zA-Z0-9_-]{1,80}", cid):
            raise ValueError("无效的试牌编号。")
        if key is not None:
            allowed = key in valid["pending"] and any(
                c["key"] == key and c["id"] == cid for group in ACTIVE for c in data[group]
            )
        else:
            allowed = cid in valid["official"]
        if not allowed:
            raise ValueError("此版卡牌与九战试玩不符，请检查验收状态或获取更新。")
    if not valid["pending"] and not valid["official"]:
        raise ValueError("未找到配套的九战试玩版本，请获取更新后重新启动工坊。")
    args = ["res://nine.tscn"]
    if cid:
        args.extend(["--", "--nine-card=" + cid])
    return _run(root, _prepare_nine, args, "已打开独立的九战试玩。")


def launch(root: Path, preset: dict, cards: list[dict]) -> dict:
    data, costs = _validate(preset, cards)
    return _run(
        root,
        lambda r, t: _prepare(r, t, data, costs),
        ["--script", "res://training_entry.gd"],
        "已打开独立演武场，可调整棋子、宝物与牌序后开始试演。",
    )


def _run(root: Path, prepare, args: list[str], message: str) -> dict:
    engine = _engine(root)
    if not engine:
        raise RuntimeError(info(root)["message"])
    temp = Path(tempfile.mkdtemp(prefix="yixing-preview-"))
    process = None
    opened = False
    try:
        prepare(root, temp)
        cmd = [str(engine), "--path", str(temp)]
        subprocess.run(
            [*cmd, "--headless", "--import"],
            cwd=temp,
            timeout=90,
            check=True,
            stdout=subprocess.DEVNULL,
        )
        process = subprocess.Popen([*cmd, *args], cwd=temp)
        # Wait for the Godot editor logic, not just for a successful process spawn.
        deadline = time.monotonic() + 30
        ready = temp / "preview-ready.json"
        while time.monotonic() < deadline and process.poll() is None:
            if ready.exists() and ready.stat().st_size:
                reply = json.loads(ready.read_text("utf-8"))
                if reply.get("error"):
                    raise ValueError(reply["error"])
                opened = True
                return {"message": message}
            time.sleep(0.1)
        raise RuntimeError("游戏窗口未就绪，请在工坊启动窗口查看引擎日志。")
    except (OSError, subprocess.SubprocessError) as exc:
        raise RuntimeError("无法准备游戏，请检查游戏资源和 Godot 4.6.3。") from exc
    finally:
        if process is None:
            shutil.rmtree(temp, ignore_errors=True)
        else:
            if not opened and process.poll() is None:
                process.terminate()
            threading.Thread(target=_cleanup, args=(process, temp), daemon=True).start()
