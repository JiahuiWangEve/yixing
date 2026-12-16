extends RefCounted

const TABS = ["我的牌组", "战斗牌", "状态牌", "敌策"]
const PAGE_SIZE = 10
const JADE = Color("1b604f")
const RED = Color("a43f2f")
const GOLD = Color("906121")
const PAPER = Color("fffdf6")
const RULE = Color("d3c7ae")
const INK = Color("252e29")
const MUTED = Color("67685f")

static func _action(g, name: String) -> String:
	return ("trial:" if g.phase == "start" and name != "将步" else "info:") + name

static func _tone(kind: String) -> Color:
	return RED if kind == "敌策" else (GOLD if kind == "状态牌" else JADE)

static func _top(ui, g, tab: String):
	ui.box(Rect2(44, 26, 53, 53), JADE, 6)
	ui.box(Rect2(48, 30, 45, 45), Color.TRANSPARENT, 3, Color("dcd6bc"))
	ui.label("谱", Rect2(44, 24, 53, 53), 30, PAPER)
	ui.label("卡牌图鉴", Rect2(113, 25, 180, 53), 30, INK, 0)
	for i in TABS.size():
		var key: String = TABS[i]
		var text = key
		if i:
			var n = 0
			for c in g.cards.values():
				if c.kind == key: n += 1
			text += "  %d" % n
		ui.btn(Rect2(317 + i * 166, 29, 156, 47), text, "tab:" + key, tab == key)
	ui.btn(Rect2(1116, 29, 120, 47), "返回", "close")
	ui.draw_line(Vector2(44, 96), Vector2(1236, 96), RULE, 1.2)

static func _source(c: Dictionary) -> String:
	if c.grade == "基础": return "每回合的免费步，不进入牌组"
	if c.grade == "衍生": return "临时生成，不进入牌组"
	var initial = []
	var reward = []
	for role in ["将", "马", "炮车"]:
		if c.pool[role][0] > 0: initial.append(role)
		if c.pool[role][1] > 0: reward.append(role)
	var sources = []
	if initial: sources.append("初始 · " + "、".join(initial))
	if reward:
		var who = "全职业" if reward.size() == 3 else "、".join(reward)
		sources.append("最早第%d战后出现 · %s" % [c.first, who])
	if c.kind == "敌策": sources.append("最多 %d 层" % c.cap)
	return "　　".join(sources)

static func _detail(ui, g, name: String):
	if not g.cards.has(name): return
	var c: Dictionary = g.cards[name]
	var accent = _tone(c.kind)
	ui.box(Rect2(44, 754, 1192, 162), Color("ede7d8"), 9)
	ui.box(Rect2(44, 770, 5, 130), accent, 2)
	ui.label(name, Rect2(66, 764, 120, 39), 24, accent, 0)
	var category = "%s　·　%s　·　%s" % [c.kind, c.grade, c.type]
	if c.kind == "战斗牌": category += "　·　%d 气" % c.cost
	ui.label(category, Rect2(193, 765, 398, 38), 16, MUTED, 0)
	ui.label(_source(c), Rect2(601, 765, 610, 38), 16, GOLD, 2)
	ui.label(c.effect, Rect2(66, 805, 1145, 38), 19, INK, 0)
	if not c.detail.is_empty():
		ui.wrap_text(c.detail, Rect2(66, 850, 1145, 57), 17, MUTED, 2)

static func _order(c: Dictionary) -> int:
	var team = ["通用", "将", "马", "炮车"].find(c.role)
	var grade = ["基础", "普通", "稀有", "传说", "衍生", "轻", "中", "重"].find(c.grade)
	return team * 100 + grade * 10 + c.first

static func _index(ui, g, tab: String, page: int, hovered: String):
	var names = g.cards.keys().filter(func(n): return g.cards[n].kind == tab)
	names.sort_custom(func(a,b):
		var left = _order(g.cards[a])
		var right = _order(g.cards[b])
		return a < b if left == right else left < right)
	var pages = maxi(1, ceili(float(names.size()) / PAGE_SIZE))
	page = clampi(page, 0, pages - 1)
	var tip = "悬停查看详解。"
	if g.phase == "start":
		tip += "点选卡牌，进入单牌试演。"
	else:
		tip += "点选可固定下方说明。"
	ui.label(tip, Rect2(44, 105, 760, 44), 17, MUTED, 0)
	ui.btn(Rect2(915, 107, 108, 41), "上一页", "page:" + str(page - 1), false, page > 0)
	ui.label("%d / %d" % [page + 1, pages], Rect2(1023, 107, 105, 41), 19, INK)
	ui.btn(Rect2(1128, 107, 108, 41), "下一页", "page:" + str(page + 1), false, page + 1 < pages)
	var current = names.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE)
	var focus = ""
	for i in current.size():
		var name: String = current[i]
		var c: Dictionary = g.cards[name]
		var code = _action(g, name)
		var active = code == hovered
		if active or i == 0: focus = name
		var x = 44 + (i % 2) * 602
		var y = 160 + floori(float(i) / 2) * 118
		var rect = Rect2(x, y, 590, 108)
		var accent = _tone(tab)
		ui.box(rect, Color("fbf4e2") if active else PAPER, 9, accent if active else RULE, 2 if active else 1)
		ui.zone(rect, code)
		ui.label(name, Rect2(x + 19, y + 8, 115, 36), 22, accent, 0)
		var mark = "%s　·　%s　·　%s" % [c.role, c.grade, c.type]
		if tab == "战斗牌": mark += "　·　%d 气" % c.cost
		ui.label(mark, Rect2(x + 135, y + 9, 325, 34), 16, MUTED, 0)
		if code.begins_with("trial:"):
			ui.label("试牌  ›", Rect2(x + 459, y + 9, 110, 34), 17, accent, 2)
		elif g.phase != "start":
			var owned = g.collection.count(name) if tab == "战斗牌" else g.count(name)
			if owned: ui.label("已有 ×%d" % owned, Rect2(x + 459, y + 9, 110, 34), 16, accent, 2)
		ui.wrap_text(c.effect, Rect2(x + 19, y + 47, 549, 54), 17, INK, 2)
	_detail(ui, g, focus)

