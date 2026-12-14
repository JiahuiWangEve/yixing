"""Install fixed hooks only in the disposable v0.16.0 training project."""

import shutil
from pathlib import Path

RIVER = "c_5a80711959d6"
HORSES = "c_bb4f35688666"
RULES = {
    f"enemy_{n:03}"
    for n in (
        1,
        3,
        4,
        5,
        6,
        7,
        10,
        11,
        12,
        15,
        17,
        18,
        19,
        20,
        21,
        22,
        23,
        24,
        25,
        26,
        29,
        30,
        31,
        32,
        33,
        35,
        38,
        39,
        40,
        41,
    )
} | {RIVER, HORSES}


# Only let a proposal run an explicitly matched prototype. It is never sampled
# in ordinary enemy draws before review. No executable code comes from form data.
PROTOTYPES = {
    "enemy_011": "所有士和象初始生命加 3。",
    "enemy_043": "开局在敌方河岸增派 3 枚急行卒，每轮都能移动。",
    "enemy_044": "开局增加 2 门后排炮，各配 1 枚同列的卒作为炮架。",
    "enemy_045": "开局增加 1 辆边车和 2 匹两命马。边车起手不与玩家同行或同列。",
    "enemy_046": "开局将九宫内的士和敌方半场的象各补足到 2 枚。已有的棋子保留。",
    "enemy_047": "第 1、3 个敌方回合结束时，各增援 1 匹两命马和 1 枚急行卒。",
}
RULES.update(PROTOTYPES)


def prototype(c):
    return (
        c.get("side") == "敌策"
        and c.get("enabled")
        and c.get("status") in ("待审查", "待实现")
        and c.get("id") in PROTOTYPES
        and c.get("effect") == PROTOTYPES[c["id"]]
    )


def guard_variant(c):
    return (
        c.get("id") == "guard"
        and c.get("side") == "玩家"
        and c.get("consume") is True
        and c.get("effect") == "下个玩家回合开始前无法移动，抵御3次受击；消耗"
    )


def validate(preset, cards, data):
    rules = preset.get("rules", [])
    if not isinstance(rules, list) or len(rules) > 100:
        raise ValueError("敌策列表无效")
    choices = {c["id"]: c for c in cards if c.get("side") == "敌策" and c.get("implemented")}
    for cid in rules:
        if not isinstance(cid, str) or cid not in RULES or cid not in choices:
            raise ValueError("没有这项敌策的试演实现，请刷新工坊。")
        c = choices[cid]
        if c["role"] not in ("通用", preset["role"]) or not c.get("enabled", True):
            raise ValueError("敌策已停用或职业不符")
        if rules.count(cid) > c.get("cap", 1):
            raise ValueError("敌策超过叠加上限")
    escort = choices.get("enemy_011", {})
    data["escort_bonus"] = 3 if escort.get("effect") == PROTOTYPES["enemy_011"] else 1
    data["rules"] = rules
    data["titles"] = [choices[c]["name"] for c in rules]
    data["fixed_role"] = any(choices[c]["role"] != "通用" for c in rules)
    if "enemy_019" in rules:
        seal = preset.get("seal")
        if seal not in data["hand"] + data["deck"] or seal in (
            "decoy_card",
            "treasure_transfer",
            "treasure_king_step",
        ):
            raise ValueError("缺页需要选择一张起手或牌堆中的普通牌。")
        data["seal"] = seal


