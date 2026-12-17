extends SceneTree
## Exercise the original battle inspection and input handlers through the nine scene.
const Nine = preload("res://nine.gd")
const DESKTOP = Vector2(1280, 940)
var ui
var checks = 0
var failures = 0
var owns_slot = false

func _initialize():
	run.call_deferred()

func _finalize():
	# Also clean up if an interrupted run exits before the last assertion.
	if owns_slot and FileAccess.file_exists(Nine.SAVE):
		DirAccess.remove_absolute(Nine.SAVE)

func check(ok: bool, note: String):
	checks += 1
	if not ok:
		failures += 1
		push_error("Nine HUD: " + note)

func click(pos: Vector2):
	var event = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = pos
	for pressed in [true, false]:
		event.pressed = pressed
		ui._gui_input(event)

func hover(pos: Vector2, label: String):
	var event = InputEventMouseMotion.new()
	event.position = pos
	ui._gui_input(event)
	var popup = ui.information
	popup.tick(popup.MOUSE_DELAY + 0.01)
	check(popup.visible and label in popup.data.get("title", ""), "Hover " + label)
	check(Rect2(Vector2.ZERO, ui.ui_size).encloses(popup.area), "Popup fits " + label)

func hold(pos: Vector2, label: String):
	var event = InputEventScreenTouch.new()
	event.position = pos
	event.pressed = true
	ui._input(event)
	var popup = ui.information
	popup.tick(popup.TOUCH_DELAY + 0.01)
	check(popup.visible and label in popup.data.get("title", ""), "Long press " + label)
	event.pressed = false
	ui._input(event)
	check(not popup.visible, "Dismiss on release " + label)

func check_trials():
	var g = ui.g
	var info = ui.board_info
	ui.configure_layout(DESKTOP)
	for name in g.cards:
		var card = g.cards[name]
		g.start("炮车" if name == "转移" else card.role, 24, name)
		ui._open_battle()
		var original = g.snapshot()
		var tags = info.tag_items()
		if card.kind in ["状态牌", "敌策"]:
			check(tags.any(func(item): return card.effect in item.lines), "Missing effect " + name)
		for item in tags:
			var popup = info.inspect_at(item.anchor.get_center())
			check(popup.get("key") == item.key and item.anchor.end.x <= 350, "Label " + name)
		for enemy in ui.enemies:
			var popup = info.inspect_at(ui.cell_pos(enemy.pos))
			check(popup.has("title"), "Inspect enemy " + name)
			if enemy.has("source"):
				check(enemy.source in "\n".join(popup.lines), "Enemy source " + name)
		for index in range(-1, ui.hand.size()):
			var id = g.free_name() if index < 0 else ui.hand[index]
			var self_card = id in g.actions.SELF
			var targets = [g.player] if self_card else ui.nine_targets(index)
			for target in targets:
				if not target is Vector2i: continue
				var legal = g.actions.legal(index, [] if self_card else [target])
				var available = not info.preview(index, target).is_empty()
				check(available == legal, "Preview availability " + id)
		check(original == g.snapshot(), "Preview changed run or RNG " + name)

func check_layout(size: Vector2):
	# Deliberately crowd the left column and announce a blockable reinforcement.
	var g = ui.g
	g.start("将", 123)
	g.passives = ["长生玉玺", "替命金符", "行军虎符", "临阵不退"]
	g.edicts = ["御林军", "严阵以待", "层层设防", "重车", "驿马", "坚城", "援军将至", "百战之师"]
	g.stage = 9
	g.begin_stage()
	g.turn = 3
	g.end_turn()
	g.draw(4)
	ui._open_battle()
	ui.configure_layout(size)
	ui.select_card(0)
	var original = g.snapshot()
	var controls = [ui.BOARD_RECT, ui.home_rect(), ui.RESTART_RECT, ui.UNDO_RECT, ui.END_TURN_RECT,
		ui._catalog_rect(), ui.pass_drop_rect(), ui.discard_rect(), ui.debug_skip_rect()]
	var tags = ui.board_info.tag_items()
	check(tags.size() == (2 if ui.mobile_layout else 12), "Visible tags " + str(size))
	for item in tags:
		check(Rect2(Vector2.ZERO, ui.ui_size).encloses(item.anchor), "Tag fits " + item.title)
		for rect in controls:
			check(not item.anchor.intersects(rect), "Control overlap " + item.title + str(size))
		var pos = item.anchor.get_center()
		hover(pos, item.title)
		click(pos)
		check(original == g.snapshot() and ui.selected == 0, "Click preserves selection " + item.title)
		hold(pos, item.title)
		check(original == g.snapshot() and ui.selected == 0, "Hold preserves selection " + item.title)
	ui.cancel_selection()
	hover(ui.cell_pos(g.player), "我方")
	for enemy in ui.enemies:
		hover(ui.cell_pos(enemy.pos), ui.piece_name(enemy.kind))
		hold(ui.cell_pos(enemy.pos), ui.piece_name(enemy.kind))
	var markers = ui.board_info.markers()
	check(markers.size() == 1, "One reinforcement marker")
	if markers: hover(ui.cell_pos(markers[0].pos), "驿马")
	check(original == g.snapshot(), "Board inspection changed run or RNG")
	await process_frame
	click(ui._catalog_rect().get_center())
	check(ui.card_picker.active, "Open catalog")
	ui.card_picker.close()
	var turn = g.turn
	click(ui.END_TURN_RECT.get_center())
	check(g.turn == turn + 1, "End turn")
	ui.clear_effects()
	click(ui.UNDO_RECT.get_center())
	check(g.turn == turn, "Undo")
	click(ui.RESTART_RECT.get_center())
	check(g.turn == 1, "Restart")
	await process_frame