static func _unique(items: Array) -> Array:
	var names = []
	for name in items:
		if name not in names: names.append(name)
	return names

static func _effects(ui, g, kind: String, items: Array, y: int, hovered: String):
	var accent = _tone(kind)
	var names = _unique(items)
	ui.box(Rect2(776, y, 460, 285), PAPER, 8, RULE)
	ui.label("%s　%d" % [kind, items.size()], Rect2(793, y + 9, 172, 39), 21, accent, 0)
	ui.label("自动生效" if kind == "状态牌" else "同名合计层数", Rect2(973, y + 9, 245, 39), 15, MUTED, 2)
	if not names:
		ui.label("尚未获得" if kind == "状态牌" else "暂无敌策", Rect2(793, y + 67, 426, 153), 17, MUTED)
	for i in names.size():
		var name: String = names[i]
		var code = _action(g, name)
		var rect = Rect2(792 + 218 * (i % 2), y + 57 + 54 * floori(float(i) / 2), 210, 47)
		ui.box(rect, Color("fbf4e2") if hovered == code else Color("f6f1e6"), 5, accent if hovered == code else Color.TRANSPARENT)
		ui.label(name, Rect2(rect.position + Vector2(11, 0), Vector2(125, 47)), 18, accent, 0)
		var note = "%s ×%d" % [g.cards[name].risk, items.count(name)] if kind == "敌策" else str(g.cards[name].grade)
		ui.label(note, Rect2(rect.position + Vector2(124, 0), Vector2(74, 47)), 15, MUTED, 2)
		ui.zone(rect, code)

static func _mine(ui, g, hovered: String):
	var start = g.phase == "start"
	var owned = g.starting(g.role) if start else g.collection
	var stacks = [owned, [], [], []] if start else [owned, g.hand, g.deck, g.discard]
	var names = _unique(owned + stacks[1] + stacks[2] + stacks[3])
	var heading = "%s　·　%s" % [g.role, "初始牌组" if start else "第%d战" % g.stage]
	ui.label(heading, Rect2(44, 104, 259, 44), 21, JADE, 0)
	var tip = "点击任意初始牌试演。" if start else "同名牌合并计数，点选可固定下方说明。"
	ui.label(tip, Rect2(304, 104, 450, 44), 16, MUTED, 2)
	ui.box(Rect2(44, 156, 710, 586), PAPER, 8, RULE)
	ui.label("战斗牌", Rect2(66, 161, 157, 40), 17, INK, 0)
	ui.label("基础耗气", Rect2(223, 161, 100, 40), 16, MUTED)
	for j in 4:
		var label = ["牌组", "手牌", "抽牌堆", "弃牌堆"][j]
		ui.label("%s %d" % [label, stacks[j].size()], Rect2(326 + j * 104, 161, 104, 40), 16, JADE if j == 0 else MUTED)
	ui.draw_line(Vector2(60, 204), Vector2(738, 204), RULE, 1.0)
	var height = mini(48, floori(530.0 / maxi(1, names.size())))
	for i in names.size():
		var name: String = names[i]
		var code = _action(g, name)
		var y = 207 + height * i
		var rect = Rect2(53, y, 692, height)
		if code == hovered or i % 2:
			ui.box(rect, Color("e4f0e7") if code == hovered else Color("f7f4ec"), 4)
		ui.zone(rect, code)
		ui.label(name + (" · 临时" if name not in owned else ""), Rect2(66, y, 157, height), 18, JADE, 0)
		ui.label(str(g.cards[name].cost), Rect2(223, y, 100, height), 17, MUTED)
		for j in 4:
			var count = stacks[j].count(name)
			ui.label(str(count) if count else "–", Rect2(326 + j * 104, y, 104, height), 18, INK if count else RULE)
	var statuses = [] if start else g.passives
	var edicts = [] if start else g.edicts
	_effects(ui, g, "状态牌", statuses, 156, hovered)
	_effects(ui, g, "敌策", edicts, 457, hovered)
	var focus = hovered.get_slice(":", 1) if hovered.contains(":") else ""
	if focus not in names + statuses + edicts: focus = names.front() if names else ""
	_detail(ui, g, focus)

static func paint(ui, g, tab: String, page: int, hovered: String):
	if tab not in TABS: tab = TABS[0]
	_top(ui, g, tab)
	if tab == "我的牌组":
		_mine(ui, g, hovered)
	else:
		_index(ui, g, tab, page, hovered)
