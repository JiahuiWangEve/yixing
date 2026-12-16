extends RefCounted

# The two columns are independent offers. An incompatible card is still
# inspectable, so either half of the bargain can be reconsidered first.
const INK = Color("252e29")
const MUTED = Color("67685f")
const PAPER = Color("f6f1e6")
const SHEET = Color("fffdf6")
const JADE = Color("1b604f")
const CINNABAR = Color("a43f2f")
const GOLD = Color("936625")
const RULE = Color("d3c7ae")
const QUIET = Color("87867b")
const LEFT = 44
const RIGHT = 658
const WIDTH = 578
const TOP = 155
const STEP = 150
const CARD_H = 138
const MARCH = ["一", "二", "三", "四", "五", "六", "七", "八", "九"]

static func _header(ui, g):
	ui.box(Rect2(LEFT, 24, 55, 55), CINNABAR, 6)
	ui.box(Rect2(48, 28, 47, 47), Color.TRANSPARENT, 3, Color("eec7a7"))
	ui.label("胜", Rect2(LEFT, 22, 55, 55), 32, SHEET)
	ui.label("第%s战告捷" % MARCH[g.stage - 1], Rect2(114, 14, 258, 44), 30, INK, 0)
	ui.label("%s　%d / %d 命　　战斗牌 %d　状态 %d　敌策 %d" % [
		g.role, g.lives, g.max_lives, g.collection.size(), g.passives.size(), g.edicts.size()
	], Rect2(116, 58, 340, 27), 15, MUTED, 0)
	# The three bosses use a double ring, consistent with the next-battle label.
	for i in 9:
		var p = Vector2(471 + 47 * i, 45)
		var boss = i % 3 == 2
		var taken = i < g.stage
		var col = CINNABAR if boss else JADE
		if i > 0:
			ui.draw_line(p - Vector2(30, 0), p - Vector2(17, 0), GOLD if taken else RULE, 2.0, true)
		ui.draw_circle(p, 14.0, col if taken else SHEET, true, -1.0, true)
		ui.draw_arc(p, 14.0, 0, TAU, 40, col if taken or boss else RULE, 1.2, true)
		if boss:
			ui.draw_arc(p, 17.0, 0, TAU, 40, col, 1.0, true)
		ui.label(str(i + 1), Rect2(p.x - 13, 30, 26, 29), 15, SHEET if taken else col)
		if boss:
			ui.label("决战" if i == 8 else "首领", Rect2(p.x - 23, 65, 46, 21), 13, CINNABAR)
	ui.btn(Rect2(924, 31, 194, 44), "查看牌组与敌策", "inspect")
	ui.btn(Rect2(1130, 31, 106, 44), "返回", "exit")
	ui.draw_line(Vector2(LEFT, 97), Vector2(1236, 97), RULE, 1.2)

static func _heading(ui, x: int, title: String, hint: String, color: Color):
	ui.box(Rect2(x, 116, 5, 23), color, 2)
	ui.label(title, Rect2(x + 15, 106, 138, 40), 23, color, 0)
	ui.label(hint, Rect2(x + 152, 109, WIDTH - 153, 38), 16, MUTED, 2)

static func _medallion(ui, center: Vector2, ink: Color, caption: String, unit: String):
	# A cost or a strength grade is readable at a glance even when the player
	# is inspecting a different card. Passive effects have no energy cost.
	ui.draw_circle(center + Vector2(0, 2), 30, Color("37270813"), true, -1, true)
	ui.draw_circle(center, 30, PAPER, true, -1, true)
	ui.draw_arc(center, 30, 0, TAU, 64, ink, 1.5, true)
	ui.draw_arc(center, 26, 0, TAU, 64, Color(ink, 0.56), 1.0, true)
	ui.label(caption, Rect2(center.x - 25, center.y - 24, 50, 30), 23, ink)
	ui.label(unit, Rect2(center.x - 20, center.y + 4, 40, 18), 12, ink)