func check_armor():
	ui.g.start("将", 42, "层层设防")
	ui._open_battle()
	ui.configure_layout(DESKTOP)
	ui.select_card(0)
	var victim = Vector2i(4, 1)
	hover(ui.cell_pos(victim), ui.piece_name(ui.g.at(victim).kind))
	var impacts = ui.board_info.preview(0, victim).get("affected", [])
	check(impacts.size() == 1 and impacts[0].damage == 0, "Guard absorbs the entire hit")
	var description = "\n".join(ui.information.data.get("lines", []))
	for text in ["试演预设", "护甲", "守卫", "抵挡"]:
		check(text in description, "Guard tooltip contains " + text)

func check_edicts():
	var g = ui.g
	var info = ui.board_info
	for name in ["相互照应", "结阵", "众星拱月"]:
		g.start("将", 42, name)
		ui._open_battle()
		var target = g.at(g.player + Vector2i.UP)
		var armor = g.fx.armor_info(target)
		var note = "\n".join(info.enemy_info(target).lines)
		check(armor.remaining == 2 and name in armor.bonuses, "Two points from " + name)
		check(name in note and "2 / 2" in note, "Tooltip defense sources " + name)
		g.fx.hit(target,1)
		check("1 / 2" in "\n".join(info.enemy_info(target).lines), "Updated armor budget " + name)

	g.start("将", 42)
	g.edicts = ["禁军","忠烈","铜墙铁壁","久经沙场","军令如山"]
	g.begin_stage()
	ui._open_battle()
	for e in g.enemies:
		var lines = "\n".join(info.enemy_info(e).lines)
		check(("铜墙铁壁" in lines) == e.get("bronze",false), "Only protected opening units earned bronze")
		check(("久经沙场" in lines) == (e.base_hp == 1), "Veteran threshold")
		check(("忠烈" in lines) == (e.kind in ["a","g"]), "General and advisors only")
		if e.kind == "g": check("军令如山" in lines, "Warn first-hit effect")
	var extra = g.army._add("r",Vector2i(1,7),4)
	check("久经沙场" not in "\n".join(info.enemy_info(extra).lines), "Heavy rook base HP")

	g.start("将", 42, "困兽")
	g.edicts.append("补防")
	ui._open_battle()
	var victim = g.player + Vector2i.UP
	var detail = "\n".join(info.enemy_info(g.at(victim)).lines)
	check("困兽" in detail and "补防" in detail, "Death trigger sources")
	var original = g.snapshot()
	var consequence = "\n".join(info.preview(0,victim).get("lines",[]))
	check("恢复到" in consequence and "补防" in consequence, "Healing and reinforcements preview")
	check(g.snapshot() == original, "No death triggers while previewing")

	g.start("将", 42, "震退")
	g.edicts = ["升骑"]
	g.player = Vector2i(4,7)
	var pawn = g.army._add("p",Vector2i(4,8),2)
	ui._open_battle()
	original = g.snapshot()
	var data = info.preview(0,pawn.pos)
	check(data.affected.size() == 1 and not data.affected[0].down, "Promotion is not a kill")
	check("升骑" in "\n".join(data.lines) and g.snapshot() == original, "Promotion preview is pure")

func run():
	if FileAccess.file_exists(Nine.SAVE):
		printerr("Existing nine save. Run with an empty XDG_DATA_HOME.")
		quit(1)
		return
	owns_slot = true
	ui = preload("res://nine.tscn").instantiate()
	root.add_child(ui)
	check_trials()
	for size in [DESKTOP, Vector2(390, 844), Vector2(880, 390)]:
		await check_layout(size)
	check_armor()
	check_edicts()
	await process_frame
	ui.queue_free()
	await process_frame
	if FileAccess.file_exists(Nine.SAVE):
		check(DirAccess.remove_absolute(Nine.SAVE) == OK, "Clean up test save")
	owns_slot = FileAccess.file_exists(Nine.SAVE)
	print("Nine HUD: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
