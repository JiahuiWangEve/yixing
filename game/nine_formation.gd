extends RefCounted
## Only the initial six units and the chosen edicts determine the position.
## The offer preview and the battle both resolve the same deterministic layout.
const Rules = preload("res://rules.gd")
const GENERAL_HP = 3
const PALACE = [Vector2i(4,1), Vector2i(3,0)]
const ELEPHANT_CELLS = [Vector2i(4,2), Vector2i(2,0)]
const NONE = Vector2i(-1, -1)
const LEFT = [1, 2, 0, 3]
const RIGHT = [7, 6, 8, 5]
const CORPS = {
	"宫廷卫队":Vector2i(1,1), "双士护驾":Vector2i(2,1), "双象镇守":Vector2i(1,2),
	"御林军":Vector2i(2,2), "重甲亲卫":Vector2i(1,1), "禁军":Vector2i(2,1), "象阵":Vector2i(1,2)
}
const ROOKS = {"巡边车":1, "车马夹击":1, "车马炮":1, "车炮协同":1, "双车并进":2, "重车":1, "重装战车":1}
const HORSES = {"驿马":1, "前锋营":1, "骑兵":2, "车马夹击":2, "车马炮":1, "铁骑":1}
const CANNONS = {"隔岸炮":1, "车马炮":1, "车炮协同":1, "重炮营":2, "拱卫王城":1}
const ADD_UNITS = [
	"增援", "抢渡", "急行营", "五卒连营", "双炮压阵", "炮营", "宫卫", "象兵",
	"御林军", "隔岸炮", "车马炮", "巡边车", "重车", "骑兵", "铁骑", "车马夹击",
	"前锋营", "游骑", "升骑", "驿马", "宫廷卫队", "双士护驾", "双象镇守", "重甲亲卫",
	"禁军", "象阵", "车炮协同", "双车并进", "重炮营", "重装战车", "战车护卫", "拱卫王城"
]

static func general_hp(_stage: int, edicts: Array) -> int:
	var hp = GENERAL_HP + 5 * edicts.count("坚城") + edicts.count("百战之师")
	for name in ["宫廷卫队", "忠烈", "拱卫王城"]: hp += 3 * edicts.count(name)
	return hp

static func opening_hp(stage: int, edicts: Array, formation: Array) -> int:
	var hp = general_hp(stage, edicts)
	if "铜墙铁壁" in edicts:
		var king = formation.filter(func(e): return e.kind == "g")
		if king and formation.any(func(e): return Rules.attacks(e, king[0].pos, formation)): hp += 2
	return hp

static func guards(edicts: Array) -> Vector2i:
	if "御林军" in edicts: return Vector2i(2,2)
	var count = Vector2i(mini(2, edicts.count("宫卫")), mini(2, edicts.count("象兵")))
	for name in edicts:
		if name in CORPS: count = (count + CORPS[name]).min(Vector2i(2,2))
	return count

static func eligible(stage: int, edicts: Array, name: String) -> bool:
	if stage < 1 or stage > 9: return false
	var count = guards(edicts)
	match name:
		"护驾", "补防": return count != Vector2i.ZERO
		"众星拱月", "困兽", "固守九宫", "禁军出动": return count.x > 0
		"宫卫":
			if count.x >= 2: return false
		"象兵":
			if count.y >= 2: return false
		"冲锋": return "催阵" not in edicts
		"战车护卫":
			if not edicts.any(func(n): return n in ROOKS): return false
		"重装", "炮火掩护":
			for source in edicts:
				if source in CANNONS or source in ["炮营", "双炮压阵", "接应", "殊死一搏", "骑炮协同"]: return true
				if name == "重装" and (source in ROOKS or source in ["援军将至", "援兵不断"]): return true
			return false
	if name in CORPS:
		if count == Vector2i(2,2) or edicts.any(func(n): return n in CORPS): return false
		if name != "御林军":
			var total = count + CORPS[name]
			if total.x > 2 or total.y > 2: return false
	if name not in ADD_UNITS: return true
	# A full river, blocked gun file or absent escort square must never
	# silently remove a unit from an earlier choice. Reject the new offer.
	if edicts.is_empty(): return true
	return not new().build(stage, edicts + [name]).is_empty()

var pieces = []
var taken = {}
var bank = false
var files = []

func _place(kind: String, pos: Vector2i, source: String, base: int = 0):
	assert(pos != NONE and not taken.has(pos), "九战开局棋位冲突")
	pieces.append({"kind":kind, "pos":pos, "base":base, "source":source})
	taken[pos] = true

func _free_file(x: int, rows: Array) -> Vector2i:
	for y in rows:
		var p = Vector2i(x, y)
		if not taken.has(p): return p
	return NONE

func _pawn(source: String, file: int, rows: Array, avoid: Array = []) -> Vector2i:
	for y in ([4] if bank else rows):
		for d in 9:
			for x in [file - d, file + d]:
				if x < 0 or x > 8 or x in avoid: continue
				var p = Vector2i(x, y)
				if not taken.has(p):
					_place("q" if source in ["急行营", "升骑", "重装战车"] else "p", p, source)
					return p
	return NONE

