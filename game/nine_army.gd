extends RefCounted
## 九战的敌方行动与援军。敌策只改变布阵、生命与行动时机，吃子统一走 ChessRules。
const R = preload("res://rules.gd")
const AI = preload("res://enemy_ai.gd")
const Formation = preload("res://nine_formation.gd")
const NONE = Vector2i(-1, -1)
const PAWNS = ["p", "q"]
const UNIT = {"p":"卒", "q":"急行卒", "g":"将", "h":"马", "a":"士", "e":"象", "r":"车", "c":"炮"}
const HEALTH = {"p":1, "q":1, "g":Formation.GENERAL_HP, "h":2, "a":1, "e":3, "r":1, "c":1}
var g
# Animation-only report of the last enemy phase. Never replayed by forecast().
var impacts: Array = []

func title(stage: int) -> String:
	if stage == 9: return "最终首领战"
	return "首领战" if stage in [3, 6] else "遭遇战"

func general_hp(stage: int, edicts: Array) -> int:
	if "铜墙铁壁" in edicts:
		return Formation.opening_hp(stage, edicts, Formation.new().build(stage, edicts))
	return Formation.general_hp(stage, edicts)

func eligible(name: String) -> bool:
	if not g.cards.has(name) or g.cards[name].kind != "敌策": return false
	return Formation.eligible(g.stage + 1, g.edicts, name)

func _health(kind: String, base: int) -> int:
	# Printed unit health is evaluated before any other bonus. A heavy rook
	# never qualifies as a 1-HP veteran, even though a regular rook does.
	var hp = base
	if kind == "g":
		return Formation.general_hp(g.stage, g.edicts) + base - HEALTH.g
	if base == 1 and g.has("久经沙场"): hp += 2
	match kind:
		"a": hp += 3 * g.count("护驾") + 3 * g.count("忠烈") + g.count("禁军")
		"e": hp += 3 * g.count("护驾") + 2 * g.count("中军厚阵") + g.count("象阵")
		"p", "q": hp += g.count("披甲")
		"h": hp += 2 * (g.count("精骑") + g.count("中军厚阵"))
		"r": hp += 2 * (g.count("重装") + g.count("战车护卫"))
		"c": hp += 2 * g.count("重装")
	return hp + g.count("百战之师")

func _period(kind: String) -> int:
	var value = {"q":1, "p":2}.get(kind, 3) - g.count("催阵")
	if kind == "h" and g.has("快马"): value -= 1
	if kind != "g" and g.b.army.get("march", false): value -= 1
	return maxi(1, value)

func _interval(e: Dictionary) -> int:
	if e.kind in PAWNS and g.has("冲锋") and e.get("steps", 0) < 3:
		return maxi(1, e.period - 1)
	return e.period

func _add(kind: String, p: Vector2i, base: int = 0, source: String = "试演预设") -> Dictionary:
	if base <= 0: base = HEALTH[kind]
	var hp = _health(kind, base)
	var e = {"kind":kind, "source":source, "uid":g.next_uid, "pos":p, "hp":hp, "max_hp":hp,
		"base_hp":base, "stun":0, "period":_period(kind), "steps":0}
	e.cd = _interval(e)
	if g.has("兵贵神速") and (kind in PAWNS or kind == "h") and e.cd > 1:
		e.cd -= 1
		e.fast_start = true
	g.enemies.append(e)
	g.next_uid += 1
	return e

func stake(p: Vector2i):
	if not R.inside(p) or p == g.player or R.occupied(p, g.enemies) >= 0: return
	g.enemies.append({"uid":g.next_uid, "kind":"stake", "pos":p, "hp":1, "max_hp":1,
		"cd":0, "period":0, "stun":0, "ttl":3})
	g.next_uid += 1

