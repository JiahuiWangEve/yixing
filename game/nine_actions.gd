extends RefCounted
## 九战的战斗牌。选点和实际出牌共用同一套合法路径，预选不移动棋子、不结算费用。
const R = preload("res://rules.gd")
const Hook = preload("res://grapple_targeting.gd")
const DIRECTIONS = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const KNIGHT_STEPS = [
	Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(2, -1), Vector2i(2, 1),
	Vector2i(-1, -2), Vector2i(-1, 2), Vector2i(1, -2), Vector2i(1, 2)
]

static func _empty(p: Vector2i, board: Array) -> bool:
	return R.inside(p) and R.occupied(p, board) < 0

static func _leg(p: Vector2i, d: Vector2i) -> Vector2i:
	return p + (Vector2i(signi(d.x), 0) if absi(d.x) == 2 else Vector2i(0, signi(d.y)))

static func _jumps(origin: Vector2i, board: Array, ignore_leg: bool = false) -> Array:
	var points = []
	for d in KNIGHT_STEPS:
		if _empty(origin + d, board) and (ignore_leg or _empty(_leg(origin, d), board)):
			points.append(origin + d)
	return points

static func _rays(origin: Vector2i, board: Array, reach: int, farthest_only: bool = false) -> Array:
	var points = []
	for direction in DIRECTIONS:
		var end := origin
		for i in range(reach):
			var p: Vector2i = end + direction
			if not _empty(p, board): break
			end = p
			if not farthest_only: points.append(end)
		if farthest_only and end != origin: points.append(end)
	return points

static func _cannon_targets(origin: Vector2i, board: Array) -> Array:
	var points = []
	for piece in board:
		if not R.is_object(piece) and R.blockers(origin, piece.pos, board) == 1:
			points.append(piece.pos)
	return points

static func _nearby(origin: Vector2i, board: Array, reach: int = 1) -> Array:
	var targets = []
	for piece in board:
		var diff: Vector2i = (piece.pos - origin).abs()
		if not R.is_object(piece) and maxi(diff.x, diff.y) <= reach:
			targets.append(piece)
	return targets

static func _blood_targets(origin: Vector2i, board: Array, dir: Vector2i) -> Array:
	# Zero direction selects the four arms of 浴血破阵. 血锋 pierces all bodies.
	var targets = []
	for piece in board:
		if R.is_object(piece): continue
		var d: Vector2i = piece.pos - origin
		if d.x != 0 and d.y != 0: continue
		if dir == Vector2i.ZERO:
			if absi(d.x) + absi(d.y) <= 2: targets.append(piece)
		elif d.sign() == dir and absi(d.x) + absi(d.y) <= 3:
			targets.append(piece)
	return targets

var g
const PAIRS = ["钩爪", "捉双", "借势", "千里行"]
const SELF = ["横扫", "浴血破阵", "固守", "续命", "装填", "吐纳", "展开", "割袍", "回天", "回膛"]
const TEMP = ["将步", "转移"]

func _card(index: int) -> String:
	if index == -1: return g.free_name()
	if index < 0 or index >= g.hand.size(): return ""
	return g.hand[index]

func cost(index: int) -> int:
	var card := _card(index)
	if not g.cards.has(card): return 99
	if index == -1 or card in TEMP: return 0
	var base := int(g.cards[card].cost)
	if card == "炮击": base = 1 if g.mode == "炮" else 2
	return g.fx.cost(card, base)

func _ready(index: int, card: String) -> bool:
	if g.phase != "battle" or card.is_empty(): return false
	if index == -1 and g.free_used: return false
	if g.cards.get(card, {}).get("kind") != "战斗牌": return false
	if index >= 0 and g.cards[card].grade == "基础": return false
	if g.t.get("locked", false):
		if card in TEMP or index == -1 or g.cards[card].type == "移动": return false
		if card in ["进击", "回马枪", "马踏连营"]: return false
	if card in ["展开", "借势", "疾驰"] and g.mode != "车": return false
	if card in ["展开", "借势", "疾驰", "转进", "炮击", "架炮", "装填", "回膛"] and g.role != "炮车":
		return false
	return g.energy >= cost(index)

func _can_self(card: String) -> bool:
	match card:
		"横扫": return not _nearby(g.player, g.enemies).is_empty()
		"浴血破阵": return not _blood_targets(g.player, g.enemies, Vector2i.ZERO).is_empty()
		"续命": return g.lives < g.max_lives
		"割袍": return g.lives >= 2
		"回天": return g.lives in [1, 2]
		"回膛": return "炮击" in g.discard
	return true

