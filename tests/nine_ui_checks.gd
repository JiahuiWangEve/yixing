extends SceneTree
## Drive the original battle controls and a complete campaign, including
## reward selection and reload, with a disposable user:// directory.
const Nine = preload("res://nine.gd")
const Fan = preload("res://fan_hand.gd")
const Gesture = preload("res://card_input.gd")
const Replay = preload("nine_run_checks.gd")
var ui
var failures = 0
var checks = 0

func expect(ok: bool, note: String) -> bool:
	checks += 1
	if not ok:
		push_error("nine-ui " + note)
		failures += 1
	return ok

func frame():
	await process_frame
	await process_frame

func settle():
	# Advance both the original combat timeline and the victory seal.
	ui._process(3.0)
	ui._process(1.5)

func key(code: int, ctrl = false):
	var event = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.ctrl_pressed = ctrl
	ui._input(event)

func motion(pos: Vector2):
	var event = InputEventMouseMotion.new()
	event.position = pos
	ui._gui_input(event)

func button(pos: Vector2, down: bool, which = MOUSE_BUTTON_LEFT):
	var event = InputEventMouseButton.new()
	event.position = pos
	event.button_index = which
	event.pressed = down
	ui._gui_input(event)

func click(pos: Vector2):
	button(pos,true)
	button(pos,false)

func menu(i: int):
	click(ui.frontend.button_rect(i).get_center())
	settle()

func _initialize():
	test.call_deferred()

func enter():
	var main = current_scene
	expect(main.screen=="home","original home")
	main.frontend.click(main.frontend.nine_rect().get_center())
	await frame()
	ui = current_scene
	expect(ui is Nine and ui.screen=="nine_start" and ui.g.phase=="start","home entry")
	expect(ui.get_script().get_base_script()==preload("res://main.gd"),"original game controller")
	expect(ui.handui is Fan and ui.gesture is Gesture,"fan and gestures")

func controls():
	# Other suites deliberately persist debug mode. Exercise the normal budget.
	ui.settings.debug_mode = false
	menu(1)
	expect(ui.g.role=="马" and ui.hand.is_empty() and not ui.nine_targets(-1).is_empty(),"empty opening")
	var first = ui.g.snapshot()
	var pos = ui.nine_targets(-1)[0]
	key(KEY_1)
	expect(ui.free_selected,"1 selects free step")
	motion(ui.cell_pos(pos))
	var preview = ui.nine_preview(-1,pos)
	expect(preview and preview.hand.size()==1 and ui.g.snapshot()==first,"preview is pure")
	key(KEY_ESCAPE)
	expect(not ui.free_selected,"escape cancels")
	settle()
	button(ui.handui.free_exposed_point(),true)
	motion(ui.cell_pos(pos))
	button(ui.cell_pos(pos),false)
	expect(ui.player==pos and ui.hand.size()==1 and ui.hand_ids.size()==1,"drag horse step")
	expect(ui.effects.any(func(f):return f.kind=="move" and f.arc) and ui.effects.any(func(f):return f.kind=="draw"),"jump and draw")
	settle()
	key(KEY_SPACE)
	settle()
	expect(ui.turn==2 and ui.hand.size()==1,"horse end turn")
	motion(ui.cell_pos(ui.enemies[0].pos))
	ui.information.tick(0.32)
	expect(ui.information.visible and "基础阵容" in ui.information.data.lines,"hover source")
	motion(Vector2(5,5))
	key(KEY_2)
	expect(ui.selected==0,"2 selects hand behind free card")
	button(Vector2(5,5),true,MOUSE_BUTTON_RIGHT)
	expect(ui.selected==-1,"right click cancels")
	key(KEY_2)
	click(ui.discard_rect().get_center())
	settle()
	expect(ui.energy==2 and ui.hand.is_empty() and ui.discard.size()==1,"paid discard")
	key(KEY_Z,true)
	settle()
	expect(ui.hand.size()==1 and ui.energy==3 and ui.normal_undos_remaining==2,"undo discard")
	key(KEY_2)
	click(ui.pass_drop_rect().get_center())
	settle()
	expect(ui.energy==0 and ui.hand.size()==1 and ui.discard.size()==1,"pass and redraw")
	click(ui.UNDO_RECT.get_center())
	settle()
	key(KEY_Z,true)
	settle()
	expect(ui.turn==1 and ui.player==pos and ui.normal_undos_remaining==0,"undo turn and budget")
	click(ui._catalog_rect().get_center())
	expect(ui.card_picker.active,"owned cards")
	key(KEY_ESCAPE)
	settle()
	click(ui.RESTART_RECT.get_center())
	settle()
	expect(ui.g.snapshot()==first,"restart")
	click(ui.home_rect().get_center())
	menu(4)
	expect(ui.card_picker.active,"trial catalog")
	ui._trial("借道")
	expect(ui.g.demo=="借道" and ui.g.role=="将","trial")
	click(ui.home_rect().get_center())
	menu(5)
	await frame()
	await enter()
	menu(3)
	expect(ui.g.snapshot()==first and ui.normal_undos_remaining==0,"trial preserves save and undo budget")
	click(ui.home_rect().get_center())
	menu(2)
	expect(ui.screen=="nine_replace","replacement guard")
	menu(1)
	expect(ui.g.role=="炮车" and ui.g.stage==1,"replace")
	ui.g.lives = 0
	ui.g.check_end()
	ui._sync(false)
	ui._save()
	click(ui.home_rect().get_center())
	menu(3)
	expect(ui.phase=="dead","resume defeat")
	click(ui.RESTART_RECT.get_center())
	expect(ui.g.lives==3 and ui.phase=="play","restart after reloading defeat")