func _paired_recruit(left: bool, source: String) -> bool:
	for x in ((LEFT + RIGHT) if left else (RIGHT + LEFT)):
		var p = Vector2i(x, 4 if bank else 3)
		if taken.has(p) or taken.has(Vector2i(x, 2)): continue
		_place("p", p, source)
		_place("c", Vector2i(x, 2), source, 3 if source == "炮营" else 1)
		if bank: taken[Vector2i(x, 3)] = true
		files.append(x)
		return true
	return false

func _artillery(source: String) -> bool:
	# Prefer a fresh line with a screen. Keep the centre file clear of guns
	# so a pawn cannot turn the player's starting square into a free hit.
	var best = NONE
	var load_count = 99
	for e in pieces:
		if e.kind not in ["p", "q"]: continue
		var x = e.pos.x
		if x == 4 or files.count(x) >= load_count: continue
		var pos = _free_file(x, [2, 1, 0].filter(func(y): return y < e.pos.y))
		if pos == NONE: continue
		best = pos
		load_count = files.count(x)
		if load_count == 0: break
	if best == NONE: return false
	_place("c", best, source, 3 if source == "重炮营" else 0)
	files.append(best.x)
	return true

func _flank(kind: String, left: bool, source: String, escort: bool = false) -> bool:
	var wing = [0, 1, 2, 3] if kind == "r" else LEFT
	var base = 5 if source == "重装战车" else (4 if source in ["重车", "铁骑"] else 0)
	for side in [left, not left]:
		for file in wing:
			var x = file if side else 8 - file
			for y in ([3,4,2,1,0] if escort else [0,1,2,3,4]):
				var pos = Vector2i(x, y)
				if taken.has(pos): continue
				if escort:
					var companion = NONE
					for d in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
						var adjacent = pos + d
						if (bank and adjacent.y != 4) or adjacent.y > 4 or not Rules.inside(adjacent): continue
						if not taken.has(adjacent):
							companion = adjacent
							break
					if companion == NONE: continue
					_place("p", companion, "战车护卫")
				_place(kind, pos, source, base)
				return true
	return false

func _headquarters(edicts: Array):
	var count = guards(edicts)
	var corps = ""
	for n in edicts:
		if n in CORPS: corps = n
	var guarded = count.x > 0
	_place("g", Vector2i(5 if guarded else 4, 0), "基础", GENERAL_HP)
	for i in count.x:
		var source = "宫卫" if i < edicts.count("宫卫") else corps
		_place("a", PALACE[i], source, 3 if source == "重甲亲卫" else 0)
	for i in count.y:
		var source = "象兵" if i < edicts.count("象兵") else corps
		_place("e", ELEPHANT_CELLS[i], source, 5 if source == "重甲亲卫" else 0)
	if guarded:
		# The central advisor and right horse protect the general. Both horses
		# cover each other. Keep both legs and the elephant eye unobstructed.
		_place("h", Vector2i(5,2), "基础")
		_place("h", Vector2i(7,1), "基础")
		taken[Vector2i(6,1)] = true
		taken[Vector2i(6,2)] = true
		if count.y == 2: taken[Vector2i(3,1)] = true
	else:
		for x in [1,7]: _place("h", Vector2i(x,1), "基础")

func build(_stage: int, edicts: Array) -> Array:
	pieces = []
	taken = {}
	files = []
	bank = "抢渡" in edicts
	_headquarters(edicts)
	if "游骑" in edicts:
		for x in [0,8]: _place("h", Vector2i(x,4), "游骑")
	for x in [2,6,4]:
		if _pawn("基础", x, [3]) == NONE: return []
	if "升骑" in edicts and _pawn("升骑", 4, [4]) == NONE: return []
	if "急行营" in edicts:
		for x in [1,4,7]:
			if _pawn("急行营", x, [4]) == NONE: return []
	for n in edicts.count("增援"):
		for x in [0,8]:
			if _pawn("增援", x, [4]) == NONE: return []
	if "双炮压阵" in edicts:
		if not _paired_recruit(true, "双炮压阵") or not _paired_recruit(false, "双炮压阵"): return []
	for n in edicts.count("炮营"):
		if not _paired_recruit(n == 0, "炮营"): return []
	for source in ["前锋营", "重装战车"]:
		for n in edicts.count(source):
			for x in [1,7]:
				if _pawn(source, x, [3,4,2]) == NONE: return []
	if "五卒连营" in edicts:
		var used = []
		for x in [0,2,4,6,8]:
			var p = _pawn("五卒连营", x, [3,4,2,1,0], used)
			if p == NONE: return []
			used.append(p.x)
	for source in CANNONS:
		for n in edicts.count(source) * CANNONS[source]:
			if not _artillery(source): return []
	var rooks = 0
	for source in ROOKS:
		for n in edicts.count(source) * ROOKS[source]:
			if not _flank("r", rooks % 2 == 0, source, "战车护卫" in edicts): return []
			rooks += 1
	var horses = 0
	for source in HORSES:
		for n in edicts.count(source) * HORSES[source]:
			if not _flank("h", horses % 2 == 0, source): return []
			horses += 1
	return pieces
