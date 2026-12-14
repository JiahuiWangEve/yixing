extends RefCounted
# Workshop only. Store mutable counters with the battle so undo and reset also restore them.
const R = preload("res://rules.gd")
const RIVER = "c_5a80711959d6"
const HORSES = "c_bb4f35688666"
const NONE = Vector2i(-1, -1)
const STEPS = ["horse", "straight", "grappling_hook", "treasure_transfer", "treasure_king_step"]
const PAWNS = ["p", "q"]
var g
var settings: Dictionary
var last_title = ""
var state: Dictionary:
	get: return g.encounter_state.get("workshop", {})

func _init(owner):
	g = owner
	settings = JSON.parse_string(FileAccess.get_file_as_string("res://workshop.json"))

func has(n: int) -> bool:
	return "enemy_%03d" % n in settings.rules

func check(preset: Dictionary) -> String:
	if settings.fixed_role and preset.player_skill != settings.role:
		return "敌策职业不符，请在工坊切换职业。"
	if preset.has("snapshot"):
		var saved = preset.snapshot.encounter_state.get("workshop", {}).get("rules", [])
		if saved != settings.rules: return "此局面敌策与工坊设置不同。"
	elif has(19) and settings.seal not in preset.hand + preset.deck:
		return "选择的封存牌不在牌组中。"
	if RIVER in settings.rules and not preset.has("snapshot"):
		var available = 9 - int(preset.player.y == 4)
		if has(35) and preset.player.y == 5 and R.occupied(preset.player + Vector2i.UP, preset.enemies) < 0: available -= 1
		for e in preset.enemies:
			if e.kind in PAWNS or e.pos.y == 4: available -= 1
		var required = 2 * int(has(1)) + 3 * int(has(43)) + 2 * int(has(44))
		if available < required: return "河岸空位不足，请减少棋子。"
	return ""

func seal(preset: Dictionary):
	if not has(19): return
	# TrainingGround passes a deep copy. The editor keeps the original deck.
	if settings.seal in preset.hand: preset.hand.erase(settings.seal)
	else: preset.deck.erase(settings.seal)

func vacant(p: Vector2i) -> bool:
	return R.inside(p) and p != g.player and R.occupied(p, g.enemies) < 0

func first_free(cells: Array) -> Vector2i:
	for p in cells:
		if vacant(p): return p
	return NONE

func spawn(kind: String, cells: Array, ticks: int = 3) -> Dictionary:
	var cell = first_free(cells)
	if cell == NONE: return {}
	g.add_enemy(kind, cell, ticks)
	var e = g.enemies.back()
	e.original_spawn = cell
	return e

func post(p: Vector2i, turns: int):
	var e = spawn("stake", [p], 0)
	if not e.is_empty():
		e.ttl = turns
		e.permanent = false

func bank():
	# Reserve the whole row before moving any pawn. A pawn on it keeps its file.
	var pawns = g.enemies.filter(func(e): return e.kind in PAWNS)
	var reserved = [g.player]
	for e in g.enemies:
		if e.kind not in PAWNS or e.pos.y == 4: reserved.append(e.pos)
	for e in pawns:
		if e.pos.y == 4: continue
		var cell = NONE
		for distance in 9:
			for x in [e.pos.x - distance, e.pos.x + distance]:
				var p = Vector2i(x, 4)
				if R.inside(p) and p not in reserved:
					cell = p
					break
			if cell != NONE: break
		if cell == NONE: continue
		reserved.append(cell)
		e.pos = cell
		e.original_spawn = cell
		e.visual = g.cell_pos(cell)

const PALACE = [Vector2i(3,0), Vector2i(5,0), Vector2i(4,1), Vector2i(3,2), Vector2i(5,2)]
const ELEPHANT = [Vector2i(2,0), Vector2i(6,0), Vector2i(4,2), Vector2i(0,2), Vector2i(8,2), Vector2i(2,4), Vector2i(6,4)]

func flank_horses():
	for x in [1, 7]:
		var cells = []
		for file in [x, x - 1, x + 1]:
			for y in [1,0,2]: cells.append(Vector2i(file,y))
		spawn("h", cells)

func flank_rook():
	var cells = []
	for y in 4:
		for x in [0, 8]:
			var p = Vector2i(x, y)
			if vacant(p) and p.x != g.player.x and p.y != g.player.y: cells.append(p)
	spawn("r", cells)

func paired_cannons():
	# Reserve a whole file per pair. Never create an unpaired fallback cannon.
	var used = []
	var rank = 4 if RIVER in settings.rules else 3
	for left in [true, false]:
		for i in [0,2,1,3,4,6,5,7,8]:
			var x = i if left else 8-i
			var screen = Vector2i(x,rank)
			if x in used or not vacant(screen): continue
			var back = first_free([Vector2i(x,0),Vector2i(x,1),Vector2i(x,2)])
			if back == NONE: continue
			spawn("p",[screen],2)
			spawn("c",[back])
			used.append(x)
			break