func campaign():
	ui.g.start("炮车",Replay.REPLAY_SEED)
	ui._open_battle()
	settle()
	var r = ui.rewardui
	for i in 9:
		var turns = Replay.replay_turns(i+1)
		if not expect(ui.g.stage==i+1 and ui.g.edicts.size()==i,"enter battle %d" % (i+1)): return
		for j in turns.size():
			for action in turns[j]:
				var index = ui.hand.find(action[0])
				var free = action[0]==ui.g.free_name()
				if not expect(free or index>=0,"available "+str(action)): return
				var number = 1 if free else 1 + index + int(ui.free_card_available())
				key(KEY_1+number-1)
				if not expect(ui.free_selected if free else ui.selected==index,"select "+str(action)): return
				var previous = ui.g.history.size()
				if action.size()==1: key(KEY_ENTER)
				else: click(ui.cell_pos(Vector2i(action[1],action[2])))
				settle()
				if not expect(ui.g.history.size()==previous+1,"commit "+str(action)): return
			if j+1 < turns.size():
				key(KEY_SPACE)
				settle()
		if i==8: break
		if not expect(ui.phase=="reward" and not ui.presentation.active(),"seal then reward"): return
		expect(ui.g.rerolls==0,"reroll counter resets on each victory")
		if i==0:
			var state = ui.g.snapshot()
			click(r.catalog_rect().get_center())
			expect(ui.card_picker.active,"review deck before reroll")
			key(KEY_R)
			key(KEY_ESCAPE)
			settle()
			key(KEY_R,true)
			expect(ui.g.snapshot()==state,"neither R in catalog nor Ctrl+R rerolls")
			click(r.add_rect(0).get_center())
			expect(r.reward()==ui.g.offers[0] and r.policy()==ui.g.foes[0],"select entire column")
			click(r.foe_rect(1).get_center())
			expect(r.reward()==ui.g.offers[1] and r.policy()==ui.g.foes[1],"change entire column")
			expect(not ui.g.can_claim(state.offers[0],state.foes[1]),"no mixing")
			click(r.reroll_rect().get_center())
			expect(ui.g.rerolls==1 and r.reward()=="" and r.policy()=="","mouse refresh clears selected pair")
			expect(ui.g.offers!=state.offers and ui.g.foes!=state.foes,"refresh both rows for this seed")
			expect(ui.rewards==ui.g.offers,"refresh shared hand view")
			click(r.choice_rect(1).get_center())
			click(r.remove_rect(0).get_center())
			click(r.foe_rect(0).get_center())
			expect(r.remove==0 and r.reward()=="删牌" and r.policy()!="","select removal and policy")
			key(KEY_R)
			expect(ui.g.rerolls==2 and r.remove==-1 and r.reward()=="" and r.policy()=="","R clears alternative and selection")
			expect(ui.g.collection==state.collection and ui.g.edicts==state.edicts and ui.g.lives==state.lives,"reroll does not claim")
			state = ui.g.snapshot()
			click(r.home_rect().get_center())
			menu(5)
			await frame()
			await enter()
			menu(3)
			r = ui.rewardui
			expect(ui.phase=="reward" and ui.g.snapshot()==state,"reload preserves pairs, RNG and roll statistics")
			expect(r.reward()=="" and r.policy()=="" and r.remove==-1,"reload never restores stale selection")
		var claim = Replay.visible_claim(ui.g)
		for attempt in Replay.MAX_REROLLS:
			if claim: break
			var count = ui.g.rerolls
			click(r.reroll_rect().get_center())
			if not expect(ui.g.rerolls==count+1,"one sample per click"): return
			claim = Replay.visible_claim(ui.g)
		if not expect(not claim.is_empty(),"find a visible offer in battle %d" % ui.stage): return
		if claim[0] in r.ALTERNATIVES:
			click(r.choice_rect(r.ALTERNATIVES.find(claim[0])).get_center())
			if claim[2]>=0: click(r.remove_rect(claim[2]).get_center())
			click(r.confirm_rect().get_center())
			expect(ui.phase=="reward" and r.policy()=="","enemy choice required")
			click(r.foe_rect(ui.g.foes.find(claim[1])).get_center())
		else: click(r.add_rect(ui.g.offers.find(claim[0])).get_center())
		if not expect(r.reward()==claim[0] and r.policy()==claim[1],"claim "+str(claim)): return
		click(r.confirm_rect().get_center())
		settle()
		expect(ui.g.edicts.back()==claim[1] and ui.g.history.is_empty(),"one edict, no undo across battles")
	expect(ui.phase=="win" and ui.stage==9 and ui.g.edicts.size()==8 and ui.save_info.is_empty(),"finale")
	click(ui.RESTART_RECT.get_center())
	expect(ui.screen=="nine_start","victory returns to role menu")

func test():
	if FileAccess.file_exists(Nine.SAVE):
		printerr("Run with an empty XDG_DATA_HOME.")
		quit(1)
		return
	change_scene_to_file("res://main.tscn")
	await frame()
	await enter()
	await controls()
	await campaign()
	DirAccess.remove_absolute(Nine.SAVE)
	print("nine-ui checks ",checks,", failures ",failures)
	quit(int(failures>0))