static func _choice(ui, g, card_name: String, slot: int, enemy: bool, reward: String, policy: String, hovered: String):
	var c: Dictionary = g.cards[card_name]
	var x = RIGHT if enemy else LEFT
	var y = TOP + STEP * slot
	var rect = Rect2(x, y, WIDTH, CARD_H)
	var action = ("foe:" if enemy else "reward:") + card_name
	var selected = card_name == (policy if enemy else reward)
	var other = reward if enemy else policy
	var available = other.is_empty() or (g.can_pair(reward, card_name) if enemy else g.can_pair(card_name, policy))
	var accent = CINNABAR if enemy else JADE
	var stroke = RULE if available else Color("dcd4c5")
	var paper = SHEET if available else Color("eeeae1")
	if selected:
		stroke = accent
		paper = Color("fbe9df") if enemy else Color("e4f0e7")
	elif hovered == action:
		stroke = accent if available else GOLD
		paper = Color("fff8ea") if not available else SHEET
	var title_ink = accent if available else MUTED
	var border = 2 if selected or hovered == action else 1
	ui.box(Rect2(x, y + 3, WIDTH, CARD_H), Color("4a30110c"), 10)
	ui.box(rect, paper, 10, stroke, border)
	if selected:
		ui.box(Rect2(x + 1, y + 15, 5, CARD_H - 30), accent, 2)
	ui.zone(rect, action)
	var passive = c.kind == "状态牌"
	var marker = str(c.risk) if enemy else ("常" if passive else str(c.cost))
	_medallion(ui, Vector2(x + 47, y + 66), title_ink, marker, "策" if enemy else ("驻" if passive else "气"))
	ui.label(card_name, Rect2(x + 91, y + 10, 170, 36), 24, title_ink, 0)
	var mark = ""
	if enemy:
		var previous: int = g.edicts.count(card_name)
		mark = "再叠一层 · 共%d层" % (previous + 1) if previous else "下战起生效"
	else:
		mark = c.grade + " · " + c.kind
	ui.label(mark, Rect2(x + 233, y + 12, 156, 35), 16, MUTED, 0)
	if selected:
		ui.box(Rect2(x + WIDTH - 93, y + 11, 75, 34), accent, 5)
		ui.label("已选", Rect2(x + WIDTH - 93, y + 11, 75, 34), 17, SHEET)
	elif not available:
		ui.label("等级不符", Rect2(x + 401, y + 10, 157, 36), 16, GOLD, 2)
	elif not enemy:
		var need = {"普通": "可配任意敌策", "稀有": "需中或重敌策", "传说": "需重敌策"}.get(c.grade, "")
		ui.label(str(need), Rect2(x + 395, y + 10, 163, 36), 15, GOLD, 2)
	elif not reward.is_empty():
		ui.label("可搭配", Rect2(x + 401, y + 10, 157, 36), 15, JADE, 2)
	ui.draw_line(Vector2(x + 91, y + 51), Vector2(x + WIDTH - 20, y + 51), Color(stroke, 0.64), 1.0)
	ui.wrap_text(c.effect, Rect2(x + 91, y + 58, WIDTH - 109, 76), 18, INK if available else MUTED, 3)

static func _alternatives(ui, g, reward: String, hovered: String):
	for i in 3:
		var rect = Rect2(LEFT + i * 196, 609, 186, 50)
		var option: String = ["回血", "删牌", "放弃"][i]
		var code = "reward:" + option
		var chosen = reward == option
		var disabled = (i == 0 and g.lives >= g.max_lives) or (i == 1 and g.collection.size() <= 3)
		var caption: String = ["回血 · 已满" if disabled else "回复 1 命", "删牌 · 最少3张" if disabled else "删除 1 张牌", "放弃奖励"][i]
		var paper = Color("e9e4d9") if disabled else (JADE if chosen else SHEET)
		ui.box(rect, paper, 7, JADE if (chosen or code == hovered) and not disabled else RULE)
		ui.label(caption, rect, 18, QUIET if disabled else (SHEET if chosen else JADE))
		if not disabled:
			ui.zone(rect, code)
	ui.label("普通可配任意敌策　·　稀有需中或重　·　传说需重", Rect2(RIGHT, 608, WIDTH, 29), 17, CINNABAR, 0)
	ui.label("回血、删牌或放弃奖励，仍须选一条敌策。", Rect2(RIGHT, 635, WIDTH, 26), 16, MUTED, 0)

static func _remove_choices(ui, g, remove: int, hovered: String):
	ui.label("选择要从本次远征中删除的牌", Rect2(LEFT, 667, 752, 28), 17, JADE, 0)
	ui.label("至少保留 3 张牌，其中 1 张须能攻击", Rect2(798, 667, 438, 28), 15, MUTED, 2)
	var cols = maxi(7, ceili(g.collection.size() * 0.5))
	var width = floori(1200.0 / cols)
	# Removal is compatible with every policy. Test against one offered policy
	# so the engine also protects the last attack before the player picks a foe.
	var first_foe: String = g.foes[0] if not g.foes.is_empty() else ""
	for i in g.collection.size():
		var name: String = g.collection[i]
		var rect = Rect2(LEFT + (i % cols) * width, 703 + floori(float(i) / cols) * 48, width - 8, 41)
		if not g.can_claim("删牌", first_foe, i):
			ui.box(rect, Color("e9e4d9"), 6, RULE)
			ui.label(name + " · 保留", rect, 16, MUTED)
			continue
		var code = "remove:" + str(i)
		var fill = CINNABAR if i == remove else SHEET
		ui.box(rect, fill, 6, CINNABAR if code == hovered or i == remove else RULE)
		ui.label(name + "  " + str(g.cards[name].cost) + "气", rect, 16, SHEET if i == remove else INK)
		ui.zone(rect, code)