func setup():
	impacts.clear()
	g.enemies = []
	g.next_uid = 1
	g.b.kills = 0
	g.b.army = {"half":false, "relief":false, "alone":false, "pending":[]}
	var formation = Formation.new().build(g.stage, g.edicts)
	assert(not formation.is_empty(), "九战无法布阵")
	for spec in formation:
		_add(spec.kind, spec.pos, spec.base, spec.source)
	for e in g.enemies.duplicate(): crossing(e)
	if g.has("铜墙铁壁"):
		for e in g.enemies:
			if not g.fx.guards(e).is_empty():
				e.hp += 2
				e.max_hp += 2
				e.bronze = true

func _advance(kinds: Array, amount: int = 1):
	for other in g.enemies:
		if other.kind in kinds: other.cd = maxi(1, other.cd - amount)

# Resolve crossings after all moves, so an earlier piece cannot grant a
# second move to a later one. Crossing belongs to a UID, not to the square.
func crossing(e: Dictionary, origin: Vector2i = NONE):
	if e.pos.y < 5: return
	if e.kind == "h" and g.has("骑踏先锋") and not e.get("crossed", false):
		e.crossed = true
		if origin == NONE: origin = Vector2i(e.pos.x, 4)
		_queue("骑踏先锋", "q", g.turn, 0, false, origin)
		_arrive("骑踏先锋")
	if e.kind not in PAWNS: return
	if not e.get("crossed", false):
		e.crossed = true
		if g.has("老卒"):
			e.max_hp += 2
			e.hp += 2
		if g.has("轻骑渡河"): _advance(["h"])
		if g.has("炮火掩护"): _advance(["c"])
		if g.has("骑兵增援"):
			_queue("骑兵增援", "h", g.turn)
			_arrive("骑兵增援")
	if e.pos.y == 9 and g.has("升骑") and e in g.enemies:
		# Promotion replaces the pawn without firing kill or loss effects.
		# The horse re-enters with its own buffs and no pawn-only statuses.
		g.enemies.erase(e)
		_queue("升骑", "h", g.turn, 0, false, Vector2i(e.pos.x, 4))
		_arrive("升骑")

func _losses(dead: Array):
	var state = g.b.army
	for e in dead:
		if e.kind in PAWNS and g.has("败军重整"):
			state.lost_pawns = state.get("lost_pawns", 0) + 1
			if state.lost_pawns % 3 == 0: _queue("败军重整", "h", g.turn)
		if e.kind == "h":
			if g.has("步骑协同"): _advance(PAWNS)
			if g.has("骑炮协同") and state.get("lost_horses", 0) < 2:
				state.lost_horses = state.get("lost_horses", 0) + 1
				_queue("骑炮协同", "c", g.turn)
		if e.kind in ["a","e"] and g.has("补防"): _queue("补防", "h", g.turn)
		if g.has("禁军出动") and not state.get("palace", false) and e.pos.x in [3,4,5] and e.pos.y <= 2:
			state.palace = true
			for side in [1,-1]: _queue("禁军出动", "h", g.turn, side)

func after_damage(dead: Array = [], general_hit: bool = false, guard_losses: int = 0):
	var general = {}
	var alone = true
	for e in g.enemies:
		if R.is_object(e) or e.hp <= 0: continue
		if e.kind == "g": general = e
		else: alone = false
	if general.is_empty(): return
	var state = g.b.army
	_losses(dead)
	if general_hit and g.has("军令如山") and not state.get("command", false):
		state.command = true
		for e in g.enemies:
			if e.kind != "g" and not R.is_object(e): e.cd = 1
		g.log_line("军令如山，余部移动倒计时归1。")
	# Check the damage threshold before reacting to slain guards. Simultaneous
	# casualties may heal a living general but cannot revive a dead one.
	if not state.half and 2 * general.hp <= general.max_hp:
		state.half = true
		if g.has("背城一战"):
			for e in g.enemies:
				if e.kind != "g" and not R.is_object(e): e.cd = maxi(1, e.cd - 1)
			g.log_line("背城一战，余部下次移动提前一轮。")
		if g.has("勤王"):
			for side in [1, -1]: _queue("勤王", "h", g.turn + 1, side)
			g.log_line("勤王，两翼援马下轮末入场。")
		if g.has("殊死一搏"):
			_queue("殊死一搏", "r", g.turn, 1)
			_queue("殊死一搏", "c", g.turn, -1)
	if g.has("困兽") and guard_losses > 0:
		var gained = mini(2 * guard_losses, general.max_hp - general.hp)
		general.hp += gained
		g.log_line("困兽，敌将回复%d命。" % gained)
	if g.has("接应") and not state.relief and g.b.kills >= 3:
		state.relief = true
		for side in [1, -1]: _queue("接应", "c", g.turn + 1, side)
		g.log_line("接应，下轮末后排增援两炮。")
	if g.has("孤城") and not state.alone and alone:
		state.alone = true
		var amount = mini(3, general.max_hp - general.hp)
		general.hp += amount
		g.log_line("孤城，敌将回复%d命。" % amount)

