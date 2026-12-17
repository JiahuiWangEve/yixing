extends "res://reward_choice.gd"
## Each column is a single purchase. Only non-card choices let the player
## select an edict independently. Both halves always read the same slot.
const ALTERNATIVES = ["回血", "删牌", "放弃"]
var alternative = ""
var remove = -1
var _formations = {}

func reset():
	super.reset()
	alternative = ""
	remove = -1
	_formations.clear()

func reward() -> String:
	if alternative != "": return alternative
	return game.g.offers[selected] if selected >= 0 and selected < game.g.offers.size() else ""

func policy() -> String:
	return game.g.foes[selected] if selected >= 0 and selected < game.g.foes.size() else ""

func _can_remove(i: int) -> bool:
	return not game.g.foes.is_empty() and game.g.can_claim("删牌", game.g.foes[0], i)

func _enabled(i: int) -> bool:
	match ALTERNATIVES[i]:
		"回血": return game.g.lives < game.g.max_lives
		"删牌": return game.g.collection.size() > 3 and range(game.g.collection.size()).any(_can_remove)
	return true

func _portrait() -> bool:
	return game.mobile_layout and not game.compact_landscape

# Keep the original horizontal rhythm of the reward cards. On a narrow
# screen both halves of a pair must still be visible at the same time.
func add_rect(i: int) -> Rect2:
	if _portrait():
		var h = clampf(floorf((game.ui_size.y - 328) / 2), 166, 244)
		return Rect2(12 + i * 155, 89, 146, h)
	var r = super.add_rect(i)
	r.position.y = 75 if game.compact_landscape else 130
	r.size.y = 132 if game.compact_landscape else 210
	return r

func foe_rect(i: int) -> Rect2:
	var r = add_rect(i)
	r.position.y = r.end.y + (26 if game.mobile_layout else 38)
	return r

func choice_rect(i: int) -> Rect2:
	var r = foe_rect(i)
	r.position.y = r.end.y + (14 if game.mobile_layout else 32)
	r.size.y = 41 if game.mobile_layout else 50
	return r

func catalog_rect() -> Rect2:
	var x = add_rect(2).end.x
	var w = 66 if _portrait() else 144
	return Rect2(x - w * 2 - 10, 8 if game.mobile_layout else 24, w, 38 if game.mobile_layout else 46)

func reroll_rect() -> Rect2:
	var r = catalog_rect()
	r.size.x = 130 if _portrait() else 168
	r.position.x -= r.size.x + 10
	return r

func home_rect() -> Rect2:
	var r = catalog_rect()
	r.position.x = r.end.x + 10
	return r

func confirm_rect() -> Rect2:
	var r = super.confirm_rect()
	r.position.y = game.ui_size.y - (58 if game.mobile_layout else 99)
	r.size.y = 45 if game.mobile_layout else 58
	r.size.x = 184 if _portrait() else (264 if game.compact_landscape else 304)
	r.position.x = add_rect(2).end.x - r.size.x
	return r

func _detail_rect() -> Rect2:
	var x = choice_rect(0).position.x
	var y = choice_rect(0).end.y + (7 if game.mobile_layout else 18)
	return Rect2(x, y, choice_rect(2).end.x - x, confirm_rect().position.y - y - (8 if game.mobile_layout else 22))

# All fourteen possible removals fit on desktop. Shorter viewports use the
# final cell to cycle through the same list without moving the edict cards.
func _columns() -> int:
	return 4 if _portrait() else 7

func _slots() -> int:
	return _columns() * (1 if game.compact_landscape else 2)

func _capacity() -> int:
	return _slots() - int(game.g.collection.size() > _slots())

func _slot_rect(i: int) -> Rect2:
	var area = _detail_rect()
	var w = (area.size.x + 5) / _columns()
	var h = minf(54, (area.size.y + 4) / (1 if game.compact_landscape else 2))
	return Rect2(area.position + Vector2(i % _columns() * w, floori(float(i) / _columns()) * h), Vector2(w - 5, h - 4))

func remove_rect(i: int) -> Rect2:
	# Rotating the viewport can eliminate the current page.
	var capacity = _capacity()
	var current = mini(page, maxi(0, ceili(float(game.g.collection.size()) / capacity) - 1))
	var offset = i - current * capacity
	if offset < 0 or offset >= _capacity(): return Rect2()
	return _slot_rect(offset)

