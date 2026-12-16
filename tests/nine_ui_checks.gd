extends SceneTree
## Drive the real controls and save slot. scripts/verify.sh isolates user://.
const Nine = preload("res://nine.gd")
const Board = preload("res://nine_board.gd")
var ui
var failures = 0
var checks = 0

func expect(ok: bool, note: String):
	checks += 1
	if not ok:
		print("FAIL ",note)
		failures += 1

func frame():
	await process_frame
	await process_frame

func press(code: String):
	await frame()
	for item in ui.zones:
		if item[1] != code: continue
		var event = InputEventMouseButton.new()
		event.position = item[0].get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		ui._gui_input(event)
		return
	expect(false,"missing zone " + code)

func _initialize():
	test.call_deferred()

func test():
	# Direct execution must never replace a real save.
	if FileAccess.file_exists(Nine.SAVE):
		printerr("Run with an empty XDG_DATA_HOME.")
		quit(1)
		return
	change_scene_to_file("res://main.tscn")
	await frame()
	var main = current_scene
	expect(main.screen=="home","original home")
	main.frontend.click(main.frontend.nine_rect().get_center())
	await frame()
	ui = current_scene
	expect(ui is Nine and ui.g.phase == "start","home entry")
	await press("role:马")
	await press("start")
	expect(ui.g.role=="马" and ui.g.hand.is_empty() and not ui.valid.is_empty(),"empty opening")
	var first = ui.g.snapshot()
	var pos = ui.valid[0]
	var event = InputEventMouseMotion.new()
	event.position = Board.point(pos)
	ui._gui_input(event)
	await frame()
	expect(ui.preview and ui.preview.hand.size()==1 and ui.g.snapshot()==first,"hover is pure")
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = event.position
	click.pressed = true
	ui._gui_input(click)
	expect(ui.g.player==pos and ui.g.hand.size()==1,"free step")
	await press("turn")
	expect(ui.g.turn==2 and ui.g.hand.size()==1,"horse end turn")
	await press("undo")
	expect(ui.g.turn==1 and ui.g.player==pos,"undo")
	await press("inspect")
	expect(ui.tab=="我的牌组","owned panel")
	await press("tab:状态牌")
	await press("page:1")
	expect(ui.page==1,"page")
	await press("close")
	await press("help")
	await press("close")
	await press("restart")
	await press("retry")
	expect(ui.g.snapshot()==first,"restart")
	await press("exit")
	await press("inspect")
	await press("trial:借道")
	expect(ui.g.demo=="借道" and ui.g.role=="将","trial")
	await press("exit")
	await press("back")
	await frame()
	current_scene.frontend.click(current_scene.frontend.nine_rect().get_center())
	await frame()
	ui = current_scene
	await press("continue")
	expect(ui.g.snapshot()==first,"trial must preserve save across reload")
	ui.g.enemies = ui.g.enemies.filter(func(e): return e.kind != "g")
	ui.g.check_end()
	ui._changed()
	await press("reward:删牌")
	await press("remove:0")
	expect(not ui.g.can_claim(ui.reward,ui.policy,ui.remove),"policy mandatory")
	await press("foe:"+ui.g.foes[0])
	await press("claim")
	expect(ui.g.stage==2 and ui.g.edicts.size()==1 and ui.g.collection.size()==3,"reward UI")
	await press("exit")
	await press("role:炮车")
	await press("start")
	await press("new")
	expect(ui.g.role=="炮车" and ui.g.stage==1,"replace")
	ui.g.lives = 0
	ui.g.check_end()
	ui._changed()
	await press("restart")
	expect(ui.g.lives==3,"retry")
	ui.g.stage = 9
	ui.g.enemies.clear()
	ui.g.check_end()
	ui._changed()
	await press("exit")
	expect(ui.save_info.is_empty(),"finale")
	DirAccess.remove_absolute(Nine.SAVE)
	print("nine-ui checks ",checks,", failures ",failures)
	quit(int(failures>0))
