extends SceneTree
## Drive the original reward control's geometry and card renderer with the
## nine-battle run, without reading or writing a user save.
const Run = preload("res://nine_run.gd")
const View = preload("res://nine_reward_view.gd")

class Host extends "res://main.gd":
	var g = Run.new()
	var claimed = 0
	var inspected = false
	var went_home = false
	var painted = 0
	var saved = {}
	var saves = 0

	func _ready():
		add_child(audio_system)
		descriptions = preload("res://nine_description.gd").new(self)
		screen = "game"
		rewardui = View.new(self)

	func _process(_delta): pass

	func _draw():
		if g.phase == "reward":
			rewardui.draw()
			painted += 1

	func nine_claimed():
		claimed += 1
		phase = "play"

	func _sync(_new_step: bool):
		rewards = g.offers.duplicate()

	func _save():
		saved = g.snapshot()
		saves += 1

	func open_catalog(): inspected = true
	func show_home(): went_home = true

var host = Host.new()
var view
var g = host.g
var checks = 0
var failures = 0

func check(ok: bool, what: String):
	checks += 1
	if not ok:
		failures += 1
		push_error("nine_reward: "+what)

func fixture(role: String, seed_id: int, stage: int):
	g.start(role, seed_id)
	g.stage = stage
	g.phase = "reward"
	g.roll()
	host.phase = "reward"
	host.rewards = g.offers.duplicate()
	host.input_lock = 0
	host.navigation_lock = 0
	view.reset()

func tap(r: Rect2):
	check(r.has_area(), "empty action rectangle")
	host.mouse_pos = r.get_center()
	view.click(host.mouse_pos)

func layout():
	var surface = Rect2(Vector2.ZERO, host.ui_size)
	var hits = [view.catalog_rect(), view.home_rect(), view.confirm_rect(), view.reroll_rect()]
	for i in 3: hits.append_array([view.add_rect(i), view.foe_rect(i), view.choice_rect(i)])
	for i in hits.size():
		check(surface.encloses(hits[i]), "out of viewport "+str(hits[i]))
		for j in i: check(not hits[i].intersects(hits[j]), "overlapping click targets")
	for card in g.cards:
		var c = g.cards[card]
		if not c.pool.values().any(func(pair): return pair[1] > 0): continue
		var data = view._data(card)
		var size = view.add_rect(0).size
		for focus in [true, false]:
			var layout_info = view.face.text_layout(data, size, focus, false)
			check(layout_info.complete, "clipped "+card+" "+str(size))
			if not host.mobile_layout:
				var bottom = layout_info.start_y + (layout_info.lines.size() - 1) * layout_info.line_height
				check(bottom + 5 < size.y - 41, "overlap with preview "+card)
		if card == "坚城": check("8 命" in data[2], "preview next enemy general")
		if card == "百战之师": check("6 命" in data[2], "preview enemy army life gain")
		if c.kind == "战斗牌": check(data[1] == c.cost, "base cost")

func pairs(role: String, stage: int):
	for i in 3:
		fixture(role, 7 + i, stage)
		var snapshot = g.snapshot()
		tap(view.confirm_rect())
		check(g.snapshot() == snapshot, "nothing selected")
		tap(view.add_rect((i + 1) % 3))
		check(view.reward() == g.offers[(i + 1) % 3] and view.policy() == g.foes[(i + 1) % 3], "click reward picks edict")
		tap(view.foe_rect(i))
		var offer = g.offers[i]
		var edict = g.foes[i]
		var forecast = view._formation(edict)
		check(view.reward() == offer and view.policy() == edict, "click edict changes the whole pair")
		check(g.snapshot() == snapshot, "selection changes game")
		var count = g.collection.count(offer)
		var done = host.claimed
		tap(view.confirm_rect())
		tap(view.confirm_rect())
		check(host.claimed == done + 1 and g.stage == stage + 1 and g.edicts == [edict], "double click")
		var general = g.enemies.filter(func(e): return e.kind == "g").front()
		check(g.enemies.size() == forecast.x and general.hp == forecast.y, "opening preview matches real formation")
		check(g.passives == [offer] if g.cards[offer].kind == "状态牌" else g.collection.count(offer) == count + 1, "granted bound reward")

func alternatives():
	for choice in 3:
		for i in 3:
			fixture("将", 19, 1)
			g.lives -= 1
			var before = g.snapshot()
			tap(view.add_rect((i+1)%3))
			tap(view.choice_rect(choice))
			check(view.selected == -1 and view.policy() == "", "cleared old pair")
			tap(view.confirm_rect())
			check(g.snapshot() == before, "alternative without edict")
			tap(view.foe_rect(i))
			if choice == 1:
				tap(view.confirm_rect())
				check(g.snapshot() == before, "delete without a target")
				tap(view.remove_rect(0))
			check(view.reward() == view.ALTERNATIVES[choice] and view.policy() == g.foes[i], "free choice of edict")
			tap(view.confirm_rect())
			check(g.edicts == [before.foes[i]], "apply edict only once")
			check(g.lives == before.lives + int(choice == 0), "heal")
			check(g.collection == before.collection.slice(int(choice == 1)), "remove exactly one")
	fixture("马", 1, 2)
	tap(view.choice_rect(0))
	check(view.alternative == "", "cannot heal at full life")
	tap(view.choice_rect(2))
	tap(view.foe_rect(1))
	tap(view.add_rect(2))
	check(view.alternative == "" and view.policy() == g.foes[2] and view.reward() == g.offers[2], "switch back to pair")
	tap(view.catalog_rect())
	tap(view.home_rect())
	check(host.inspected and host.went_home, "header buttons")