func _page_rect() -> Rect2:
	return _slot_rect(_slots() - 1) if game.g.collection.size() > _slots() else Rect2()

func _can_choose() -> bool:
	return game.screen == "game" and game.phase == "reward" and game.g.phase == "reward" \
		and game.input_lock <= 0 and game.navigation_lock <= 0 \
		and not game.card_picker.active and not game.presentation.active()

# Both the R shortcut and the button use the same gate and commit path.
func reroll() -> bool:
	if not _can_choose() or not game.g.reroll(): return false
	reset()
	game._sync(false)
	game._save()
	game.queue_redraw()
	return true

func click(pos: Vector2):
	if not _can_choose(): return
	if reroll_rect().has_point(pos):
		reroll()
		return
	if home_rect().has_point(pos):
		game.show_home()
		return
	if catalog_rect().has_point(pos):
		game.open_catalog()
		return
	if confirm_rect().has_point(pos):
		if game.g.claim(reward(), policy(), remove):
			reset()
			game.nine_claimed()
		return
	game.queue_redraw()
	for i in game.g.offers.size():
		if add_rect(i).has_point(pos) or (alternative == "" and add_rect(i).merge(foe_rect(i)).has_point(pos)):
			reset()
			selected = i
			return
		if foe_rect(i).has_point(pos):
			selected = i
			return
	for i in ALTERNATIVES.size():
		if not choice_rect(i).has_point(pos): continue
		if _enabled(i):
			var previous = alternative
			reset()
			if previous != ALTERNATIVES[i]: alternative = ALTERNATIVES[i]
		return
	if alternative != "删牌": return
	if _page_rect().has_point(pos):
		page = (page + 1) % ceili(float(game.g.collection.size()) / _capacity())
		return
	for i in game.g.collection.size():
		if remove_rect(i).has_point(pos) and _can_remove(i):
			remove = i
			return

func _formation(name: String) -> Vector2i:
	# Use the actual opening position. Reinforcements due later in battle
	# should never show as extra starting pieces here.
	var g = game.g
	if not _formations.has(name):
		var edicts = g.edicts + [name]
		var units = g.army.Formation.new().build(g.stage + 1, edicts)
		_formations[name] = Vector2i(units.size(), g.army.Formation.opening_hp(g.stage + 1, edicts, units))
	return _formations[name]

func _data(name: String) -> Array:
	# Use the same face as the catalog without temporary combat reductions.
	# Hover details are shown below so the short effect stays visible.
	var data = game.descriptions.data(name).slice(0, 4)
	# A final full stop otherwise wraps to its own line on several faces.
	data[2] = str(data[2]).trim_suffix("。")
	var c = game.g.cards[name]
	if c.kind == "敌策":
		data[3] = "敌策 · " + c.type
		if name == "坚城":
			data[2] += "\n下战敌将 %d 命" % _formation(name).y
		elif name == "百战之师":
			data[2] += "\n开局全军共加 %d 命" % _formation(name).x
	else:
		data[3] = c.grade + " · " + ("状态" if c.kind == "状态牌" else c.type)
	return data

func _center(rect: Rect2, label: String, size: int, color: Color):
	var w = game.FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	game.text_at(rect.get_center() + Vector2(-w * 0.5, size * 0.36), label, size, color)

func _preview(r: Rect2, name: String, enemy: bool, alpha: float):
	var g = game.g
	var text = "加入牌组 · 已有 %d 张" % g.collection.count(name)
	if enemy:
		var army = _formation(name)
		text = "下战开局 %d 子 · 敌将 %d 命" % [army.x, army.y]
	elif g.cards[name].kind == "状态牌":
		text = "常驻生效 · 不占手牌"
	var line = Rect2(r.position.x + 14, r.end.y - 41, r.size.x - 28, 1)
	game.draw_rect(line, Color(Palette.BORDER, alpha))
	_center(Rect2(line.position, Vector2(line.size.x, 40)), text, 16, Color(Palette.ACCENT if enemy else Palette.LEGAL, alpha))