static func _explain(ui, g, reward: String, policy: String, hovered: String):
	var focus = ""
	if hovered.begins_with("reward:") or hovered.begins_with("foe:"):
		focus = hovered.get_slice(":", 1)
	if not g.cards.has(focus):
		focus = reward if g.cards.has(reward) else policy
	var header = "战后整备"
	var tip = "左右各选一项，次序不限。战斗牌加入牌组，状态牌从下一战起自动生效。选择的敌策会持续到本次远征结束。"
	if g.cards.has(focus):
		var c: Dictionary = g.cards[focus]
		header = focus + "　·　" + str(c.kind)
		tip = str(c.detail).get_slice("\n", 0)
		if tip.is_empty():
			tip = str(c.effect)
		if c.kind == "状态牌":
			header += "　　自动生效，不进入抽牌堆"
		elif c.kind == "敌策" and c.cap > 1:
			header += "　　已选 %d 次，最多 %d 次" % [g.edicts.count(focus), c.cap]
	ui.box(Rect2(LEFT, 678, 1192, 116), Color("ede7d8"), 8)
	ui.label(header, Rect2(64, 687, 1140, 28), 18, GOLD, 0)
	ui.wrap_text(tip, Rect2(64, 720, 1140, 68), 16, INK, 3)

static func paint(ui, g, reward: String, policy: String, remove: int, hovered: String):
	ui.draw_rect(Rect2(0, 0, 1280, 940), PAPER)
	_header(ui, g)
	_heading(ui, LEFT, "我方奖励", "选择一张牌，或改选下方的整备方式", JADE)
	_heading(ui, RIGHT, "敌方策略", "必选一条　·　持续至本次远征结束", CINNABAR)
	for enemy in [false, true]:
		var options: Array = g.foes if enemy else g.offers
		for i in mini(options.size(), 3):
			_choice(ui, g, options[i], i, enemy, reward, policy, hovered)
	_alternatives(ui, g, reward, hovered)
	if reward == "删牌":
		_remove_choices(ui, g, remove, hovered)
	else:
		_explain(ui, g, reward, policy, hovered)
	ui.draw_line(Vector2(LEFT, 811), Vector2(1236, 811), RULE, 1.2)
	var left = reward if not reward.is_empty() else "未选择"
	if reward == "删牌":
		left = "删除「%s」" % g.collection[remove] if remove >= 0 and remove < g.collection.size() else "请选择要删除的牌"
	elif reward == "回血":
		left = "回血至 %d 命" % mini(g.lives + 1, g.max_lives)
	elif reward == "放弃":
		left = "放弃奖励"
	ui.label("我方　" + left, Rect2(LEFT, 828, 410, 40), 22, JADE, 0)
	ui.label("敌方　" + (policy if not policy.is_empty() else "未选择"), Rect2(460, 828, 375, 40), 22, CINNABAR, 0)
	var next: int = g.stage + 1
	var boss = "决战" if next == 9 else ("首领" if next % 3 == 0 else "")
	var next_label = "第%s战%s" % [MARCH[next - 1], " · " + boss if not boss.is_empty() else ""]
	var valid: bool = g.can_claim(reward, policy, remove)
	var hint = "确认后进入" + next_label + "，生命与构筑一同保留。"
	if reward.is_empty():
		hint = "选择一张我方奖励，或回血、删牌、放弃。"
	elif reward == "删牌" and (remove < 0 or remove >= g.collection.size()):
		hint = "请在上方点选要永久移出本次远征的牌。"
	elif policy.is_empty():
		hint = "请选择一条可搭配的敌策。"
	elif not valid:
		hint = "当前组合无法出战，请更换奖励或敌策。"
	ui.label(hint, Rect2(LEFT, 876, 843, 30), 16, MUTED, 0)
	ui.btn(Rect2(900, 835, 336, 66), "确认并进入" + next_label, "claim", true, valid)
