extends RefCounted
## The selector previews the catalog's starting deck without starting a run.
const INK = Color("252e29")
const MUTED = Color("67685f")
const PAPER = Color("fffdf6")
const JADE = Color("1b604f")
const CINNABAR = Color("a43f2f")
const GOLD = Color("936625")
const RULE = Color("d3c7ae")
const ROLES = ["将", "马", "炮车"]
const WIDTH = 384
const TOP = 173
const HEIGHT = 546
const PLAY = {
	"将": ["近身反击", "横竖走 1 格", "不抽牌", "抽 2 张"],
	"马": ["连跳追击", "走日字，受蹩马腿限制", "每次抽 1 张", "不抽牌"],
	"炮车": ["车炮切换", "车直走 1 至 3 格，炮直走 1 格", "车抽 1 张，炮不抽", "两种形态都抽 1 张"]
}

static func _disc(ui, p: Vector2, radius: float, fill: Color):
	ui.draw_circle(p, radius, fill, true, -1.0, true)

static func _ring(ui, p: Vector2, radius: float, color: Color, width: float = 1.0):
	ui.draw_arc(p, radius, 0, TAU, 80, color, width, true)

static func _header(ui):
	ui.box(Rect2(44, 24, 55, 55), CINNABAR, 6)
	ui.box(Rect2(48, 28, 47, 47), Color.TRANSPARENT, 3, Color("eec7a7"))
	ui.label("弈", Rect2(44, 22, 55, 55), 32, PAPER)
	ui.label("九战", Rect2(114, 11, 300, 48), 34, INK, 0)
	ui.label("连破九阵，直取敌将", Rect2(116, 57, 300, 28), 17, MUTED, 0)
	for i in 9:
		var p := Vector2(419 + 55 * i, 44)
		var boss := i % 3 == 2
		if i > 0:
			ui.draw_line(p - Vector2(39, 0), p - Vector2(16, 0), RULE, 2.0, true)
		_disc(ui, p, 14, CINNABAR if boss else PAPER)
		_ring(ui, p, 17 if boss else 14, CINNABAR if boss else RULE, 1.25)
		ui.label(str(i + 1), Rect2(p.x - 14, 29, 28, 30), 16, PAPER if boss else JADE)
		if boss:
			ui.label("最终首领" if i == 8 else "首领", Rect2(p.x - 40, 65, 80, 20), 14, CINNABAR)
	ui.btn(Rect2(966, 30, 134, 45), "图鉴试牌", "inspect")
	ui.btn(Rect2(1112, 30, 124, 45), "返回首页", "back")
	ui.draw_line(Vector2(44, 100), Vector2(1236, 100), RULE, 1.2)
	ui.label("选择职业", Rect2(44, 109, 190, 55), 26, INK, 0)
	ui.label("每战以 0 手牌开局　·　每回合可免费移动一次　·　手牌满 6 张时停抽", Rect2(240, 110, 996, 55), 18, MUTED, 2)

static func _mountains(ui, origin: Vector2, index: int, active: bool):
	# A continuous distant ridge behind the pieces, with a second ink wash
	# on the near slopes. The silhouettes are fixed across redraws.
	var tint := Color("315d4d") if active else Color("886637")
	for layer in 2:
		var points := PackedVector2Array()
		for i in 77:
			var d := float(i + index * 76 + layer * 17)
			var hill := 27 * sin(d * 0.104) + 11 * cos(d * 0.28) + 3 * sin(d * 0.83)
			points.append(origin + Vector2(5*i, 116 + layer * 38 + hill * (1.0 - 0.28 * layer)))
		points.append(origin + Vector2(380, 194))
		points.append(origin + Vector2(0, 194))
		ui.draw_colored_polygon(points, Color(tint, 0.105 if layer == 0 else 0.14))

static func _piece(ui, p: Vector2, r: float, glyph: String, active: bool):
	var edge := Color("163e33") if active else Color("936537")
	var face := JADE if active else Color("fff5d9")
	var line := Color("f1d697") if active else Color("a4773d")
	var text := Color("fff6d9") if active else Color("3a483a")
	_disc(ui, p + Vector2(2, 8), r + 3, Color("4f311418"))
	_disc(ui, p + Vector2(0, 6), r, edge)
	_disc(ui, p + Vector2(0, 3), r, Color("276e58") if active else Color("c3985d"))
	_disc(ui, p, r, face)
	_ring(ui, p, r, edge, 1.8)
	_ring(ui, p, r - 3, line, 1.3)
	_ring(ui, p, r - 9, line, 2.3)
	_ring(ui, p, r - 13, Color(line, 0.62))
	ui.draw_arc(p, r - 6, PI * 1.05, PI * 1.64, 28, Color(PAPER, 0.54), 1.8, true)
	ui.label(glyph, Rect2(p.x-r, p.y-r-2, 2*r, 2*r), roundi(r * 1.07), text)