# Arrival markers are commitments. Timed waves can be blocked independently.
# A queued piece without a confirmed cell is retained, never replaced by a count.
func spawns() -> Array:
	var out = []
	for order in g.b.get("army", {}).get("pending", []):
		if order.pos != NONE: out.append(order.pos)
	return out

func _cell(order: Dictionary) -> Vector2i:
	var rows = [0, 1, 2, 3, 4]
	var files = [1, 7, 2, 6, 0, 8, 3, 5, 4]
	if order.side != 0:
		files = [0, 1, 2, 3] if order.kind == "r" else [1, 2, 0, 3]
		if order.side < 0: files = files.map(func(x): return 8 - x)
	match order.source:
		"骑兵增援": rows = [0]
		"升骑", "败军重整": rows = [4]
		"援兵不断":
			if order.kind == "p": rows = [3, 4, 2, 1, 0]
		"后军": rows = [0, 1, 2] if order.kind == "h" else [3, 4, 2, 1, 0]
		"驿马": rows = [3, 4, 2, 1, 0]
		"接应":
			rows = [0, 1, 2]
			if order.has("file"): files = [order.file]
	var reserved = spawns()
	var nearest = NONE
	var distance = INF
	for y in rows:
		for x in files:
			var p = Vector2i(x, y)
			if p == g.player or p in reserved or R.occupied(p, g.enemies) >= 0: continue
			if not order.has("anchor") or order.anchor == p: return p
			var d = p.distance_squared_to(order.anchor)
			if d < distance:
				distance = d
				nearest = p
	return nearest

func _queue(source: String, kind: String, due: int, side: int = 0, blockable: bool = false, anchor: Vector2i = NONE):
	var order = {"source":source, "kind":kind, "due":due, "side":side, "blockable":blockable}
	if anchor != NONE: order.anchor = anchor
	order.pos = _cell(order)
	if source == "接应" and order.pos != NONE: order.file = order.pos.x
	if order.pos != NONE or not blockable:
		g.b.army.pending.append(order)

func _arrive(only: String = ""):
	var pending = g.b.army.pending
	for order in pending.duplicate():
		if order.due > g.turn or (not only.is_empty() and order.source != only): continue
		var p = order.pos
		if p == NONE or p == g.player or R.occupied(p, g.enemies) >= 0:
			if order.blockable:
				pending.erase(order)
				g.log_line("%s入场格被占，取消一路。" % order.source)
				continue
			# Unblockable waves keep their promised file or flank. If all legal
			# squares are full, retain this order for the next enemy phase.
			p = _cell(order)
			if p == NONE: continue
		pending.erase(order)
		_add(order.kind, p, 0, order.source)
		g.log_line("%s增援一%s。" % [order.source, UNIT[order.kind]])

