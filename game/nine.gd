extends "res://main.gd"
## Nine reuses the expedition scene's layout, drawing, gestures, keyboard
## dispatch, fan, popups and timeline. Only nine_run commits game rules.
const Run = preload("res://nine_run.gd")
const NineAnimation = preload("res://nine_animation.gd")
const SAVE = "user://nine_v3.bin"
const PROFILES_BY_ROLE = {"将":"king","马":"horse","炮车":"artillery"}
var g = Run.new()
var save_data = {}
var save_info = ""
var save_fail = false
var picks = []
var _victory_pending = false
var _targets = {}
var _preview = null
var _preview_key = []

func _ready():
	frontend = preload("res://nine_start.gd").new(self)
	rewardui = preload("res://nine_reward_view.gd").new(self)
	card_picker = preload("res://nine_catalog.gd").new(self)
	descriptions = preload("res://nine_description.gd").new(self)
	attack_targets = preload("res://nine_board.gd").new(self)
	board_info = preload("res://nine_info.gd").new(self)
	gesture = preload("res://nine_input.gd").new(self)
	initialize_interface()
	_load_slot()
	show_home()
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--nine-card="): continue
		var id = arg.trim_prefix("--nine-card=")
		if not Run.CATALOG.WORKSHOP.has(id): continue
		for n in g.cards:
			if g.cards[n].id == id:
				_trial(n)
				return

func _exit_tree():
	_clear_preview()
	g.dispose()
	super._exit_tree()

func _load_slot():
	if not FileAccess.file_exists(SAVE): return
	var f = FileAccess.open(SAVE,FileAccess.READ)
	if not f: return
	var slot = f.get_var(false)
	if not slot is Dictionary: return
	for key in ["now","opening"]:
		var s = slot.get(key)
		if not s is Dictionary or not s.has_all(Run.FIELDS) or not s.has("random_state"): return
		if s.role not in Run.ROLES or s.stage < 1 or s.stage > 9 or s.demo != "": return
		if s.phase not in ["battle","reward","dead"]: return
		for group in [s.hand,s.deck,s.discard,s.collection,s.passives,s.edicts,s.offers,s.foes]:
			if not group is Array or not group.all(func(n): return g.cards.has(n)): return
	save_data = slot
	_describe()

func _describe():
	if save_data.is_empty():
		save_info = ""
		return
	var s = save_data.now
	save_info = "%s · 第 %d 战 · 第 %d 回合" % [s.role,s.stage,s.turn]

func _save():
	if g.demo != "" or g.phase == "start": return
	save_data = {} if g.phase == "win" else {"now":g.snapshot(),"opening":g.opening,"undos":normal_undos_remaining}
	_describe()
	var f = FileAccess.open(SAVE,FileAccess.WRITE)
	save_fail = not f
	if f:
		f.store_var(save_data)
		f.flush()
		save_fail = f.get_error() != OK

func show_home():
	super.show_home()
	_victory_pending = false
	screen = "nine_start"
	phase = "start"
	_clear_preview()
	_targets.clear()
	picks = []
	var who = g.role
	g.dispose()
	g = Run.new()
	g.role = who
	hand = []
	hand_ids = []
	collection = []
	enemies = []
	handui.reset()

func start_nine():
	g.start(g.role, randi())
	_open_battle()

func continue_nine():
	if save_data.is_empty(): return
	g.restore(save_data.now)
	g.opening = save_data.opening
	g.history.clear()
	_open_battle(int(save_data.get("undos", NORMAL_UNDO_LIMIT)))

func _trial(n: String):
	if not g.cards.has(n) or not Run.CATALOG.WORKSHOP.has(g.cards[n].id): return
	var who = g.cards[n].role
	if n == "转移": who = "炮车"
	g.start(who if who in Run.ROLES else "将",randi(),n)
	_open_battle()
	if n in hand: select_card(hand.find(n))

func nine_claimed():
	_open_battle(normal_undos_remaining)

func _open_battle(undos: int = NORMAL_UNDO_LIMIT):
	screen = "game"
	normal_undos_remaining = undos
	_reset_surface()
	board_info.begin_battle()
	initial_threat = 2.0
	# A resumed battle (even after defeat) restarts at its original opening.
	battle_restart.snapshot = {} if g.opening.is_empty() else {"identity":battle_restart.identity(), "state":g.opening}
	_save()