func reserve_wave():
	if g.turn in [1,3]: state.reserve.append_array(["h","q"])
	for kind in state.reserve.duplicate():
		var cells = []
		var rows = [0,1,2] if kind == "h" else [3,2,1]
		for y in rows:
			for x in [2,6,0,8,4,1,7,3,5]: cells.append(Vector2i(x,y))
		var e = spawn(kind, cells, 3 if kind == "h" else 1)
		if not e.is_empty():
			state.reserve.erase(kind)
			speed(e)

func initial_pieces():
	if has(35): post(g.player + Vector2i.UP, 1)
	if has(1):
		for x in [0, 8]:
			var cells = []
			for i in 9: cells.append(Vector2i(i if x == 0 else 8-i, 4))
			spawn("p", cells, 2)
	if has(43):
		var cells = []
		for x in [0,4,8,2,6,1,7,3,5]: cells.append(Vector2i(x,4))
		for i in 3: spawn("q", cells, 1)
	if has(44): paired_cannons()
	if RIVER in settings.rules: bank()
	if has(3) and g.enemies.filter(func(e): return e.kind == "a").size() < 2:
		spawn("a", PALACE)
	if has(4): spawn("e", ELEPHANT)
	if has(46):
		var advisors = g.enemies.filter(func(e): return e.kind == "a" and e.pos.x in [3,4,5] and e.pos.y <= 2).size()
		var elephants = g.enemies.filter(func(e): return e.kind == "e" and e.pos.y <= 4).size()
		for i in maxi(0, 2-advisors): spawn("a", PALACE)
		for i in maxi(0, 2-elephants): spawn("e", ELEPHANT)
	if has(5): flank_horses()
	if has(6):
		var cells = []
		for e in g.enemies:
			if e.kind in PAWNS:
				for y in mini(3, e.pos.y): cells.append(Vector2i(e.pos.x,y))
		spawn("c", cells)
	if has(7): flank_rook()
	if has(45):
		flank_rook()
		flank_horses()

func speed(e: Dictionary):
	if e.kind in ["stake", "decoy"]: return
	if has(10):
		e.cd = maxi(1, e.cd - 1)
		e.period = maxi(1, e.period - 1)
	if has(15) and e.kind in PAWNS:
		e.cd = maxi(1, e.cd - 1)
		e.ws_period = e.period
		e.period = maxi(1, e.period - 1)
		e.ws_steps = 0

func cavalry():
	if HORSES not in settings.rules: return
	for pawn in g.enemies.duplicate():
		if pawn.kind not in PAWNS or pawn.pos.y < 5 or pawn.get("ws_crossed", false): continue
		pawn.ws_crossed = true
		state.waiting += 1
	var cells = []
	for x in [1,7,2,6,3,5,0,8,4]: cells.append(Vector2i(x,0))
	while state.waiting > 0:
		var e = spawn("h", cells)
		if e.is_empty(): return
		speed(e)
		state.waiting -= 1

func begin():
	g.encounter_state.workshop = {"rules": settings.rules.duplicate(), "waiting": 0, "reserve": [],
		"moves": 0, "extra": 0, "rides": 0, "changes": 0, "frozen": -1, "thaw": 0,
		"ending": false, "life_turn": -1, "shot": -1, "hurt": false}
	if settings.rules.is_empty(): return
	initial_pieces()
	for e in g.enemies:
		var bonus = 0
		if e.kind == "g": bonus = 5 * settings.rules.count("enemy_012")
		if has(11) and e.kind in ["a", "e"]: bonus = int(settings.escort_bonus)
		e.hp += bonus
		e.max_hp += bonus
		speed(e)
	cavalry()
	for n in settings.rules.count("enemy_021"): g.deck.push_front("trial_junk")
	if has(17) and g.hand.size() > hand_limit(): g.phase = "discard"
	g.log_line("敌策 · " + "、".join(settings.titles))

func arrivals():
	if settings.rules.is_empty(): return
	if has(15):
		for e in g.enemies:
			if e.has("ws_steps") and e.get("ws_last", e.pos) != e.pos:
				e.ws_steps += 1
				if e.ws_steps == 3:
					e.period = e.ws_period
					e.cd = e.period
	if has(47): reserve_wave()
	cavalry()

func hit():
	if has(30) and not state.hurt:
		state.hurt = true
		g.clamp_lives_to_limit()

func limit(base: int) -> int:
	return maxi(1, base - int(state.get("hurt", false)))

func damage(amount: int) -> int:
	return maxi(0, amount - int(has(32) and g.active_displacements >= 3))

func immobile() -> bool:
	return settings.stationary_guard and g.shield_charges > 0

func blocks_step(target: Vector2i) -> bool:
	if immobile(): return true
	if has(25) and g.turn <= 3 and g.active_displacements >= 2: return true
	var d = target - g.player
	return has(38) and g.turn <= 2 and g.artillery_mode == "march" and absi(d.x) + absi(d.y) > 1