func _pair(i: int):
	var top = add_rect(i)
	var bottom = foe_rect(i)
	var together = alternative == ""
	var over_top = top.has_point(game.mouse_pos)
	var over_bottom = bottom.has_point(game.mouse_pos)
	var active = selected == i
	var hot = top.merge(bottom).has_point(game.mouse_pos)
	var link = Rect2(top.position.x, top.end.y, top.size.x, bottom.position.y - top.end.y)
	var color = Palette.ACCENT if active else (Palette.LEGAL if hot else Palette.INK_SECONDARY)
	if together:
		var outline = top.merge(bottom).grow(4 if game.mobile_layout else 8)
		game.panel(outline, Palette.HAND, color if active or hot else Palette.BORDER)
	var text = ("已选此组" if active else "绑定敌策") if together else ("已选敌策" if active else "可选敌策")
	_center(link, text, 14 if game.mobile_layout else 17, color)
	for enemy in [false, true]:
		var r = bottom if enemy else top
		var name = game.g.foes[i] if enemy else game.g.offers[i]
		var transform = Transform2D(Vector2(r.size.x / face.LOCAL_SIZE.x, 0), Vector2(0, r.size.y / face.LOCAL_SIZE.y), r.position)
		var alpha = 0.6 if not enemy and not together and not over_top else 1.0
		var focus = hot if together else (over_bottom if enemy else over_top)
		face.draw_data(game, _data(name), false, transform, alpha, focus, active and (together or enemy))
		if not game.mobile_layout: _preview(r, name, enemy, alpha)
		if enemy and game.g.count(name) > 0:
			var tag = "×%d" % (game.g.count(name) + 1)
			game.text_at(r.position + Vector2(r.size.x - 34, 23), tag, 14, Palette.ACCENT)