func _reset_surface():
	_victory_pending = false
	card_picker.close()
	rewardui.reset()
	presentation.clear()
	clear_effects()
	navigation_lock = 0.0
	hover = Vector2i(-1,-1)
	hand_ids = []
	_sync(true)
	handui.reset()
	queue_redraw()

func _sync(new_step: bool):
	cancel_gesture()
	_clear_preview()
	_targets.clear()
	picks = []
	selected = -1
	free_selected = false
	phase = "play" if g.phase == "battle" else g.phase
	player_skill = PROFILES_BY_ROLE[g.role]
	artillery_mode = "attack" if g.mode == "炮" else "march"
	lives = g.lives
	energy = g.energy
	player = g.player
	player_visual = cell_pos(player)
	stage = g.stage
	turn = g.turn
	seed_value = g.run_seed
	basic_used = g.free_used
	active_displacements = g.moves
	shield_charges = g.shields
	reload_ready = g.t.get("loaded",false)
	tuna_turns = g.b.get("tuna",0)
	tuna_active = g.t.get("tuna_active", false)
	deploy_draw_used = g.b.get("deployed", false)
	# Visual coordinates and impact interpolation never reach history or RNG.
	enemies = g.enemies.duplicate(true)
	for e in enemies: e.visual = cell_pos(e.pos)
	hand = g.hand.duplicate()
	deck = g.deck.duplicate()
	discard = g.discard.duplicate()
	collection = g.collection.duplicate()
	rewards = g.offers.duplicate()
	logs = g.notes.duplicate()
	logs.reverse()
	notice = logs.front() if logs else ""
	if g.free_used: free_card_uid = 0
	elif new_step: refresh_free_card()
	sync_hand_ids()
	handui.sync()

func life_limit() -> int: return g.max_lives
func unlimited_lives() -> bool: return false
func is_consumable(_id: String) -> bool: return false
func is_generated_card(id: String) -> bool: return id in Run.TEMP
func card_rule_id(id: String) -> String: return g.cards.get(id,{}).get("id",id)
func is_untargeted(id: String) -> bool: return id in g.actions.SELF

func card_cost(id: String) -> int:
	var index = hand.find(id)
	if index >= 0: return g.actions.cost(index)
	return int(g.cards.get(id,{}).get("cost",0))

func _can_act() -> bool:
	return screen == "game" and phase == "play" and input_lock <= 0 and navigation_lock <= 0 and not card_picker.active and not presentation.active()

func _clear_preview():
	if _preview: _preview.dispose()
	_preview = null
	_preview_key = []

func _pending(index: int) -> Array:
	if index < 0 or selected != index: return []
	if grapple_targets.active and hand[index]=="钩爪": return [grapple_targets.anchor_cell]
	return picks

func nine_targets(index: int) -> Array:
	if not _can_act() or index < -1 or index >= hand.size(): return []
	var steps = _pending(index)
	var key = [index,steps]
	if not _targets.has(key): _targets[key] = g.actions.targets(index,steps)
	return _targets[key]

func basic_legal(p: Vector2i) -> bool: return p in nine_targets(-1)

func can_commit_card(index: int, p: Vector2i) -> bool:
	if not _can_act() or index < 0 or index >= hand.size(): return false
	if is_untargeted(hand[index]): return g.actions.legal(index,[])
	if hand[index] == "调息": return false
	return p in nine_targets(index)

func card_legal(id: String, p: Vector2i) -> bool:
	var index = selected if selected >= 0 and hand[selected] == id else hand.find(id)
	return can_commit_card(index,p)

func nine_preview(index: int, target: Vector2i):
	if not _can_act() or index < -1 or index >= hand.size(): return null
	var path = [] if index >= 0 and is_untargeted(hand[index]) else _pending(index) + [target]
	var key = [index,path]
	if _preview_key == key: return _preview
	_clear_preview()
	_preview_key = key
	if not g.actions.legal(index,path): return null
	_preview = Run.new()
	_preview.simulating = true
	_preview.restore(g.snapshot())
	_preview.play(index,path)
	return _preview

func target_danger(id: String, p: Vector2i) -> bool:
	if id == "血锋": return g.lives <= 1 and (not g.has("替命金符") or g.b.get("saved",false))
	if id == "架炮": return placement_danger(p)
	if id == "借势" and picks: return R.threatened(picks[0],enemies)
	if id in ["回马枪","进击","马踏连营"]:
		var preview = nine_preview(hand.find(id),p)
		return preview != null and R.threatened(preview.player,preview.enemies)
	return g.cards[id].type=="移动" and R.threatened(p,enemies)