func blocks(id: String, target: Vector2i) -> bool:
	if state.is_empty(): return false
	if id == "pack" and state.shot == g.turn: return true
	if has(29) and id in ["horse", "straight"] and state.rides >= 2: return true
	var capped = immobile() or (has(25) and g.turn <= 3 and g.active_displacements >= 2) or (has(31) and state.extra >= 3)
	if not capped: return false
	if id in ["advance", "knight_assault"]:
		var i = R.occupied(target, g.enemies)
		if i < 0: return false
		return g.enemies[i].hp <= damage((2 if id == "knight_assault" else 1) + g.treasures.preview_bonus(id))
	return id in STEPS or id in ["airdrop", "retreat_strike"]

func extra_cost(id: String) -> int:
	if state.is_empty(): return 0
	if has(24) and id in STEPS and state.moves == 2: return 1
	if has(40) and id in ["deploy", "pack"] and state.changes == 1: return 1
	return 0

func play(id: String):
	if state.is_empty(): return
	if id in STEPS: state.moves += 1
	if id in ["horse", "straight"]: state.rides += 1
	if id in ["deploy", "pack"]: state.changes += 1
	if has(26) and id == "life" and state.life_turn < 0: state.life_turn = g.turn
	if has(41) and id == "cannon_shot" and g.artillery_mode == "attack" and state.shot < 0:
		state.shot = g.turn

func displaced():
	if has(31) and not g.treasure_battle.get("active_card", "").is_empty(): state.extra += 1

func move_draw() -> bool:
	if has(33) and g.active_displacements > 2:
		g.notice = "疲倦，本次移动不抽牌。"
		return false
	return true

func drawn(id: String, uid: int):
	if has(18) and state.frozen < 0 and id not in STEPS:
		state.frozen = uid
		state.thaw = g.turn + 1

func frozen(i: int) -> bool:
	return has(18) and not state.is_empty() and g.turn < state.thaw and i >= 0 and i < g.hand_ids.size() and state.frozen == g.hand_ids[i]

func denied():
	g.notice = "敌策限制，本次不能使用。"
	g.log_line(g.notice)

func hand_limit() -> int:
	return 5 if has(17) else 6

func ordinary() -> int:
	return g.hand.filter(func(id): return not g.is_generated_card(id)).size()

func must_discard() -> bool:
	if state.get("ending", false): return ordinary() > 4
	return g.hand.size() > hand_limit()

func before_end() -> bool:
	if has(22) and ordinary() > 4:
		g.history.record("discard_to_four")
		g.cancel_gesture()
		state.ending = true
		g.selected = -1
		g.phase = "discard"
		return true
	if has(15):
		for e in g.enemies:
			if e.kind in PAWNS: e.ws_last = e.pos
	return false

func after_discard():
	if state.get("ending", false) and g.phase == "play":
		state.ending = false
		g.end_turn()

func next_turn() -> int:
	if state.is_empty(): return 0
	state.changes = 0
	state.moves = 0
	return int(has(23) and g.turn % 3 == 0) + int(state.life_turn + 1 == g.turn)

func title():
	if settings.rules.is_empty() and not settings.stationary_guard: return
	var parts = ["弈行 · 工坊"]
	if g.screen == "game" and not state.is_empty():
		if immobile(): parts.append("固守 · 余%d次 · 不能主动移动" % g.shield_charges)
		if has(47) and g.turn <= 3: parts.append("第%d轮末增援" % (1 if g.turn == 1 else 3))
		if has(11): parts.append("士象生命 +%d" % int(settings.escort_bonus))
		if has(23) and g.turn % 3 == 2: parts.append("下回合少回 1 气")
		if has(18) and frozen(g.hand_ids.find(state.frozen)): parts.append("缓报 · 第 %d 张下回合可用" % (g.hand_ids.find(state.frozen)+1))
		if state.ending: parts.append("留一手 · 弃至 4 张")
		if has(25) and g.turn <= 3: parts.append("位移 %d/2" % g.active_displacements)
		if has(29): parts.append("马行和车行 %d/2" % state.rides)
		if has(31): parts.append("额外位移 %d/3" % state.extra)
		if has(32) and g.active_displacements >= 3: parts.append("伤害 −1")
		if state.shot == g.turn: parts.append("本回合不能转进")
		if state.waiting: parts.append("待援骑兵 %d" % state.waiting)
	parts.append("、".join(settings.titles))
	var value = "　".join(parts)
	if value != last_title:
		g.get_window().title = value
		last_title = value

func preview(id: String, amount: int) -> int:
	# 回马枪先移动再攻击，进击、马踏联营先结算攻击。
	if id == "retreat_strike" and has(32) and g.active_displacements == 2: return maxi(0, amount-1)
	return damage(amount)