func _enemy_points(card: String) -> Array:
	var points = []
	var origin: Vector2i = g.player
	for e in g.enemies:
		if R.is_object(e): continue
		var d: Vector2i = e.pos - origin
		var distance := absi(d.x) + absi(d.y)
		var allow := false
		match card:
			"短剑", "进击", "背水斩", "流血", "追斩", "凯歌", "夹攻": allow = distance == 1
			"长枪", "临危": allow = distance <= 2 and R.blockers(origin, e.pos, g.enemies) == 0
			"震退": allow = distance <= 2
			"斜斩": allow = absi(d.x) == 1 and absi(d.y) == 1
			"连袭": allow = maxi(absi(d.x), absi(d.y)) == 1
			"解围": allow = maxi(absi(d.x), absi(d.y)) == 1 and R.attacks(e, origin, g.enemies)
			"回马枪": allow = distance == 1 and _empty(origin - d, g.enemies)
			"马踏连营", "捉双": allow = d in KNIGHT_STEPS and _empty(_leg(origin, d), g.enemies)
		if allow: points.append(e.pos)
	return points

func _second(card: String, first: Vector2i) -> Array:
	match card:
		"钩爪": return Hook.landing_candidates(g.player, first, g.enemies)
		"借势": return _cannon_targets(first, g.enemies)
		"千里行":
			var points := _jumps(first, g.enemies)
			points.erase(g.player)
			return points
		"捉双":
			var targets_left := _enemy_points(card)
			targets_left.erase(first)
			return targets_left
	return []

func _first(index: int, card: String) -> Array:
	var origin: Vector2i = g.player
	var board: Array = g.enemies
	var points = []
	match card:
		"调息":
			for i in g.hand.size():
				var other: Dictionary = g.cards.get(g.hand[i], {})
				if i != index and other.get("kind") == "战斗牌" and other.grade not in ["基础", "衍生"]:
					points.append(i)
		"借道", "架炮":
			for dx in range(-2, 3):
				for dy in range(-2, 3):
					var p := origin + Vector2i(dx, dy)
					var distance := absi(dx) + absi(dy)
					if distance == 0 or distance > 2 or not _empty(p, board): continue
					if card == "借道" and (dx == 0 or dy == 0): continue
					points.append(p)
		"钩爪":
			for piece in board:
				if not _second(card, piece.pos).is_empty(): points.append(piece.pos)
		"借势":
			for p in _rays(origin, board, 3):
				if not _second(card, p).is_empty(): points.append(p)
		"千里行":
			for p in _jumps(origin, board):
				if not _second(card, p).is_empty(): points.append(p)
		"捉双":
			points = _enemy_points(card)
			if points.size() < 2: points.clear()
		"帅步", "炮步", "将步", "转移", "以身作饵": return _rays(origin, board, 1)
		"行军": return _rays(origin, board, 3)
		"疾驰": return _rays(origin, board, 9, true)
		"车行": return _rays(origin, board, 2)
		"转进": return _rays(origin, board, 1 if g.mode == "炮" else 2)
		"马步", "马行", "踏尘", "破绊": return _jumps(origin, board, card == "破绊")
		"折返":
			if g.last_pos != origin and _empty(g.last_pos, board): points.append(g.last_pos)
		"投石", "炮击": return _cannon_targets(origin, board)
		"血锋":
			for dir in DIRECTIONS:
				if _blood_targets(origin, board, dir).is_empty(): continue
				for i in range(1, 4):
					var cell: Vector2i = origin + dir * i
					if R.inside(cell): points.append(cell)
		_: return _enemy_points(card)
	return points

func targets(index: int, picks: Array = []) -> Array:
	var card := _card(index)
	if not _ready(index, card) or card in SELF: return []
	if picks.is_empty(): return _first(index, card)
	if picks.size() == 1 and card in PAIRS and picks[0] in _first(index, card):
		return _second(card, picks[0])
	return []

func legal(index: int, picks: Array) -> bool:
	var card := _card(index)
	if not _ready(index, card): return false
	if card in SELF: return picks.is_empty() and _can_self(card)
	if picks.size() != (2 if card in PAIRS else 1): return false
	if card == "调息":
		return typeof(picks[0]) == TYPE_INT and picks[0] in _first(index, card)
	if typeof(picks[0]) != TYPE_VECTOR2I or picks[0] not in _first(index, card): return false
	if card in PAIRS:
		return typeof(picks[1]) == TYPE_VECTOR2I and picks[1] in _second(card, picks[0])
	return true

func _area(victims: Array, damage: int) -> void:
	if victims.is_empty(): return
	var amounts = []
	amounts.resize(victims.size())
	amounts.fill(damage)
	g.fx.hits(victims, amounts)

func _threat_count() -> int:
	var num := 0
	for e in g.enemies:
		if R.attacks(e, g.player, g.enemies): num += 1
	return num

