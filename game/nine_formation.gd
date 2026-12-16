extends RefCounted
## 九战开局。奖励筛选和实际布阵共用同一套棋位约束，不消耗战斗随机数。
const NAMES = [
	"三卒拦路", "急卒突进", "双士护将", "卒架孤炮", "车卒压线",
	"双炮渡河", "马后藏炮", "两翼合围", "九宫决阵"
]
const GENERAL_HP = [3, 3, 5, 4, 4, 6, 5, 5, 9]
const ADVISORS = [0, 0, 2, 0, 0, 1, 1, 0, 2]
const ELEPHANTS = [0, 0, 0, 0, 0, 0, 0, 2, 2]
const HORSES = [0, 0, 0, 0, 0, 0, 1, 2, 1]
const CANNONS = [0, 0, 0, 1, 0, 2, 1, 0, 1]
const PALACE = [Vector2i(4,1), Vector2i(3,0)]
const ELEPHANT_CELLS = [Vector2i(2,0), Vector2i(6,0), Vector2i(4,2), Vector2i(0,2)]
const NONE = Vector2i(-1, -1)
const LEFT = [1, 2, 0, 3]
const RIGHT = [7, 6, 8, 5]
const ADD_UNITS = [
	"增援", "抢渡", "急行营", "五卒连营", "双炮压阵", "炮营", "宫卫", "象兵",
	"御林军", "隔岸炮", "车马炮", "巡边车", "重车", "骑兵", "铁骑", "车马夹击"
]

static func general_hp(stage: int, edicts: Array) -> int:
	return GENERAL_HP[stage - 1] + 5 * edicts.count("坚城") + edicts.count("百战之师")

static func guards(stage: int, edicts: Array) -> Vector2i:
	var a = mini(2, ADVISORS[stage - 1] + edicts.count("宫卫"))
	var e = ELEPHANTS[stage - 1] + edicts.count("象兵")
	if "御林军" in edicts:
		a = 2
		e = maxi(2, e)
	return Vector2i(a, e)

static func eligible(stage: int, edicts: Array, name: String) -> bool:
	if stage < 1 or stage > 9: return false
	var count = guards(stage, edicts)
	match name:
		"护驾": return count != Vector2i.ZERO
		"宫卫": return count.x < 2
		"御林军": return count.x < 2 or count.y < 2
		"象兵": return guards(stage, edicts + [name]).y > count.y
		"冲锋": return "催阵" not in edicts
		"精骑":
			if HORSES[stage - 1] > 0: return true
			for source in ["骑兵", "铁骑", "驿马", "勤王", "车马夹击", "车马炮", "后军", "援军将至", "骑兵增援"]:
				if source in edicts: return true
			return false
		"重装":
			if CANNONS[stage - 1] > 0 or stage == 5: return true
			for source in ["巡边车", "重车", "炮营", "隔岸炮", "双炮压阵", "车马夹击", "车马炮", "接应", "援军将至"]:
				if source in edicts: return true
			return false
	if name not in ADD_UNITS: return true
	var next = edicts + [name]
	if "抢渡" in next:
		var total = 3 + 2 * next.count("增援") + 3 * next.count("急行营") + 5 * next.count("五卒连营")
		total += 2 * next.count("双炮压阵") + next.count("炮营")
		if total > 9: return false
	return true

# Reserve the file between a paired cannon and its screen before assigning
# the more flexible flank pieces.
var pieces = []
var taken = {}
var bank = false
var files = []

func _place(kind: String, pos: Vector2i, base: int = 0) -> Dictionary:
	assert(pos != NONE and not taken.has(pos), "九战开局棋位冲突")
	var piece = {"kind":kind, "pos":pos, "base":base}
	pieces.append(piece)
	taken[pos] = true
	return piece

func _free_file(x: int, rows: Array) -> Vector2i:
	for y in rows:
		var p = Vector2i(x, y)
		if not taken.has(p): return p
	return NONE

func _pawn(kind: String, file: int, rows: Array, avoid: Array = []) -> Dictionary:
	for y in ([4] if bank else rows):
		for d in 9:
			for x in [file - d, file + d]:
				if x < 0 or x > 8 or x in avoid: continue
				var p = Vector2i(x, y)
				if not taken.has(p): return _place(kind, p)
	return {}