func reroll_checks():
	fixture("将", 71, 3)
	var before = g.snapshot()
	var saves = host.saves
	host.input_lock = 1
	tap(view.reroll_rect())
	host.input_lock = 0
	host.navigation_lock = 1
	check(not view.reroll(), "navigation locked")
	host.navigation_lock = 0
	host.presentation.victory()
	check(not view.reroll(), "victory seal blocks quick reroll")
	host.presentation.clear()
	host.card_picker.active = true
	check(not view.reroll(), "no reroll behind the deck")
	host.card_picker.active = false
	check(before == g.snapshot() and host.saves == saves, "blocked rerolls leave the seed alone")
	var tally = {}
	for n in g.offers + g.foes:
		var key = g.cards[n].risk if n in g.foes else g.cards[n].grade
		tally[key] = tally.get(key, 0) + 1
	for i in 12:
		tap(view.add_rect(i % 3))
		if i % 2 == 0:
			tap(view.choice_rect(1))
			tap(view.remove_rect(0))
			tap(view.foe_rect(i % 3))
		view._formation(view.policy())
		if i % 2 == 0:
			tap(view.reroll_rect())
		else:
			check(view.reroll(), "same entry for shortcut")
		check(view.reward().is_empty() and view.policy().is_empty() and view.remove == -1 and view.page == 0, "selection reset")
		check(view._formations.is_empty() and host.rewards == g.offers, "new preview and reward faces")
		check(g.rerolls == i + 1 and host.saves == saves + i + 1 and host.saved == g.snapshot(), "committed and saved once")
		check(g.lives == before.lives and g.collection == before.collection and g.edicts == before.edicts and g.passives == before.passives, "free redraw never claims")
		for n in g.offers + g.foes:
			var key = g.cards[n].risk if n in g.foes else g.cards[n].grade
			tally[key] = tally.get(key, 0) + 1
		for key in ["普通", "稀有", "传说", "轻", "中", "重"]:
			check(g.roll_stats.get(key, 0) == tally.get(key, 0), "sample count "+key)
		tap(view.confirm_rect())
		check(g.phase == "reward", "cannot confirm stale choice")
	var latest = g.foes[2]
	tap(view.foe_rect(2))
	tap(view.confirm_rect())
	check(g.edicts == [latest] and g.stage == 4, "only new choices apply")
	check(not view.reroll() and g.rerolls == 0, "no rerolls outside rewards")

func removal_pages():
	fixture("将", 5, 8)
	g.collection = ["短剑"]
	for i in 13: g.collection.append("车行")
	tap(view.choice_rect(1))
	tap(view.remove_rect(0))
	check(view.remove == -1, "protect final attack")
	var seen = []
	for p in ceili(float(g.collection.size()) / view._capacity()):
		for i in range(1, g.collection.size()):
			var r = view.remove_rect(i)
			if not r.has_area(): continue
			seen.append(i)
			check(view._detail_rect().encloses(r), "remove option fit")
			tap(r)
			check(view.remove == i, "remove index")
		if view._page_rect().has_area(): tap(view._page_rect())
	check(seen == range(1, 14), "all removal choices reachable")
	if view._page_rect().has_area():
		tap(view._page_rect())
		host.configure_layout(Vector2(1280, 940))
		check(view.remove_rect(0).has_area(), "page accessible after resize")
	tap(view.foe_rect(1))
	tap(view.confirm_rect())
	check(g.collection.size() == 13 and g.collection[0] == "短剑", "last page remove")

func _initialize(): run.call_deferred()

func run():
	root.add_child(host)
	view = host.rewardui
	for size in [Vector2(1280,940), Vector2(390,844), Vector2(480,650), Vector2(844,390)]:
		host.configure_layout(size)
		fixture("将", 4, 3)
		layout()
		var painted = host.painted
		tap(view.reroll_rect())
		await process_frame
		await process_frame
		check(host.painted > painted, "roll distribution drew")
		painted = host.painted
		tap(view.add_rect(2))
		await process_frame
		await process_frame
		check(host.painted > painted, "original card face drew")
		alternatives()
		reroll_checks()
		removal_pages()
	for role in Run.ROLES:
		for stage in range(1, 9): pairs(role, stage)
	g.dispose()
	host.free()
	print("nine-reward: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