func _self_effect(card: String) -> void:
	match card:
		"横扫": _area(_nearby(g.player, g.enemies), 1)
		"浴血破阵":
			g.fx.lose(1)
			_area(_blood_targets(g.player, g.enemies, Vector2i.ZERO), 3)
		"固守":
			g.shields = 3
			g.t.locked = true
		"续命": g.fx.heal(1)
		"装填": g.t.loaded = true
		"吐纳": g.b.tuna = int(g.b.get("tuna", 0)) + 3
		"展开":
			g.fx.stance("炮")
			if not g.b.get("deployed", false):
				g.b.deployed = true
				g.draw(3)
		"割袍":
			g.fx.lose(1)
			g.energy += 2
		"回天":
			var threats := _threat_count()
			g.fx.heal(3 - g.lives)
			g.energy += mini(threats, 2)
		"回膛":
			g.discard.remove_at(g.discard.rfind("炮击"))
			g.give("炮击")
			if g.t.get("deployed", false) and not g.t.get("reload_refund", false):
				g.t.reload_refund = true
				g.energy += 1

func _pair_effect(card: String, first: Vector2i, second: Vector2i) -> void:
	match card:
		"捉双": _area([g.at(first), g.at(second)], 2)
		"钩爪": g.fx.move_to(second)
		"千里行":
			g.fx.move_to(first)
			g.fx.move_to(second)
			_area(_nearby(second, g.enemies), 2)
		"借势":
			g.fx.move_to(first)
			g.fx.stance("炮")
			g.fx.hit(g.at(second), 2)

func _attack(card: String, cell: Vector2i) -> void:
	var e: Dictionary = g.at(cell)
	match card:
		"短剑", "长枪", "投石", "斜斩": g.fx.hit(e, 1)
		"背水斩": g.fx.hit(e, 3 if g.lives == 1 else 1)
		"临危": g.fx.hit(e, 3 if _threat_count() > 0 else 1)
		"解围": g.fx.hit(e, 2)
		"连袭": g.fx.hit(e, 1 + g.moves)
		"炮击": g.fx.hit(e, 2 if g.mode == "炮" else 1)
		"进击", "马踏连营":
			if g.fx.hit(e, 2 if card == "马踏连营" else 1): g.fx.move_to(cell)
		"回马枪":
			g.fx.move_to(g.player + (g.player - cell))
			g.fx.hit(e, 1)
		"追斩":
			if g.fx.hit(e, 1) and e.kind != "g": g.draw()
		"血锋":
			var d: Vector2i = cell - g.player
			g.fx.lose(1)
			_area(_blood_targets(g.player, g.enemies, d.sign()), 2)
		"流血":
			if not e.has("bleed"): e.bleed = []
			e.bleed.append(2)
		"震退":
			var direction: Vector2i = cell - g.player
			var dest := cell + direction.sign()
			if not g.fx.hit(e, 1) and _empty(dest, g.enemies):
				e.pos = dest
				if e.kind in ["p", "q", "h"]: g.army.crossing(e,cell)
		"凯歌":
			var protecting: bool = g.fx.protects(e)
			if g.fx.hit(e, 2) and protecting: g.fx.heal(1)
		"夹攻":
			var rear: Dictionary = g.at(cell + (cell - g.player))
			if rear.is_empty() or R.is_object(rear): g.fx.hit(e, 1)
			else: g.fx.hits([e, rear], [2, 1])

func _board_effect(card: String, cell: Vector2i) -> void:
	match card:
		"帅步", "炮步", "将步", "转移", "行军", "马步", "马行", "车行", "疾驰", "借道":
			g.fx.move_to(cell)
		"架炮": g.army.stake(cell)
		"转进":
			g.fx.move_to(cell)
			if g.mode == "炮": g.fx.stance("车")
		"折返":
			g.fx.move_to(cell)
			g.energy += 1
		"踏尘":
			g.fx.move_to(cell)
			for target in _nearby(cell, g.enemies, 2): target.vulnerable = true
		"破绊":
			var leg: Dictionary = g.at(_leg(g.player, cell - g.player))
			if not leg.is_empty() and not R.is_object(leg): g.fx.hit(leg, 1)
			g.fx.move_to(cell)
		"以身作饵":
			var safe := not R.threatened(g.player, g.enemies)
			g.fx.move_to(cell)
			if safe and R.threatened(g.player, g.enemies): g.t.bait = true
		_: _attack(card, cell)

# g.play atomically pays and removes the source before this point. In particular,
# 调息 receives the *new* index of the other card after the source has left.
func resolve(card: String, picks: Array) -> void:
	g.fx.begin_card(card)
	if card in SELF:
		_self_effect(card)
	elif card in PAIRS:
		_pair_effect(card, picks[0], picks[1])
	elif card == "调息":
		g.discard.append(g.hand.pop_at(picks[0]))
		g.energy += 2
	else:
		_board_effect(card, picks[0])
	g.fx.finish_card(card)