func _pair(pawn: Dictionary, base: int, flagged: bool = false) -> bool:
	var x = pawn.pos.x
	var pos = _free_file(x, [2])
	if pos == NONE: return false
	_place("c", pos, base)
	for y in range(pos.y + 1, pawn.pos.y):
		taken[Vector2i(x, y)] = true
	files.append(x)
	if flagged:
		pawn.signal = true
		pawn.cannon = pos
	return true

func _paired_recruit(left: bool, hp: int) -> bool:
	for x in ((LEFT + RIGHT) if left else (RIGHT + LEFT)):
		var p = Vector2i(x, 4 if bank else 3)
		if taken.has(p) or taken.has(Vector2i(x, 2)): continue
		return _pair(_place("p", p), hp)
	return false

func _artillery() -> bool:
	# Prefer a fresh line, then the least crowded file with a screen.
	var best = NONE
	var load_count = 99
	for e in pieces:
		if e.kind not in ["p", "q"]: continue
		var x = e.pos.x
		if x == 4 or files.count(x) >= load_count: continue
		var pos = _free_file(x, [1, 0, 2].filter(func(y): return y < e.pos.y))
		if pos == NONE: continue
		best = pos
		load_count = files.count(x)
		if load_count == 0: break
	if best == NONE: return false
	_place("c", best)
	files.append(best.x)
	return true

func _flank(kind: String, left: bool, hp: int) -> bool:
	var wing = [0, 1, 2, 3] if kind == "r" else LEFT
	for side in [left, not left]:
		for x in wing:
			var pos = _free_file(x if side else 8 - x, [0, 1, 2, 3, 4])
			if pos != NONE:
				_place(kind, pos, hp)
				return true
	return false

func build(stage: int, edicts: Array) -> Array:
	pieces = []
	taken = {}
	files = []
	bank = "抢渡" in edicts
	var i = stage - 1
	var count = guards(stage, edicts)
	# The central advisor covers a corner general by a legal diagonal step.
	_place("g", Vector2i(5 if count.x > 0 else 4, 0), GENERAL_HP[i])
	for n in count.x: _place("a", PALACE[n])
	for n in count.y: _place("e", ELEPHANT_CELLS[n])
	# Every stage has three pawns. The river remains exactly nine cells wide
	# even in later battles, so a legal 抢渡 bundle stays legal for the run.
	if "急行营" in edicts:
		for x in [1, 4, 7]: _pawn("q", x, [4])
	for n in edicts.count("增援"):
		for x in [0, 8]: _pawn("p", x, [4])
	var pawn_files = [1, 7, 4] if ("隔岸炮" in edicts or "车马炮" in edicts) else [2, 6, 4]
	for n in 3:
		var kind = "q" if stage in [2, 6] and n < 2 else "p"
		var avoid = [4] if n < CANNONS[i] else []
		if n < CANNONS[i] and count.y > 3: avoid.append(0)
		var rows = [4, 3] if stage == 6 and n < 2 else [3]
		# The fourth elephant takes the cannon square on file zero. With a
		# crowded river reserve that file for the unpaired pawn.
		var file = 0 if bank and n == 2 and count.y == 4 and "急行营" in edicts else pawn_files[n]
		var p = _pawn(kind, file, rows, avoid)
		if p.is_empty(): return []
		if n < CANNONS[i] and not _pair(p, 1, stage == 6): return []
	if "双炮压阵" in edicts:
		if not _paired_recruit(true, 1) or not _paired_recruit(false, 1): return []
	for n in edicts.count("炮营"):
		if not _paired_recruit(n == 0, 3): return []
	if "五卒连营" in edicts:
		var used = []
		for x in [0, 2, 4, 6, 8]:
			var p = _pawn("p", x, [3, 4, 2, 1, 0], used)
			if p.is_empty(): return []
			used.append(p.pos.x)
	for n in edicts.count("隔岸炮") + edicts.count("车马炮"):
		if not _artillery(): return []
	var rooks = edicts.count("巡边车") + edicts.count("车马夹击") + edicts.count("车马炮") + int(stage == 5)
	for n in rooks + edicts.count("重车"):
		if not _flank("r", n % 2 == 0, 1 if n < rooks else 4): return []
	var horses = HORSES[i] + 2 * (edicts.count("骑兵") + edicts.count("车马夹击")) + edicts.count("车马炮")
	for n in horses + edicts.count("铁骑"):
		if not _flank("h", n % 2 == 0, 2 if n < horses else 4): return []
	return pieces
