extends SceneTree
## Exercise real player input through the scene viewport, including UID-bound
## card drags and two-step targets. Never write a campaign or nine-battle save.
const Run = preload("res://nine_run.gd")
var ui
var checks = 0
var failures = 0
var context = ""

func _initialize():
	run.call_deferred()

func expect(ok: bool, msg: String):
	checks += 1
	if not ok:
		failures += 1
		push_error("Nine gestures %s: %s" % [context, msg])

func button(pos: Vector2, down: bool, which: int = MOUSE_BUTTON_LEFT):
	var e = InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = which
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down and which == MOUSE_BUTTON_LEFT else 0
	root.push_input(e,true)

func click(pos: Vector2, which: int = MOUSE_BUTTON_LEFT):
	button(pos,true,which)
	button(pos,false,which)

func motion(pos: Vector2, held: bool):
	var e = InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e,true)

func press(key: int):
	for down in [true,false]:
		var e = InputEventKey.new()
		e.keycode = key
		e.pressed = down
		root.push_input(e,true)

func point(index: int) -> Vector2:
	var p = ui.handui.exposed_point(index) if index>=0 else ui.handui.free_exposed_point()
	expect(p.is_finite(),"source exposed in fan")
	return p

func shortcut(index: int):
	var offset = 1 if index >= 0 and ui.free_card_available() else 0
	press(KEY_1 + maxi(0,index) + offset)

func drag(index: int, dest: Vector2):
	var origin = point(index)
	button(origin,true)
	motion(dest,true)
	expect(ui.gesture.dragging,"drag captured")
	button(dest,false)
	expect(not ui.gesture.active,"drag released")

func begin(n: String):
	# The extra temporary move is only available from its source status.
	if n == "将步":
		ui._trial("行军虎符")
		for card in ["帅步","车行","马行"]:
			var idx = ui.hand.find(card)
			var target = ui.g.actions.targets(idx)[0]
			if idx>=0: click(point(idx))
			click(ui.cell_pos(target))
			ui._process(1.0)
		expect(n in ui.hand,"third move granted 将步")
	else:
		ui._trial(n)
		expect(ui.g.demo==n and ui.phase=="play","workshop trial")
	click(Vector2(348,58),MOUSE_BUTTON_RIGHT)
	ui._process(0.5)
	expect(ui.selected==-1 and ui.picks.is_empty() and not ui.grapple_targets.active,"clean selection")

func plan(index: int) -> Array:
	var path = []
	for step in 2:
		if ui.g.actions.legal(index,path): break
		var candidates = ui.g.actions.targets(index,path)
		if candidates.is_empty(): break
		path.append(candidates[0])
	expect(ui.g.actions.legal(index,path),"fixture has a complete legal path")
	return path

func perform(n: String, style: String):
	context = n + " " + style
	begin(n)
	var idx = ui.hand.find(n)
	var before = ui.g.snapshot()
	var path = plan(idx)
	var expected = Run.new()
	expected.restore(before)
	expect(expected.play(idx,path),"control action")
	var before_history = ui.g.history.size()
	if style=="key": shortcut(idx)
	elif style=="mouse" or n=="调息": click(point(idx))
	if style!="drag" or n=="调息":
		expect(ui.free_selected if idx<0 else ui.selected==idx,"selection")
		expect(ui.g.snapshot()==before,"selection does not commit")
	if path.is_empty():
		if style=="key": press(KEY_ENTER)
		elif style=="drag": drag(idx,ui.cell_pos(ui.player))
		else: click(ui.USE_RECT.get_center())
	for i in path.size():
		if n=="调息":
			if style=="key": shortcut(path[i])
			else: click(point(path[i]))
		else:
			var dest = ui.cell_pos(path[i])
			if style=="drag": drag(idx,dest)
			else: click(dest)
		if path.size()==2 and i==0:
			expect(ui.g.snapshot()==before and ui.g.history.size()==before_history,"partial play is free")
			expect(path[1] in ui.nine_targets(idx),"next target available")
			ui._process(0.2)
	expect(ui.g.snapshot()==expected.snapshot(),"settles exactly as a single legal action")
	expect(ui.g.history.size()==before_history+1,"one undo frame")
	expect(not ui.grapple_targets.active and ui.picks.is_empty(),"no stale second target")
	expected.dispose()
	await process_frame

func edge_cases():
	for n in ["钩爪","捉双","借势","千里行"]:
		context = n + " cancel"
		begin(n)
		var idx = ui.hand.find(n)
		var before = ui.g.snapshot()
		var path = plan(idx)
		click(point(idx))
		click(ui.cell_pos(path[0]))
		expect(path[1] in ui.nine_targets(idx),"second step pending")
		if n == "捉双": click(ui.cell_pos(path[0]))
		press(KEY_ESCAPE)
		expect(ui.selected==-1 and ui.picks.is_empty() and not ui.grapple_targets.active,"escape cancels both steps")
		expect(ui.g.snapshot()==before and ui.g.history.is_empty(),"no charge for cancelled or invalid targets")

	context = "钩爪 orthogonal"
	begin("钩爪")
	# The stock demo uses a diagonal anchor. Move it onto the same rank
	# for the single-click landing rule inherited from GrappleTargeting.
	ui.g.at(Vector2i(6,3)).pos = Vector2i(6,5)
	ui._reset_surface()
	ui._process(0.5)
	click(point(ui.hand.find("钩爪")))
	click(ui.cell_pos(Vector2i(6,5)))
	expect(ui.player==Vector2i(5,5) and not ui.grapple_targets.active and ui.g.history.size()==1,"automatic landing")

	context = "调息 second hand target"
	begin("调息")
	var snapshot = ui.g.snapshot()
	var keep = ui.hand_ids[1]
	click(point(0))
	click(ui.cell_pos(ui.player))
	drag(0,ui.cell_pos(ui.player))
	expect(ui.g.snapshot()==snapshot,"board is not a discard target")
	if ui.selected!=0: click(point(0))
	click(point(2))
	expect(ui.hand==["短剑"] and ui.hand_ids==[keep],"unplayed card keeps fan identity")
	expect(ui.energy==snapshot.energy+2-ui.g.cards["调息"].cost,"gain energy after paying cost")

	for redraw in [false,true]:
		for drop in [false,true]:
			context = ("过牌" if redraw else "弃置") + (" drag" if drop else " mouse")
			begin("调息")
			var area = ui.pass_drop_rect() if redraw else ui.discard_rect()
			var expected = Run.new()
			expected.restore(ui.g.snapshot())
			expect(expected.cycle(1,redraw),"control discard")
			if drop:
				drag(1,area.get_center())
			else:
				click(point(1))
				click(area.get_center())
			expect(ui.g.snapshot()==expected.snapshot(),"discard and pass have separate fees and draws")
			expected.dispose()

func run():
	ui=load("res://nine.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	for n in ui.g.cards:
		context = n
		if ui.g.cards[n].kind=="战斗牌":
			for style in ["mouse","key","drag"]: await perform(n,style)
		else:
			begin(n)
			var before=ui.g.turn
			press(KEY_SPACE)
			expect(ui.g.turn==before+1 or ui.g.phase!="battle","end turn")
			if n in ["升骑","骑踏先锋","援兵不断"]:
				var kind = {"升骑":"h","骑踏先锋":"q","援兵不断":"p"}[n]
				expect(ui.enemies.any(func(e): return e.kind==kind and e.source==n), "space triggers the promised unit")
			await process_frame
	edge_cases()
	print("Nine gestures: %d checks, %d failed" % [checks,failures])
	ui.free()
	quit(int(failures>0))
