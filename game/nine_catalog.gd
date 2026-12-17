extends "res://card_picker.gd"
## 沿用原图鉴的卡面、滚动视口、详情和输入。九战只替换分类、数据来源和试演入口。
const TABS = ["我的牌组", "战斗牌", "状态牌", "敌策"]
const PILES = ["牌组", "手牌", "抽牌堆", "弃牌堆", "状态", "敌策"]
const ROLES = ["通用", "将", "马", "炮车"]
var pile = 0

func open_catalog():
	if active: return
	open("catalog", "九战 · 卡牌图鉴", [], Callable(), Callable())
	set_catalog_tab(1 if game.g.phase == "start" else 0)

func _piles() -> Array:
	var run = game.g
	if run.phase == "start": return [run.starting(run.role)]
	return [run.collection, run.hand, run.deck, run.discard, run.passives, run.edicts]

# Enemy windows are reward rounds, not the battles in which the units
# first appear. Read the eligible rounds from the same data as the draw.
func _window(c: Dictionary, full: bool = false) -> String:
	if c.stages.is_empty(): return "仅供试演"
	if not full: return "第%d战后%s" % [c.stages.front(), "起" if c.stages.size() > 1 else ""]
	return "第%s战后" % "、".join(c.stages.map(func(stage): return str(stage)))

func _caption(c: Dictionary) -> String:
	if c.kind == "敌策": return "%s策 · %s" % [c.risk,_window(c)]
	return c.role + " · " + c.grade

func _entry(id: String) -> Dictionary:
	var c: Dictionary = game.g.cards[id]
	return {"id": id, "data": game.descriptions.data(id), "source": _caption(c), "upgrade_id": ""}

func set_catalog_tab(index: int):
	if not active or action != "catalog" or index < 0 or index >= TABS.size(): return
	catalog_tab = index
	pile = 0
	_load_cards()

func _load_cards():
	var run = game.g
	var cards: Array
	if catalog_tab == 0:
		cards = _piles()[pile].duplicate()
		# 只展示抽牌堆里的牌，不能泄露顺序，也不能重排实战牌库。
		if pile == 2: cards.sort()
	else:
		cards = run.cards.keys().filter(func(n): return run.cards[n].kind == TABS[catalog_tab])
		cards.sort_custom(func(a,b):
			var left: Dictionary = run.cards[a]
			var right: Dictionary = run.cards[b]
			if left.kind == "敌策":
				var a_first = 99 if left.stages.is_empty() else left.stages.front()
				var b_first = 99 if right.stages.is_empty() else right.stages.front()
				if a_first != b_first: return a_first < b_first
			if left.role != right.role:
				return ROLES.find(left.role) < ROLES.find(right.role)
			return a < b)
	catalog_entries = cards.map(_entry)
	indices = range(cards.size())
	selected = -1
	catalog_detail = false
	catalog_upgraded = false
	catalog_grid_scroll = 0.0
	scroll_y = 0.0
	pointer = -2
	dragged = false
	refresh()

func catalog_tab_rect(index: int) -> Rect2:
	if index < 0 or index >= TABS.size(): return Rect2()
	var width = (game.ui_size.x - 48 - 8 * (TABS.size() - 1)) / TABS.size()
	return Rect2(24 + index * (width + 8), 92, width, 44)

func pile_rect(index: int) -> Rect2:
	var step = minf(142.0, (game.ui_size.x - 40) / PILES.size())
	return Rect2(24 + index * step, 51, step - 8, 34)

func trial_rect() -> Rect2:
	return catalog_variant_rect()

func trial_available() -> bool:
	if not valid_context() or not catalog_detail or game.g.phase != "start": return false
	var card = game.g.cards.get(catalog_id(), {})
	return game.g.CATALOG.WORKSHOP.has(card.get("id",""))

func tap(pos: Vector2):
	if trial_available() and trial_rect().has_point(pos):
		var id = catalog_id()
		close()
		game._trial(id)
		return
	if catalog_tab == 0 and game.g.phase != "start" and not catalog_detail:
		for i in PILES.size():
			if pile_rect(i).has_point(pos):
				pile = i
				_load_cards()
				return
	super.tap(pos)

func description() -> String:
	if catalog_detail:
		var c: Dictionary = game.g.cards[catalog_id()]
		if c.kind == "敌策": return "%s策 · %s · 最多%d层" % [c.risk,_window(c,true),c.cap]
		if c.grade == "基础": return c.role + " · 每回合的免费步"
		if c.grade == "衍生": return "临时牌 · 不进入奖励池"
		var roles = []
		for role in game.g.ROLES:
			if c.pool[role][1] > 0: roles.append(role)
		var source = "初始牌" if roles.is_empty() else "奖励 · " + ("全职业" if roles.size() == 3 else "、".join(roles))
		return "%s · %s" % [_caption(c),source]
	if catalog_tab == 0: return "%s · 初始牌组 · %d 张" % [game.g.role,indices.size()]
	if catalog_tab == 3: return "敌策 · %d 张 · 选中后持续至本局结束" % indices.size()
	return "%s · %d 张 · 点选查看完整效果" % [TABS[catalog_tab],indices.size()]

func _draw_catalog():
	game.draw_rect(Rect2(Vector2.ZERO,game.ui_size),game.THEME.BACKGROUND)
	game.text_at(Vector2(24,42),title,26,game.THEME.HEADING)
	if catalog_tab == 0 and game.g.phase != "start" and not catalog_detail:
		var piles = _piles()
		for i in PILES.size():
			var rect = pile_rect(i)
			game.rewardui._button(rect,PILES[i] + " " + str(piles[i].size()))
			if i == pile: game.draw_rect(rect.grow(-2),Palette.ACCENT,false,2)
		if indices.is_empty():
			game.text_at(grid_rect().position + Vector2(0,32),"暂无卡牌",18,game.THEME.LIGHT)
	else:
		game.text_at(Vector2(24,76),description(),17,game.THEME.LIGHT)
	for i in TABS.size():
		var rect = catalog_tab_rect(i)
		game.rewardui._button(rect,TABS[i])
		if i == catalog_tab: game.draw_rect(rect.grow(-2),Palette.ACCENT,false,2)
	game.rewardui._button(cancel_rect(),"返回")
	if catalog_detail:
		game.rewardui._button(catalog_back_rect(),"返回列表")
		if trial_available(): game.rewardui._button(trial_rect(),"单牌试演")
	else:
		var tip = "进入详情可单牌试演" if game.g.phase == "start" else "仅供浏览，不改变牌组"
		game.text_at(Vector2(172,game.ui_size.y - 35),tip,17,game.THEME.LIGHT)
	_draw_scrollbar()