def install(temp: Path, stationary_guard=False):
    shutil.copyfile(Path(__file__).with_name("enemy_rules.gd"), temp / "enemy_rules.gd")

    def adapt(file, changes):
        path = temp / file
        src = path.read_text("utf-8")
        for old, new in changes:
            if src.count(old) != 1:
                raise ValueError(f"本地 {file} 与工坊演武版本不一致，请同步后重试。")
            src = src.replace(old, new)
        path.write_text(src, encoding="utf-8")

    if stationary_guard:
        adapt(
            "main.gd",
            [
                ("抵挡下次受击，至下个玩家回合开始；消耗", "本回合不能主动移动，抵挡3次受击；消耗"),
                (
                    "下个玩家回合开始前抵挡1次实际受击",
                    "下个玩家回合开始前不能主动移动，抵挡3次实际受击",
                ),
                ("重复使用只刷新1次。", "重复使用刷新至3次，不叠加。"),
            ],
        )
        adapt(
            "card_description.gd",
            [
                ("抵挡下次受击1次", "不可移动，抵挡3次受击"),
                ("抵挡下次受击，不掉命", "本回合不能主动移动。抵挡3次受击，不掉命"),
                ("重复使用只刷新1次。", "重复使用刷新至3次，不叠加。"),
            ],
        )
    adapt(
        "training_ground.gd",
        [
            (
                "var error = validate_preset(state)\n\tif error.is_empty() and not state.has",
                "var error = validate_preset(state)\n\tif error.is_empty(): error = game.trial.check(state)\n\tif error.is_empty() and not state.has",
            ),
        ],
    )
    adapt(
        "training_session.gd",
        [
            (
                "game.hand = preset.hand.duplicate()",
                "game.trial.seal(preset)\n\t\tgame.hand = preset.hand.duplicate()",
            ),
            (
                "game.board_info.begin_battle();game.plan_intents()",
                "game.trial.begin()\n\t\tgame.board_info.begin_battle();game.plan_intents()",
            ),
        ],
    )
    adapt(
        "main.gd",
        [
            (
                "var encounter_state: Dictionary = {}",
                'var encounter_state: Dictionary = {}\nvar trial = preload("res://enemy_rules.gd").new(self)',
            ),
            (
                "const CARDS = {",
                'const CARDS = {\n\t"trial_junk": ["杂物", 0, "移除此牌，不抽牌", "负"],',
            ),
            ("const UNTARGETED = [", 'const UNTARGETED = ["trial_junk", '),
            ("const CONSUMABLES = [", 'const CONSUMABLES = ["trial_junk", '),
            ('"fatigue": return true', '"fatigue", "trial_junk": return true'),
            ('"horse": ["踏马",', '"horse": ["马行",'),
            ('"straight": ["疾行",', '"straight": ["车行",'),
            (
                "else PROFILES.life_limit(player_skill)",
                "else trial.limit(PROFILES.life_limit(player_skill))",
            ),
            (
                "amount += treasures.damage_bonus()",
                "amount = trial.damage(amount + treasures.damage_bonus())",
            ),
            (
                "lose_lives(1)\n\t\t\tif rescue_on_impact",
                "lose_lives(1)\n\t\t\ttrial.hit()\n\t\t\tif rescue_on_impact",
            ),
            (
                "func basic_legal(p: Vector2i) -> bool:",
                "func basic_legal(p: Vector2i) -> bool:\n\tif trial.blocks_step(p): return false",
            ),
            (
                "func card_legal(id: String, p: Vector2i) -> bool:",
                "func card_legal(id: String, p: Vector2i) -> bool:\n\tif trial.blocks(id, p): return false",
            ),
            (
                'var cost = 1 if id == "cannon_shot" and artillery_mode == "attack" else int(CARDS[id][1])',
                'var cost = (1 if id == "cannon_shot" and artillery_mode == "attack" else int(CARDS[id][1])) + trial.extra_cost(id)',
            ),
            (
                "if energy < card_cost(id): return false",
                "if trial.frozen(index) or energy < card_cost(id): return false",
            ),
            (
                'if id == "grappling_hook":\n\t\tif not grapple_targets.committing',
                'if trial.frozen(i) or trial.blocks(id, p): trial.denied();return\n\tif id == "grappling_hook":\n\t\tif not grapple_targets.committing',
            ),
            ("treasures.begin_card(id)", "trial.play(id)\n\ttreasures.begin_card(id)"),
            ("active_displacements += 1", "active_displacements += 1\n\t\ttrial.displaced()"),
            ('抽1张牌。";draw_card()', '抽1张牌。"\n\tif trial.move_draw(): draw_card()'),
            (
                "card_move_used = true;draw_card()",
                "card_move_used = true\n\t\t\tif trial.move_draw(): draw_card()",
            ),
            (
                'hand_ids.append(next_card_uid);next_card_uid += 1\n\tif id == "fatigue"',
                'hand_ids.append(next_card_uid);next_card_uid += 1\n\ttrial.drawn(id, hand_ids.back())\n\tif id == "fatigue"',
            ),
            ("if hand.size() > 6: phase", "if hand.size() > trial.hand_limit(): phase"),
            (
                'phase = "discard" if hand.size() > 6 else "play"',
                'phase = "discard" if trial.must_discard() else "play"',
            ),
            (
                'tutorial_after("discard", {"index": index})',
                'tutorial_after("discard", {"index": index})\n\ttrial.after_discard()',
            ),
            (
                'history.record("end_turn");cancel_gesture()',
                'if trial.before_end(): return\n\thistory.record("end_turn");cancel_gesture()',
            ),
            ("turn += 1;history.trim()", "trial.arrivals()\n\tturn += 1;history.trim()"),
            (
                '- hand.count("fatigue"))\n\tbasic_used',
                '- hand.count("fatigue") - trial.next_turn())\n\tbasic_used',
            ),
            (
                "shield_charges = 1\n",
                "shield_charges = 3 if trial.settings.stationary_guard else 1\n",
            ),
            (
                "shield_charges = 0;blocked_attackers.append(e)",
                "shield_charges -= 1;blocked_attackers.append(e)",
            ),
            ("func _process(delta):", "func _process(delta):\n\ttrial.title()"),
        ],
    )
    adapt(
        "treasure_system.gd",
        [("game.hand.size() > 6", "game.hand.size() > game.trial.hand_limit()")],
    )
    adapt(
        "tactics.gd",
        [
            (
                'else: game.enemies.back()["ttl"] = 3',
                'else: game.enemies.back()["ttl"] = 2 if game.trial.has(39) else 3',
            )
        ],
    )
    adapt(
        "tactics.gd",
        [("victim.pos = destination", "victim.pos = destination\n\t\t\t\t\tgame.trial.cavalry()")],
    )
    adapt(
        "board_info.gd",
        [
            (
                'if id != "pierce": amount += game.treasures.preview_bonus(id)',
                'if id != "pierce": amount = game.trial.preview(id, amount + game.treasures.preview_bonus(id))',
            )
        ],
    )
    adapt(
        "card_description.gd",
        [
            (
                "return int(game.treasures.preview_bonus(id)) if battle else 0",
                "return game.trial.preview(id, 1 + game.treasures.preview_bonus(id)) - 1 if battle else 0",
            )
        ],
    )
    adapt(
        "tactics.gd",
        [
            (
                "var killed = int(board[i].get",
                "damage = game.trial.preview(id, damage)\n\tvar killed = int(board[i].get",
            )
        ],
    )