static func _portrait(ui, x: int, i: int, active: bool):
	var center := Vector2(x + WIDTH/2, TOP + 93)
	_mountains(ui, Vector2(x + 2, TOP + 2), i, active)
	_ring(ui, center, 84, Color(GOLD, 0.18))
	_ring(ui, center, 89, Color(GOLD, 0.16))
	for side in [-1, 1]:
		var at: Vector2 = center + Vector2(102 * side, 0)
		var dx := Vector2(side, 0)
		ui.draw_line(at + dx * 7, at + dx * 57, Color(GOLD, 0.52), 1.0)
		ui.draw_colored_polygon(PackedVector2Array([at+dx*5, at+Vector2(0,4), at-dx*5, at-Vector2(0,4)]), GOLD)
	if i == 2:
		_piece(ui, center + Vector2(41, -19), 52, "炮", false)
		_piece(ui, center + Vector2(-38, 14), 56, "车", active)
	else:
		_piece(ui, center, 68, "帅" if i == 0 else "马", active)
	ui.label("5 命" if i == 0 else "3 命", Rect2(x + 22, TOP + 14, 76, 32), 19, JADE if active else INK, 0)
	var check := Vector2(x + WIDTH - 31, TOP + 29)
	_disc(ui, check, 11, JADE if active else PAPER)
	_ring(ui, check, 11, JADE if active else Color("ac9c80"), 1.4)
	if active:
		ui.draw_polyline(PackedVector2Array([check + Vector2(-5,0), check + Vector2(-1,4), check + Vector2(6,-4)]), PAPER, 2.2, true)
		ui.label("已选", Rect2(x + WIDTH - 100, TOP + 12, 50, 34), 16, JADE, 2)

static func _deck(ui, g, role: String, x: int):
	var deck: Array = g.starting(role)
	var counts := {}
	for card in deck:
		counts[card] = counts.get(card, 0) + 1
	ui.draw_line(Vector2(x + 25, TOP + 383), Vector2(x + WIDTH - 25, TOP + 383), RULE, 1.0)
	ui.label("初始牌组", Rect2(x + 24, TOP + 391, 132, 39), 18, INK, 0)
	ui.label("共 %d 张" % deck.size(), Rect2(x + 164, TOP + 391, WIDTH - 188, 39), 16, MUTED, 2)
	var labels := []
	for name in counts:
		labels.append(name + (" ×%d" % counts[name] if counts[name] > 1 else ""))
	# The current three starter decks have three to six distinct cards.
	# Preserve longer future lists as text instead of truncating the deck.
	if labels.size() > 6:
		ui.wrap_text("　".join(labels), Rect2(x + 24, TOP + 432, WIDTH - 48, 94), 16, JADE, 3)
		return
	for n in labels.size():
		var rect := Rect2(x + 24 + 115 * (n % 3), TOP + 436 + 45 * floori(n / 3.0), 106, 36)
		ui.box(rect, Color("f6f2e9"), 5, Color("e4d9c4"))
		ui.label(labels[n], rect, 17, INK)

static func _role(ui, g, i: int, hovered: String):
	var role: String = ROLES[i]
	var action := "role:" + role
	var selected: bool = g.role == role
	var x := 44 + i * 404
	var rect := Rect2(x, TOP, WIDTH, HEIGHT)
	var stroke := JADE if selected else (GOLD if hovered == action else RULE)
	ui.box(Rect2(x, TOP + 4, WIDTH, HEIGHT), Color("593e1711"), 12)
	ui.box(rect, PAPER, 12)
	ui.box(Rect2(x+2, TOP+2, WIDTH-4, 194), Color("e3eee2") if selected else Color("f6edd9"), 10)
	_portrait(ui, x, i, selected)
	ui.box(rect, Color.TRANSPARENT, 12, stroke, 3 if selected else (2 if hovered == action else 1))
	ui.label(role, Rect2(x + 24, TOP + 205, 110, 52), 30, JADE if selected else INK, 0)
	var desc: Array = PLAY[role]
	ui.label(desc[0], Rect2(x + 119, TOP + 208, WIDTH - 143, 47), 18, GOLD, 2)
	for row in 3:
		var y := TOP + 258 + 37 * row
		ui.label(["免费步", "移动后", "回合末"][row], Rect2(x + 25, y, 70, 34), 16, MUTED, 0)
		ui.label(desc[row + 1], Rect2(x + 100, y, WIDTH - 120, 34), 17, INK, 0)
	_deck(ui, g, role, x)
	ui.zone(rect, action)

static func paint(ui, g, hovered: String, save_info: String):
	_header(ui)
	for i in 3:
		_role(ui, g, i, hovered)
	ui.label("战后整备", Rect2(44, 737, 105, 48), 19, JADE, 0)
	ui.label("可拿牌、回血、删牌或放弃奖励。每次都要选一条敌策，后续战斗持续生效。", Rect2(152, 737, 1084, 48), 18, INK, 0)
	ui.draw_line(Vector2(44, 801), Vector2(1236, 801), RULE, 1.2)
	var saved := not save_info.is_empty()
	ui.label("九战存档　" + (save_info if saved else "暂无进度"), Rect2(44, 819, 682, 43), 21, INK, 0)
	ui.label("九战与原征途分别存档，进度互不影响。", Rect2(44, 862, 682, 35), 17, MUTED, 0)
	ui.btn(Rect2(772, 831, 209, 63), "继续九战", "continue", false, saved)
	ui.btn(Rect2(997, 831, 239, 63), "开始新局" if saved else "开始九战", "start", true)