func _events():
	if g.has("随军医官") and g.turn in [5, 10]:
		var amount = 0
		for e in g.enemies:
			if R.is_object(e) or e.kind == "g" or e.hp <= 0: continue
			var heal = mini(2, e.max_hp - e.hp)
			e.hp += heal
			amount += heal
		g.log_line("随军医官，敌军共回复%d命。" % amount)
	if g.has("后军") and g.turn in [1, 3]:
		for kind in ["h", "q"]: _queue("后军", kind, g.turn)
	_arrive()
	for e in g.enemies.duplicate():
		if e.kind == "stake":
			e.ttl -= 1
			if e.ttl <= 0: g.enemies.erase(e)
		elif e.stun > 0: e.stun -= 1
	if g.has("全军出击") and g.turn >= 2 and not g.b.army.get("march", false):
		g.b.army.march = true
		for e in g.enemies:
			if e.kind == "g" or R.is_object(e): continue
			e.period = _period(e.kind)
			e.cd = mini(e.cd, _interval(e))
		g.log_line("全军出击，余部移动间隔减1。")
	if g.has("援兵不断") and g.turn in [1,3,5]:
		_queue("援兵不断", {1:"p",3:"h",5:"r"}[g.turn], g.turn + 1)
	if g.has("驿马") and g.turn == 3:
		_queue("驿马", "h", g.turn + 1, 0, true)
	if g.has("援军将至") and g.turn == 5:
		_queue("援军将至", "r", 6, 1, true)
		for side in [1, -1]: _queue("援军将至", "h", 6, side, true)

func warnings() -> Array:
	var out = []
	if not g.b.has("army"): return out
	var state = g.b.army
	var arrivals = {}
	for order in state.pending:
		var when = "候场" if order.due < g.turn else "第%d轮末" % order.due
		var key = "%s·%s%s" % [order.source, when, "可堵" if order.blockable else ""]
		arrivals[key] = arrivals.get(key, "") + UNIT[order.kind]
	for key in arrivals: out.append("%s %s" % [key, arrivals[key]])
	if g.has("随军医官") and g.turn <= 10:
		out.append("医官·第%s轮末非将各回2命" % ("5/10" if g.turn <= 5 else "10"))
	if g.has("后军") and g.turn <= 3: out.append("后军·第%s轮末马卒" % ("1/3" if g.turn == 1 else "3"))
	if g.has("驿马") and g.turn < 4: out.append("驿马·第4轮末可堵")
	if g.has("援兵不断") and g.turn in [1,3,5]:
		out.append("援兵不断·第%d轮末增援一%s" % [g.turn + 1, {1:"卒",3:"马",5:"车"}[g.turn]])
	if g.has("全军出击") and not state.get("march", false): out.append("全军出击·第3轮提速")
	if g.has("败军重整"): out.append("败军重整·阵亡%d/3卒" % (state.get("lost_pawns", 0) % 3))
	if g.has("骑炮协同") and state.get("lost_horses", 0) < 2:
		out.append("骑炮协同·援炮%d/2" % state.get("lost_horses", 0))
	if g.has("殊死一搏") and not state.half: out.append("殊死一搏·半血召车炮")
	if g.has("禁军出动") and not state.get("palace", false): out.append("禁军出动·九宫阵亡召两马")
	if g.has("军令如山") and not state.get("command", false): out.append("军令如山·伤将催阵")
	if g.has("援军将至") and g.turn <= 5: out.append("援军·第6轮末一车两马")
	if g.has("骑兵增援"):
		var n = g.enemies.filter(func(e): return e.kind in PAWNS and not e.get("crossed", false)).size()
		if n > 0: out.append("尚有%d卒过河可援马" % n)
	if g.has("勤王") and not state.half: out.append("勤王·半血召两马")
	if g.has("接应") and not state.relief: out.append("接应·击杀%d/3召两炮" % g.b.kills)
	if g.has("背城一战") and not state.half: out.append("背城一战·半血余部提速")
	if g.has("孤城") and not state.alone: out.append("孤城·孤将回复3命")
	return out