func _heading():
	var x = add_rect(0).position.x
	var g = game.g
	var heading = "第 %d 战" % g.stage if _portrait() else "破阵成功 · 第 %d 战" % g.stage
	game.text_at(Vector2(x, 35 if game.mobile_layout else 56), heading, 22 if game.mobile_layout else 28, game.THEME.HEADING)
	var roll = reroll_rect()
	var w = 86 if _portrait() else 123
	var health = Rect2(roll.position - Vector2(w + 5, 0), Vector2(w, roll.size.y))
	_center(health, "生命 %d/%d" % [g.lives, g.max_lives], 16 if game.mobile_layout else 19, Palette.INK)
	var hint = "选牌即接受同列敌策" if _portrait() else "选一列，获得奖励并接受同列敌策。敌策持续至本局结束。"
	if alternative != "": hint = "下排任选一条敌策" if _portrait() else "请在下排任选一条敌策。点上排可改回取牌。"
	var size = 15 if _portrait() else 17
	var y = 65 if game.mobile_layout else 97
	game.text_at(Vector2(x, y), g.reward_theme(), size, Palette.LEGAL)
	game.text_at(Vector2(x + size * 5, y), hint, size, game.THEME.LIGHT)
	var tally = ("" if _portrait() else "免费不限次 · ") + "已重抽 %d 次" % g.rerolls
	var width = game.FONT.get_string_size(tally, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	game.text_at(Vector2(home_rect().end.x - width, y), tally, size, Palette.INK_SECONDARY)
	game.panel(roll, Palette.HAND if roll.has_point(game.mouse_pos) else Palette.SURFACE, Palette.LEGAL)
	_center(roll, "免费重 Roll" if _portrait() else "重 Roll  [R]", 17 if game.mobile_layout else 20, Palette.LEGAL)
	_button(catalog_rect(), "牌组" if _portrait() else "牌组与敌策")
	_button(home_rect(), "选将" if _portrait() else "返回选将")

func _draw_alternatives():
	var g = game.g
	var labels = ["回复 1 命" if g.lives < g.max_lives else "生命已满", "删牌", "跳过奖励"]
	for i in ALTERNATIVES.size():
		var r = choice_rect(i)
		if alternative == ALTERNATIVES[i]:
			game.panel(r, Palette.HAND, Palette.ACCENT)
			_center(r, labels[i], 17 if game.mobile_layout else 20, Palette.ACCENT)
		else:
			_button(r, labels[i], _enabled(i))

func _removals():
	for i in game.g.collection.size():
		var r = remove_rect(i)
		if not r.has_area(): continue
		if i == remove:
			game.panel(r, Palette.HAND, Palette.ACCENT)
			_center(r, game.g.collection[i], 16, Palette.ACCENT)
		else:
			_button(r, game.g.collection[i], _can_remove(i))
	if _page_rect().has_area():
		_button(_page_rect(), "换一页")

func _distribution():
	# All three offers count on every roll, including the initial deal.
	var r = _detail_rect()
	var rounds = game.g.rerolls + 1
	var total = rounds * 3
	var size = 14 if _portrait() else (16 if game.compact_landscape else 18)
	if not game.mobile_layout: game.panel(r, Palette.SURFACE, Palette.BORDER)
	var h = 22 if game.mobile_layout else 44
	var y = r.get_center().y - h
	var x = r.position.x
	if _portrait():
		y = r.get_center().y - h * 0.5
		_center(Rect2(x, y - h, r.size.x, h), "本战抽样 %d 次 · 共 %d 组" % [rounds,total], size, Palette.INK_SECONDARY)
	else:
		var summary = Rect2(x, y, 168, h)
		_center(summary, "本战抽样 %d 次" % rounds, size, Palette.INK)
		summary.position.y += h
		_center(summary, "共 %d 组" % total, size, Palette.INK_SECONDARY)
		x += summary.size.x
		game.draw_rect(Rect2(x, y + 3, 1, h * 2 - 6), Palette.BORDER)
	var labels = [["普通","稀有","传说"], ["轻","中","重"]]
	var tag = 55 if _portrait() else 92
	var w = (r.end.x - x - tag) / 3.0
	for row in 2:
		var line = y + row * h
		_center(Rect2(x, line, tag, h), "我方" if row == 0 else "敌策", size, Palette.LEGAL if row == 0 else Palette.ACCENT)
		for i in 3:
			var label = labels[row][i]
			var count = game.g.roll_stats.get(label, 0)
			var text = "%s %d张" % [label, count]
			var ratio = "  %.1f%%" % (100.0 * count / total)
			if game.FONT.get_string_size(text + ratio, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= w - 8:
				text += ratio
			_center(Rect2(x + tag + i*w, line, w, h), text, size, Palette.INK)

func _detail():
	if alternative == "删牌":
		_removals()
		return
	var name = reward() if alternative == "" else policy()
	for i in game.g.offers.size():
		if add_rect(i).has_point(game.mouse_pos): name = game.g.offers[i]
		if foe_rect(i).has_point(game.mouse_pos): name = game.g.foes[i]
	if name == "" or reroll_rect().has_point(game.mouse_pos):
		_distribution()
		return
	var c = game.g.cards[name]
	var info = str(c.detail)
	if info == "": info = c.effect
	var tip = "「%s」%s" % [name, info]
	var r = _detail_rect()
	if not game.mobile_layout:
		game.panel(r, Palette.SURFACE, Palette.BORDER)
		r = r.grow(-18)
	game.wrapped_text(tip, r, 14 if _portrait() else (15 if game.mobile_layout else 18), Palette.INK_SECONDARY)

func _footer():
	var g = game.g
	var next = g.stage + 1
	var label = "确认进入第 %d 战" % next
	if next % 3 == 0: label += " · 首领" if not _portrait() else ""
	var message = "请选择一组奖励" if game.mobile_layout else "选一组奖励，或回血、删牌、跳过后任选敌策"
	if alternative == "删牌" and remove < 0:
		message = "选择要删除的牌"
	elif alternative != "" and selected < 0:
		message = "请选择一条敌策"
	elif selected >= 0:
		var own = reward()
		if own == "删牌": own = "删" + str(g.collection[remove])
		if own == "放弃": own = "跳过"
		message = "我方 %s　敌方 %s" % [own, policy()]
	var r = confirm_rect()
	var x = add_rect(0).position.x
	game.text_at(Vector2(x, r.get_center().y + 6), message, 16 if _portrait() else 19, Palette.INK)
	_button(r, label, g.can_claim(reward(), policy(), remove), true)

func draw():
	game.draw_rect(Rect2(Vector2.ZERO, game.ui_size), Palette.PAPER)
	_heading()
	for i in game.g.offers.size(): _pair(i)
	_draw_alternatives()
	_detail()
	_footer()