func select_free_card():
	picks = []
	super.select_free_card()

func select_card(index: int):
	if not _can_act() or index < 0 or index >= hand.size(): return
	if selected >= 0 and hand[selected] == "调息" and index in nine_targets(selected):
		_commit(selected,[index])
		return
	picks = []
	super.select_card(index)

func cancel_selection():
	picks = []
	super.cancel_selection()

func basic_move(target: Vector2i):
	if basic_legal(target): _commit(-1,[target])

func play_card(i: int, p: Vector2i):
	if not can_commit_card(i,p): return
	var path = [] if is_untargeted(hand[i]) else _pending(i)+[p]
	if g.actions.legal(i,path):
		_commit(i,path)
	elif g.actions.targets(i,path):
		# First click of a two-step action. Neither cost nor RNG is committed.
		selected = i
		free_selected = false
		picks = path
		audio_system.play_cue("select",tick)
		queue_redraw()

func _before(index: int) -> Dictionary:
	var state = g.snapshot()
	if index >= 0:
		state.hand_rect = hand_rect(index)
		state.card_uid = hand_ids[index]
	return state

func _commit(index: int, path: Array):
	var before = _before(index)
	var n = g.free_name() if index < 0 else hand[index]
	if not g.play(index,path): return
	# Remove UIDs by position, not name. Two identical copies must never
	# exchange their current fan angle when one is used or recycled.
	if index >= 0:
		if n == "调息":
			hand_ids.remove_at(maxi(index,path[0]))
			hand_ids.remove_at(mini(index,path[0]))
		else: hand_ids.remove_at(index)
	_after(before,n,index,path,false)

func _after(before: Dictionary, card: String, index: int, path: Array, turn_end: bool):
	_sync(turn_end)
	NineAnimation.play(self,before,card,index,path,turn_end)
	if phase in ["reward","win"]:
		_victory_pending = true
		effect("victory",Vector2.ZERO,Vector2.ZERO,0.12,input_lock)
	_save()
	queue_redraw()

func pass_card(index: int, free: bool = false) -> bool:
	if not can_pass_card(index,free): return false
	return _cycle(-1 if free else index,true)

func discard_hand(index: int):
	if index >= 0: _cycle(index,false)

func _cycle(index: int, redraw: bool) -> bool:
	if not _can_act() or index < -1 or index >= hand.size(): return false
	var before = _before(index)
	if not g.cycle(index,redraw): return false
	if index >= 0: hand_ids.remove_at(index)
	_after(before,"过牌" if redraw else "弃牌",index,[],false)
	return true

func end_turn():
	if not _can_act(): return
	var before = _before(-1)
	g.end_turn()
	if g.phase == "battle":
		for i in range(hand.size()-1,-1,-1):
			if hand[i] in Run.TEMP: hand_ids.remove_at(i)
	_after(before,"",-1,[],true)

func can_show_undo() -> bool:
	return not g.history.is_empty() and phase in ["play","dead"] and (can_undo_action() or (g.demo != "" and input_lock <= 0))

func undo_label() -> String:
	return "悔棋 · 不限次" if g.demo != "" else super.undo_label()

func undo_action() -> bool:
	if card_picker.active or presentation.active() or not can_show_undo() or not g.undo(): return false
	if not settings.debug_mode and g.demo.is_empty(): normal_undos_remaining -= 1
	_reset_surface()
	_save()
	return true

func restart_battle() -> bool:
	if not battle_restart.can_restart(): return false
	g.restart()
	_reset_surface()
	board_info.begin_battle()
	_save()
	return true

func debug_skip():
	if not settings.debug_mode or not _can_act(): return
	g.enemies = g.enemies.filter(func(e): return e.kind!="g")
	g.check_end()
	_sync(false)
	presentation.victory()
	_save()

func open_catalog():
	if input_lock > 0 or presentation.active(): return
	cancel_gesture()
	card_picker.open_catalog()

func _catalog_rect() -> Rect2:
	if compact_landscape: return Rect2(406,12,132,50)
	if mobile_layout: return Rect2(219,12,96,46)
	return Rect2(145,20,131,40)