# Resolve threats before movement. A blocked attacker spends its action. The
# first actual hit displaces the player only once, to a nearest safe square.
func _attack() -> Dictionary:
	impacts.clear()
	var spent = {}
	for e in g.enemies:
		if not R.attacks(e, g.player, g.enemies): continue
		spent[e.uid] = true
		impacts.append({"uid":e.uid, "blocked":g.shields > 0})
		if g.shields > 0:
			g.shields -= 1
			g.log_line("固守抵挡一次受击。")
			continue
		g.fx.lose(1, false)
		g.log_line("被%s击中，失去一命。" % UNIT[e.kind])
		if g.lives <= 0: break
		var safe = R.safe_recoil(g.player, g.enemies)
		if safe.is_empty():
			g.lives = 0
			g.log_line("无安全位置可撤退。")
			break
		g.player = safe[g.rng.randi_range(0, safe.size() - 1)]
		break
	return spent

func _destination(e: Dictionary, board: Array, player: Vector2i, general: Dictionary) -> Vector2i:
	var options = AI.CP.moves(e, board, player)
	if options.is_empty(): return e.pos
	if e.kind == "g":
		var context = {"player_skill":{"将":"king", "马":"horse", "炮车":"artillery"}[g.role],
			"artillery_mode":"attack" if g.mode == "炮" else "march"}
		return AI.GE.defend(e, options, board, player, context)
	# Bounded one-piece scoring instead of multiplying every reinforcement's
	# possible moves together. Use the live blocker map, including the player.
	var old = e.pos
	var best = old
	var score = -INF
	var with_player = board.duplicate()
	with_player.append({"pos":player})
	if e.kind in ["a", "e"]: options.append(old)
	for p in options:
		e.pos = p
		var d: Vector2i = (p - player).abs()
		var value = -float(d.x + d.y)
		if e.kind in ["a", "e"] and not general.is_empty():
			value = -0.4 * (p - general.pos).length_squared()
			if R.attacks(e, general.pos, with_player): value += 9
		elif e.kind in ["r", "c"]:
			value = -0.25 * absf(d.x + d.y - 4.0)
			if e.kind == "c": value += AI.cannon_line_score(e, board, player)
		if R.attacks(e, player, board): value += 12
		if p in e.get("ai_recent", []): value -= 1.5
		if p != old and p.y > old.y and e.kind in PAWNS: value += 0.25
		for ally in board:
			if ally.uid != e.uid and R.attacks(ally, p, with_player):
				value += 1.25
				break
		if value > score:
			score = value
			best = p
	e.pos = old
	return best

func _moves(spent: Dictionary):
	var general = {}
	var origins = {}
	for e in g.enemies:
		if e.kind == "g": general = e
	for e in g.enemies:
		if R.is_object(e) or e.stun > 0: continue
		e.cd -= 1
		if e.cd > 0: continue
		if not spent.has(e.uid):
			var p = _destination(e, g.enemies, g.player, general)
			if p != e.pos and p != NONE:
				if e.kind == "h" and e.pos.y < 5 and p.y >= 5: origins[e.uid] = e.pos
				AI.CP.remember(e, e.pos)
				e.pos = p
				e.steps = e.get("steps", 0) + 1
		e.erase("fast_start")
		e.cd = _interval(e)
	for e in g.enemies.duplicate(): crossing(e, origins.get(e.uid, NONE))

# The preview uses the same end-of-turn path, including bleed kills that remove
# a screen, half-health triggers, shield charges and the random recoil.
func forecast() -> Dictionary:
	var trial = g.get_script().new()
	trial.simulating = true
	trial.restore(g.snapshot())
	trial.end_turn()
	var previous = {}
	for e in g.enemies: previous[e.uid] = e.pos
	var moves = {}
	for e in trial.enemies:
		if previous.has(e.uid) and previous[e.uid] != e.pos: moves[e.uid] = e.pos
	trial.dispose()
	return moves

func end_turn():
	var spent = _attack()
	if g.lives <= 0: return
	_moves(spent)
	# No new unit can act in the phase that called it.
	_events()
