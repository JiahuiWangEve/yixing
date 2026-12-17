extends SceneTree
## The nine-battle catalog must share the ordinary deck picker's focus and scroll rules.
const SharedPicker = preload("res://card_picker.gd")
var failures = 0
var checks = 0
var game
var picker

func _initialize():
	run.call_deferred()

func check(ok: bool, note: String):
	checks += 1
	if not ok:
		push_error(note)
		failures += 1

func tap(at: Vector2):
	for pressed in [true,false]:
		var event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		game._gui_input(event)

func focus(slot: int):
	picker.scroll_y = clampf(picker.card_rect(slot).get_center().y + picker.scroll_y - picker.grid_rect().get_center().y, 0, picker.scroll_limit())
	picker.refresh()
	var visible = picker.grid_rect().intersection(picker.card_rect(slot))
	check(visible.has_area(),"Slot must remain reachable")
	tap(visible.get_center())
	check(picker.catalog_detail and picker.selected == slot, "Detail selection")

func run():
	game = load("res://nine.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	picker = game.card_picker
	check(picker is SharedPicker, "Shared picker")
	var start = game.g.snapshot()
	tap(game.frontend.button_rect(4).get_center())
	check(picker.active, "Select 'view all cards' on the role menu")
	picker.open_catalog()
	check(picker.active and picker.catalog_tab == 1,"Open catalog from selection")
	var wheel = InputEventMouseButton.new()
	wheel.position = picker.grid_rect().get_center()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	check(picker.input_event(wheel) and picker.scroll_y > 0,"Original wheel handler")
	for size in [Vector2(390,844),Vector2(844,390),Vector2(1280,940)]:
		game.configure_layout(size)
		picker.refresh()
		focus(picker.indices.size()-1)
		check(not picker.trial_rect().intersects(picker.catalog_back_rect()),"Trial and back are separate")
		check(picker.trial_rect().end.x <= game.ui_size.x,"Trial stays on screen")
		await process_frame
		tap(picker.catalog_back_rect().get_center())
	var seen = {}
	var first_round = 0
	for tab in [1,2,3]:
		tap(picker.catalog_tab_rect(tab).get_center())
		for slot in picker.indices:
			focus(slot)
			var id = picker.catalog_id()
			var c = game.g.cards[id]
			check(c.kind == picker.TABS[tab] and not seen.has(id), "Category and identity")
			seen[id] = true
			if c.kind == "敌策":
				var next = 99 if c.stages.is_empty() else c.stages.front()
				check(next >= first_round, "Enemy cards sorted by first reward round")
				first_round = next
				check(picker.trial_available(), "Every edict can be tried independently")
				if c.stages.is_empty():
					check("仅供试演" in picker.description(), "Retired edicts remain trial only")
				else:
					for stage in c.stages:
						check(str(stage) in picker.description(),"Reward windows visible in detail")
					check(("第%d战后" % next) in picker.catalog_entries[slot].source,"Grid shows first reward round")
			check(picker.trial_available() == game.g.CATALOG.WORKSHOP.has(c.id), "Trial availability")
			check(not picker.description().contains("最早第"), "No stale player stage gate")
			var layout = picker.face.text_layout(picker.catalog_data(),picker.catalog_detail_rect().size,true,false)
			check(layout.complete and not layout.lines.is_empty(), "Complete card detail")
			var previous = picker.catalog_grid_scroll
			tap(picker.catalog_back_rect().get_center())
			check(not picker.catalog_detail and is_equal_approx(previous,picker.scroll_y), "Restore scroll")
	check(seen.size() == game.g.cards.size(), "Catalog must cover every card")
	check(start == game.g.snapshot(), "Browsing must preserve run and RNG")
	tap(picker.catalog_tab_rect(0).get_center())
	check(picker.indices.size() == game.g.starting(game.g.role).size(), "Starting deck")
	focus(0)
	var demo = picker.catalog_id()
	tap(picker.trial_rect().get_center())
	check(not picker.active and game.g.demo == demo, "Trial opens exact card")
	tap(game._catalog_rect().get_center())
	check(picker.catalog_tab == 0, "Battle opens owned cards")
	var battle = game.g.snapshot()
	var stacks = [game.g.collection,game.g.hand,game.g.deck,game.g.discard,game.g.passives,game.g.edicts]
	for i in stacks.size():
		tap(picker.pile_rect(i).get_center())
		var expected = stacks[i].duplicate()
		if i == 2: expected.sort()
		check(picker.catalog_entries.map(func(entry):return entry.id) == expected,"All owned copies in pile %d" % i)
	tap(picker.catalog_tab_rect(1).get_center())
	focus(0)
	check(not picker.trial_available(), "Trial blocked in battle")
	for code in [KEY_1,KEY_SPACE,KEY_ENTER]:
		var event = InputEventKey.new()
		event.keycode = code
		event.pressed = true
		check(picker.input_event(event), "Keyboard does not act through the picker")
	tap(picker.trial_rect().get_center())
	check(picker.active and game.g.snapshot()==battle,"Battle picker stays read-only")
	await process_frame
	picker.close()
	game.queue_free()
	await process_frame
	print("Nine catalog: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
