extends RefCounted
## 所有战斗共用同一底阵。关次仅决定标题，布阵与血量只读玩家已选敌策。
const GENERAL_HP = 3
const PALACE = [Vector2i(4,1), Vector2i(3,0)]
const ELEPHANT_CELLS = [Vector2i(2,0), Vector2i(6,0)]
const NONE = Vector2i(-1, -1)
const LEFT = [1, 2, 0, 3]
const RIGHT = [7, 6, 8, 5]
const ADD_UNITS = [
	"增援", "抢渡", "急行营", "五卒连营", "双炮压阵", "炮营", "宫卫", "象兵",
	"御林军", "隔岸炮", "车马炮", "巡边车", "重车", "骑兵", "铁骑", "车马夹击"
]

static func general_hp(_stage: int, edicts: Array) -> int:
	return GENERAL_HP + 5 * edicts.count("坚城") + edicts.count("百战之师")

static func guards(edicts: Array) -> Vector2i:
	if "御林军" in edicts: return Vector2i(2, 2)
	return Vector2i(mini(2, edicts.count("宫卫")), mini(2, edicts.count("象兵")))

static func eligible(stage: int, edicts: Array, name: String) -> bool:
	if stage < 1 or stage > 9: return false
	var count = guards(edicts)
	match name:
		"护驾": return count != Vector2i.ZERO
		"宫卫": return count.x < 2
		"御林军": return count.x < 2 or count.y < 2
		"象兵": return count.y < 2
		"冲锋": return "催阵" not in edicts
		"精骑":
			for source in ["骑兵", "铁骑", "驿马", "勤王", "车马夹击", "车马炮", "后军", "援军将至", "骑兵增援"]:
				if source in edicts: return true
			return false
		"重装":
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
# the more flexible flank pieces. Record the source on each piece so combat
# inspection is independent of its current position and subsequent moves.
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
					_place("q" if source == "急行营" else "p", p, source)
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
	_place("c", best, source)
	files.append(best.x)
	return true

func _flank(kind: String, left: bool, source: String) -> bool:
	var wing = [0, 1, 2, 3] if kind == "r" else LEFT
	for side in [left, not left]:
		for x in wing:
			var pos = _free_file(x if side else 8 - x, [0, 1, 2, 3, 4])
			if pos != NONE:
				_place(kind, pos, source, 4 if source in ["重车", "铁骑"] else 0)
				return true
	return false

func build(_stage: int, edicts: Array) -> Array:
	pieces = []
	taken = {}
	files = []
	bank = "抢渡" in edicts
	var count = guards(edicts)
	# A central advisor can cover a corner general by a legal diagonal step.
	_place("g", Vector2i(5 if count.x > 0 else 4, 0), "基础", GENERAL_HP)
	for n in count.x:
		_place("a", PALACE[n], "宫卫" if n < edicts.count("宫卫") else "御林军")
	for n in count.y:
		_place("e", ELEPHANT_CELLS[n], "象兵" if n < edicts.count("象兵") else "御林军")
	for x in [2, 6, 4]: _pawn("基础", x, [3])
	if "急行营" in edicts:
		for x in [1, 4, 7]: _pawn("急行营", x, [4])
	for n in edicts.count("增援"):
		for x in [0, 8]: _pawn("增援", x, [4])
	if "双炮压阵" in edicts:
		if not _paired_recruit(true, "双炮压阵") or not _paired_recruit(false, "双炮压阵"): return []
	for n in edicts.count("炮营"):
		if not _paired_recruit(n == 0, "炮营"): return []
	if "五卒连营" in edicts:
		var used = []
		for x in [0, 2, 4, 6, 8]:
			var p = _pawn("五卒连营", x, [3, 4, 2, 1, 0], used)
			if p == NONE: return []
			used.append(p.x)
	for source in ["隔岸炮", "车马炮"]:
		for n in edicts.count(source):
			if not _artillery(source): return []
	var rooks = 0
	for source in ["巡边车", "车马夹击", "车马炮", "重车"]:
		for n in edicts.count(source):
			if not _flank("r", rooks % 2 == 0, source): return []
			rooks += 1
	var horses = 0
	for source in ["骑兵", "车马夹击", "车马炮", "铁骑"]:
		for n in edicts.count(source) * (2 if source in ["骑兵", "车马夹击"] else 1):
			if not _flank("h", horses % 2 == 0, source): return []
			horses += 1
	return pieces