func discard_rect() -> Rect2:
	var area = pass_drop_rect()
	area.position.x -= area.size.x+12
	return area

func pass_drop_rect() -> Rect2:
	if compact_landscape: return Rect2(840,176,84,142)
	if mobile_layout: return Rect2(380,full_hand_area().position.y+28,84,142)
	return super.pass_drop_rect()

func handle_click(pos: Vector2):
	if card_picker.active or presentation.active(): return
	if screen == "game":
		if input_lock > 0 or navigation_lock > 0: return
		if phase == "reward":
			rewardui.click(pos)
			return
		if phase == "win" and RESTART_RECT.has_point(pos):
			show_home()
			return
		if phase == "play" and _catalog_rect().has_point(pos):
			open_catalog()
			return
	super.handle_click(pos)

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo and not card_picker.active and not presentation.active():
		if event.keycode == KEY_R and screen == "game" and phase == "reward" and not event.is_command_or_control_pressed() and not event.alt_pressed:
			rewardui.reroll()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ENTER and _can_act():
			confirm_card()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and screen in ["nine_replace","nine_start"]:
			if screen == "nine_replace": screen = "nine_start"
			else: get_tree().change_scene_to_file("res://main.tscn")
			return
	super._input(event)

func _process(delta):
	super._process(delta)
	if _victory_pending and input_lock <= 0:
		_victory_pending = false
		presentation.victory()

func player_glyph() -> String:
	return g.mode if g.role=="炮车" else super.player_glyph()

func battle_heading() -> String:
	var kind = "试牌" if g.demo else ("决战" if stage==9 else ("首领" if stage%3==0 else "九战"))
	return "%s %d / 9　回合 %d · %s" % [kind,stage,turn,g.role]

func victory_heading() -> String:
	return "试演结束 · 战胜" if g.demo else "九战告捷"

func victory_hint() -> String:
	return "返回选将可继续试牌" if g.demo else "连破九阵，攻下城池"

func context_hint() -> String:
	if phase != "play": return ""
	if save_fail: return "存档暂时不可用"
	if selected >= 0:
		var n = hand[selected]
		if card_cost(n) > energy: return "能量不足。"
		if n == "调息": return "再选一张普通手牌弃置，获得2气。"
		if n == "钩爪": return grapple_targets.instruction()
		if n in g.actions.PAIRS:
			if not nine_targets(selected): return "当前没有合法目标。"
			match n:
				"捉双": return "选择第二个目标。" if picks else "选择第一个目标。"
				"借势": return "选择炮击目标。" if picks else "选择转炮落点。"
				"千里行": return "选择第二步。" if picks else "选择第一步。"
		if is_untargeted(n): return "使用选中牌，或回车确认。" if g.actions.legal(selected,[]) else "当前不满足使用条件。"
		if not nine_targets(selected): return "当前没有合法目标。"
	if selected < 0 and not free_selected and not R.threatened(player,enemies):
		if mobile_layout: return ""
		return {"将":"移动不抽牌，回合末抽2张。","马":"主动移动抽1张，回合末不抽。","炮车":"车移抽1张，炮移不抽，回合末抽1张。"}[g.role]
	return super.context_hint()

func draw_encounter_signals():
	board_info.draw_signals()
	if picks and selected >= 0:
		draw_arc(cell_pos(picks[0]),CELL*0.48,0,TAU,36,THEME.HEADING,2.5,true)

func draw_battle_controls():
	if phase != "play": return
	rewardui._button(_catalog_rect(),"牌组" if mobile_layout else "查看牌组")
	if mobile_layout: return
	text_at(Vector2(928,114),"战报",18,THEME.HEADING)
	for i in mini(logs.size(),7):
		var msg = str(logs[i])
		if FONT.get_string_size(msg,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x > 318:
			msg = msg.left(19)+"…"
		text_at(Vector2(928,146+i*25),msg,15,THEME.INK if i==0 else THEME.LIGHT)
	if not pass_zone_visible():
		wrapped_text("点击格子可直接走免费步。\n选牌或拖牌后，可花1费弃置，\n或花3费过牌并补抽1张。",Rect2(928,373,320,101),16,THEME.LIGHT)

func _draw():
	if screen=="game" and phase=="reward" and not card_picker.active and not presentation.active() and input_lock <= 0:
		rewardui.draw()
		return
	super._draw()
