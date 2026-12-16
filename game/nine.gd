extends Control
## 九战试玩拥有独立场景、快照与存档。无论预览还是实战都由同一套规则结算。
const Run = preload("res://nine_run.gd")
const Board = preload("res://nine_board.gd")
const Rewards = preload("res://nine_reward_view.gd")
const Start = preload("res://nine_start.gd")
const Catalog = preload("res://nine_catalog.gd")
const font = preload("res://assets/font-subset.otf")
const INK = Color("252e29")
const MUTED = Color("66685e")
const PAPER = Color("f6f1e6")
const SHEET = Color("fffdf6")
const JADE = Color("1b604f")
const RED = Color("a43f2f")
const GOLD = Color("936625")
const RULE = Color("d3c7ae")
const NONE = Vector2i(-1,-1)
const SAVE = "user://nine_v1.bin"
var g = Run.new()
var audio = preload("res://pixel_audio.gd").new()
var settings = preload("res://game_settings.gd").new()
var zones = []
var hovered = ""
var pointer = Vector2(-1,-1)
var cell = NONE
var screen = ""
var tab = "战斗牌"
var page = 0
var pinned = ""
var chosen = -2
var picks = []
var valid = []
var reward = ""
var policy = ""
var remove = -1
var preview = null
var forecast = {}
var threats = false
var save_data = {}
var save_info = ""
var save_fail = false
var clock = 0.0
var refresh = 0.0

func _ready():
	get_window().content_scale_size = Vector2i(1280,940)
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	add_child(audio)
	settings.load_settings()
	audio.set_muted(settings.audio_muted)
	audio.mute_changed.connect(settings.set_audio_muted)
	_load_slot()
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
	save_data = {} if g.phase == "win" else {"now":g.snapshot(),"opening":g.opening}
	_describe()
	var f = FileAccess.open(SAVE,FileAccess.WRITE)
	save_fail = not f
	if f:
		f.store_var(save_data)
		f.flush()
		save_fail = f.get_error() != OK

func _trial(n: String):
	var who = g.cards[n].role
	if n == "转移": who = "炮车"
	g.start(who if who in Run.ROLES else "将", randi(),n)
	_changed()
	if n in g.hand: _select(g.hand.find(n))

func _fresh():
	g.start(g.role,randi())
	_changed()

func _clear_preview():
	if preview: preview.dispose()
	preview = null

func _changed():
	screen = ""
	reward = ""
	policy = ""
	remove = -1
	hovered = ""
	zones.clear()
	forecast = g.army.forecast() if g.phase == "battle" else {}
	_select(-1 if g.phase == "battle" and not g.free_used else -2)
	_save()
	queue_redraw()

func _select(index: int):
	chosen = index
	picks = []
	_targets()

func _targets():
	valid = [] if chosen == -2 else g.actions.targets(chosen,picks)
	_preview()
	queue_redraw()

func _preview():
	_clear_preview()
	if chosen == -2 or screen != "" or g.phase != "battle": return
	var path = picks.duplicate()
	if not valid.is_empty():
		if typeof(valid[0]) == TYPE_INT:
			if not hovered.begins_with("card:"): return
			var idx = int(hovered.get_slice(":",1))
			if idx not in valid: return
			path.append(idx)
		elif cell in valid: path.append(cell)
		else: return
	if not g.actions.legal(chosen,path): return
	preview = Run.new()
	preview.simulating = true
	preview.restore(g.snapshot())
	preview.play(chosen,path)

func _play(path: Array):
	var before = g.enemies.size()
	var pos = g.player
	if g.play(chosen,path):
		var cue = "land" if pos != g.player else "use"
		if g.enemies.size() < before: cue = "death"
		if g.phase in ["win","reward"]: cue = "victory"
		audio.play_cue(cue,clock)
		_changed()

func _pick(value):
	if value not in valid: return
	var next = picks + [value]
	if g.actions.legal(chosen,next):
		_play(next)
	else:
		picks = next
		_targets()

func _card(index: int):
	if index < -1 or index >= g.hand.size() or (index == -1 and g.free_used): return
	if not valid.is_empty() and typeof(valid[0]) == TYPE_INT and index in valid:
		_pick(index)
	elif index == chosen and g.actions.legal(index,[]):
		_play([])
	else:
		_select(index)

func _click(action: String):
	if action.is_empty(): return
	var value = action.get_slice(":",1)
	audio.play_cue("select",clock)
	match action.get_slice(":",0):
		"role": g.role = value
		"start":
			if save_data.is_empty(): _fresh()
			else: screen = "replace"
		"new": _fresh()
		"continue":
			if save_data.is_empty(): return
			g.restore(save_data.now)
			g.opening = save_data.opening
			g.history.clear()
			_changed()
		"back":
			get_tree().change_scene_to_file("res://main.tscn")
			return
		"exit":
			var old_role = g.role
			g.dispose()
			g = Run.new()
			g.role = old_role
			_changed()
		"inspect":
			screen = "catalog"
			tab = "战斗牌" if g.phase == "start" else "我的牌组"
			page = 0
			pinned = ""
		"tab":
			tab = value
			page = 0
			pinned = ""
		"page":
			page = int(value)
			pinned = ""
		"info": pinned = action
		"trial": _trial(value)
		"help": screen = "help"
		"sound": audio.toggle_mute()
		"close": screen = ""
		"threats": threats = not threats
		"card": _card(int(value))
		"cast": _play([])
		"drop","cycle":
			if g.cycle(chosen,action == "cycle"): _changed()
		"turn":
			var life = g.lives
			g.end_turn()
			audio.play_cue("hurt" if life > g.lives else "draw",clock)
			_changed()
		"undo":
			if g.undo(): _changed()
		"restart":
			if g.phase == "battle": screen = "retry"
			else:
				g.restart()
				_changed()
		"retry":
			g.restart()
			_changed()
		"reward":
			reward = "" if reward == value else value
			remove = -1
			if not g.can_pair(reward,policy): policy = ""
		"foe":
			policy = "" if policy == value else value
			if not g.can_pair(reward,policy):
				reward = ""
				remove = -1
		"remove": remove = int(value)
		"claim":
			if g.claim(reward,policy,remove): _changed()
	hovered = ""
	zones.clear()
	queue_redraw()

func _cancel():
	if screen != "": _click("close")
	elif g.phase == "battle": _select(-2)
	elif g.phase != "start": _click("exit")

func _unhandled_key_input(event):
	if not event.pressed or event.echo: return
	audio.unlock()
	var key = event.keycode
	if key == KEY_ESCAPE: _cancel()
	elif screen != "": return
	elif g.phase == "battle":
		if key == KEY_SPACE: _click("turn")
		elif key == KEY_Z: _click("undo")
		elif key == KEY_ENTER: _play([])
		elif key >= KEY_1 and key <= KEY_7: _card(key - KEY_1 - 1)
		else: return
	else: return
	get_viewport().set_input_as_handled()

func _gui_input(event):
	if not (event is InputEventMouse or event is InputEventScreenTouch): return
	pointer = event.position
	var target = ""
	for item in zones:
		if item[0].has_point(pointer):
			target = item[1]
			break
	var p = Vector2i(((pointer - Board.ORIGIN)/Board.STEP).round())
	if not Run.R.inside(p) or screen != "" or g.phase != "battle": p = NONE
	if target != hovered or p != cell:
		cell = p
		hovered = target
		_preview()
		queue_redraw()
	if event is InputEventMouseMotion: return
	if not event.pressed: return
	audio.unlock()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel()
			return
		if event.button_index != MOUSE_BUTTON_LEFT: return
	if target != "": _click(target)
	elif cell != NONE and not valid.is_empty() and typeof(valid[0]) == TYPE_VECTOR2I: _pick(cell)

func _process(delta: float):
	clock += delta
	if g.phase == "battle" and screen == "" and clock > refresh:
		refresh = clock + 0.09
		queue_redraw()

func label(txt: String, rect: Rect2, sz: int, col: Color, align: int = 1):
	var y = rect.position.y + (rect.size.y - font.get_height(sz))*0.5 + font.get_ascent(sz)
	draw_string(font,Vector2(rect.position.x,roundf(y)),txt,align,rect.size.x,sz,col)

func wrap_text(txt: String, rect: Rect2, sz: int, col: Color, lines: int = 3):
	var row = ""
	var y = rect.position.y
	var step = minf(float(sz)+6,rect.size.y/lines)
	var i = 0
	for ch in txt:
		if ch == "\n" or font.get_string_size(row + ch,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x > rect.size.x:
			if i == lines-1:
				row = row.left(maxi(0,row.length()-1))+"…"
				break
			label(row,Rect2(rect.position.x,y,rect.size.x,step),sz,col,0)
			i += 1
			y += step
			row = ""
			if ch == "\n": continue
		row += ch
	label(row,Rect2(rect.position.x,y,rect.size.x,step),sz,col,0)

func box(rect: Rect2, fill: Color, radius: int = 8, stroke: Color = Color.TRANSPARENT, width: int = 1):
	var style = StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	if stroke.a:
		style.border_color = stroke
		style.set_border_width_all(width)
	draw_style_box(style,rect)

func zone(rect: Rect2, action: String):
	zones.append([rect,action])

func btn(rect: Rect2, caption: String, action: String, primary: bool = false, enabled: bool = true):
	var hot = hovered == action and enabled
	var outline = JADE if hot or primary else RULE
	var fg = SHEET if primary else JADE
	var bg = (Color("287c66") if hot else JADE) if primary else (Color("e4efe6") if hot else SHEET)
	box(rect,bg if enabled else Color("eae6db"),7,outline if enabled else RULE)
	label(caption,rect,18 if rect.size.y >= 42 else 16,fg if enabled else Color("8d8a80"))
	if enabled: zone(rect,action)

func _draw():
	zones.clear()
	draw_rect(Rect2(0,0,1280,940),PAPER)
	match screen:
		"catalog": Catalog.paint(self,g,tab,page,hovered if hovered != "" else pinned)
		"help": _help()
		"replace","retry": _confirm()
		_:
			match g.phase:
				"start": Start.paint(self,g,hovered,save_info)
				"reward": Rewards.paint(self,g,reward,policy,remove,hovered)
				"battle": _battle()
				_: _finish()

func _top():
	box(Rect2(22,16,48,48),RED,6)
	label("弈",Rect2(22,15,48,48),29,SHEET)
	label(("试牌 · "+g.demo) if g.demo != "" else "九 战　/　第 %d 战" % g.stage,Rect2(84,11,254,34),22,INK,0)
	var battle = "演练阵" if g.demo and g.cards[g.demo].kind != "敌策" else g.army.title(g.stage)
	label("%s　·　第 %d 回合" % [battle,g.turn],Rect2(85,43,245,25),16,MUTED,0)
	for i in 9:
		var center = Vector2(400 + i*60,38)
		if i > 0: draw_line(center-Vector2(40,0),center-Vector2(20,0),RULE,2)
		var col = RED if i % 3 == 2 else JADE
		draw_circle(center,15,col if i < g.stage else SHEET,true,-1,true)
		draw_arc(center,19 if i%3==2 else 15,0,TAU,48,col if i < g.stage or i%3==2 else RULE,1.4,true)
		label(str(i+1),Rect2(center-Vector2(15,16),Vector2(30,30)),16,SHEET if i < g.stage else col)
	btn(Rect2(953,19,108,42),"牌组图鉴","inspect")
	btn(Rect2(1071,19,83,42),"规则","help")
	btn(Rect2(1164,19,94,42),"返回","exit")

func _line(text: String, x: float, y: float, size_pt: int = 16, color: Color = INK):
	label(text,Rect2(x,y,277,26),size_pt,color,0)

func _tags(group: Array, y: int, col: Color):
	var names = []
	for n in group:
		if n in names: continue
		names.append(n)
	if names.is_empty(): _line("尚未获得",41,y,15,MUTED)
	for i in mini(names.size(),8):
		var n = names[i]
		var code = "tag:" + n
		var rect = Rect2(40 + (i%2)*138,y+floori(i/2.0)*31,131,27)
		box(rect,Color(col,0.14 if hovered == code else 0.065),4)
		var caption = n + (" ×%d" % group.count(n) if group.count(n)>1 else "")
		label(caption,rect,15,col)
		zone(rect,code)

func _status():
	var danger = g.enemies.filter(func(e): return not Run.R.is_object(e) and Run.R.attacks(e,g.player,g.enemies))
	box(Rect2(22,82,305,192),SHEET,9,RULE)
	var who = ("炮车 · "+g.mode+"形态") if g.role=="炮车" else ("帅" if g.role=="将" else "马")
	_line(who,41,102,23,INK)
	var condition = "安全" if danger.is_empty() else "被将 ×%d" % danger.size()
	label(condition,Rect2(200,98,106,34),17,JADE if danger.is_empty() else RED,2)
	_line("命　%d / %d" % [g.lives,g.max_lives],41,148,22,RED)
	label("气　%d" % g.energy,Rect2(180,146,125,30),22,JADE,2)
	var track = Rect2(42,188,264,6)
	box(track,Color("e9dfcd"),3)
	track.size.x *= float(g.lives)/g.max_lives
	box(track,RED,3)
	var extra = []
	if g.shields: extra.append("固守 %d" % g.shields)
	if g.b.get("tuna",0): extra.append("吐纳 %d" % g.b.tuna)
	if g.t.get("loaded",false): extra.append("已装填")
	_line("位移 %d 次　" % g.moves + "  ".join(extra),41,205,16,JADE)
	_line({"将":"移动不抽牌，回合末抽 2 张","马":"每次主动位移抽 1 张，回合末不抽","炮车":("车移动抽 1 张" if g.mode=="车" else "炮移动不抽牌")+"，回合末抽 1 张"}[g.role],41,235,15,MUTED)
	box(Rect2(22,288,305,435),SHEET,9,RULE)
	_line("我方状态　%d" % g.passives.size(),41,306,18,JADE)
	_tags(g.passives,344,JADE)
	draw_line(Vector2(42,479),Vector2(306,479),RULE)
	_line("敌策　%d" % g.edicts.size(),41,491,18,RED)
	_tags(g.edicts,528,RED)
	btn(Rect2(40,667,269,38),"显示威胁范围" if not threats else "收起威胁范围","threats")

func _name(index: int) -> String:
	if index == -1: return g.free_name()
	return g.hand[index] if index >= 0 and index < g.hand.size() else ""

func _advice() -> String:
	if chosen == -2: return "选一张牌，查看可用目标"
	if g.actions.cost(chosen)>g.energy: return "气不足，可换牌或结束回合"
	if g.actions.legal(chosen,[]): return "再次点牌或按回车打出"
	if valid.is_empty(): return "当前无合法目标或未满足条件"
	match _name(chosen):
		"调息": return "点击另一张普通手牌弃置"
		"钩爪": return "选一枚棋子作为支点" if not picks else "选择落点"
		"千里行": return "选择第一次落点" if not picks else "选择第二次落点"
		"借势": return "选择移动落点" if not picks else "选择炮击目标"
		"捉双": return "选择第一名敌人" if not picks else "选择第二名敌人"
		"血锋": return "选择一条高亮射线"
	return "点击棋盘高亮位置"

func _details():
	box(Rect2(953,82,305,211),SHEET,9,RULE)
	var e = g.at(cell)
	var n = _name(chosen)
	if hovered.begins_with("card:"): n = _name(int(hovered.get_slice(":",1)))
	if hovered.begins_with("tag:"): n = hovered.get_slice(":",1)
	if not e.is_empty() and not Run.R.is_object(e):
		_line("%s　%d / %d 命" % [g.army.UNIT[e.kind],e.hp,e.max_hp],972,103,21,RED)
		var protectors = g.fx.guards(e)
		_line("受 %d 子保护　剩余护甲 %d" % [protectors.size(),g.fx.armor(e)],972,143,16,GOLD)
		_line("行动倒计时 %d　周期 %d" % [e.cd,e.period],972,172,16,MUTED)
		var result = "金线标出守卫，截断可破甲"
		if preview:
			var after = preview.enemies.filter(func(x): return e.uid == x.uid)
			result = "预计击杀" if after.is_empty() else "预计剩余 %d 命　护甲 %d" % [after[0].hp,preview.fx.armor(after[0])]
		_line(result,972,211,17,JADE)
	elif n != "":
		var c = g.cards[n]
		_line(n,972,101,22,INK)
		label(c.grade+" · "+c.type,Rect2(1070,102,168,26),15,GOLD,2)
		wrap_text(c.effect,Rect2(972,143,268,96),17,INK,4)
	else:
		_line("战局提示",972,102,21,INK)
		wrap_text("击败敌将即可过关。敌子右上角为行动倒计时，金色数字为护甲。悬停查看守卫关系。",Rect2(972,143,268,102),16,MUTED,4)
	_line(_advice(),972,252,16,JADE)
	btn(Rect2(953,306,99,40),"打出","cast",true,chosen >= 0 and g.actions.legal(chosen,[]))
	btn(Rect2(1058,306,97,40),"弃牌 1气","drop",false,chosen>=0 and g.energy>=1 and _name(chosen) not in Run.TEMP)
	btn(Rect2(1161,306,97,40),"过牌 3气","cycle",false,chosen>=-1 and g.energy>=3)
	box(Rect2(953,360,305,232),SHEET,9,RULE)
	_line("战报",972,375,18,INK)
	var alerts = g.army.warnings()
	if g.demo != "":
		wrap_text(g.opening.notes.back(),Rect2(972,409,270,72),16,JADE,3)
		var report = alerts + g.notes.slice(g.opening.notes.size())
		for i in mini(4,report.size()): _line(report[-1-i],972,553-i*24,15,MUTED)
		return
	if save_fail: alerts.push_front("存档不可用，请勿关闭窗口")
	var rows = mini(3,alerts.size())
	for i in rows: _line(alerts[i],972,409+i*24,15,RED)
	var log_rows = mini(7-rows,g.notes.size())
	for i in log_rows: _line(g.notes[i-log_rows],972,409+(rows+i)*24,15,MUTED if i<log_rows-1 else INK)
	btn(Rect2(953,607,147,44),"悔棋  Z","undo",false,not g.history.is_empty())
	btn(Rect2(1111,607,147,44),"重开本战","restart")
	btn(Rect2(953,663,305,60),"结束回合　空格","turn",true)

func _hand():
	_line("手牌　%d / 6" % g.hand.size(),23,731,16,INK)
	label("数字键选牌　·　右键取消　·　满手停抽",Rect2(303,731,674,26),15,MUTED)
	label("牌库 %d　　弃牌堆 %d" % [g.deck.size(),g.discard.size()],Rect2(960,731,295,26),16,MUTED,2)
	for i in range(-1,g.hand.size()):
		var n = _name(i)
		var c = g.cards[n]
		var code = "card:"+str(i)
		var used = i==-1 and g.free_used
		var selected = chosen == i
		var toss = valid.size()>0 and typeof(valid[0])==TYPE_INT and i in valid
		var col = JADE if c.type=="移动" else (RED if c.type=="攻击" else GOLD)
		var area = Rect2(22+(i+1)*178,765,168,156)
		var cost = g.actions.cost(i)
		var ink = MUTED if used or cost>g.energy else col
		if selected or hovered == code: area.position.y -= 5
		box(area,Color("e8e3d7") if used else SHEET,8,ink if selected or hovered == code or toss else RULE,3 if selected else 1)
		if not used: zone(area,code)
		var pos = area.position
		draw_circle(pos+Vector2(24,25),15,ink,true,-1,true)
		label(str(cost),Rect2(pos+Vector2(8,8),Vector2(32,32)),18,SHEET)
		label(n,Rect2(pos+Vector2(46,6),Vector2(116,36)),20,ink,0)
		wrap_text(c.effect,Rect2(pos+Vector2(12,48),Vector2(144,80)),15,MUTED if used else INK,4)
		var kind = "已用" if used else ("可弃置" if toss else ("免费步" if i == -1 else c.type))
		label("%d　·　%s" % [i+2,kind],Rect2(pos+Vector2(12,125),Vector2(144,24)),14,ink,0)
	if g.hand.is_empty():
		var tip = "使用左侧免费步，移动后抽牌" if g.role=="马" or (g.role=="炮车" and g.mode=="车") else "可使用左侧免费步，结束回合后抽牌"
		if g.free_used: tip = "手中暂无牌，结束回合可恢复免费步"
		label(tip,Rect2(244,810,920,58),20,MUTED)

func _battle():
	_top()
	_status()
	var n = _name(chosen)
	var moving = n != "" and g.cards[n].type=="移动" and (n!="借势" or not picks)
	var tiles = valid if valid.is_empty() or typeof(valid[0])==TYPE_VECTOR2I else []
	Board.paint(self,g,{"hover":cell,"targets":tiles,"picks":picks,"forecast":forecast,"preview":preview,
		"selected":chosen!=-2,"show_threats":threats,"clock":clock,"moving":moving})
	_details()
	_hand()

func _finish():
	var won = g.phase=="win"
	var title = ("九战告捷" if not g.demo else "试牌告捷") if won else "兵败重整"
	box(Rect2(236,156,808,618),SHEET,14,RULE)
	label(title,Rect2(260,214,760,84),46,JADE if won else RED)
	label("%s　·　第 %d 战　%s　·　第 %d 回合" % [g.role,g.stage,g.army.title(g.stage),g.turn],Rect2(260,318,760,44),24,INK)
	label("战斗牌 %d　　　状态 %d　　　敌策 %d" % [g.collection.size(),g.passives.size(),g.edicts.size()],Rect2(260,378,760,46),19,MUTED)
	for i in mini(g.notes.size(),3): label(g.notes[-1-i],Rect2(290,510-i*28,700,27),17,MUTED)
	btn(Rect2(365,582,263,54),"查看牌组","inspect")
	btn(Rect2(652,582,263,54),"返回选将","exit",won)
	if not won:
		btn(Rect2(365,650,263,54),"悔棋","undo",false,not g.history.is_empty())
		btn(Rect2(652,650,263,54),"重开本战","restart",true)

func _confirm():
	var retry = screen == "retry"
	box(Rect2(278,288,724,344),SHEET,12,RULE)
	label("重开本战" if retry else "开始新征程",Rect2(301,340,678,46),30,INK)
	label("回到本战开始时，牌序和敌阵不变。" if retry else "将替换九战存档　"+save_info,Rect2(301,410,678,40),19,MUTED)
	btn(Rect2(383,510,240,53),"取消","close")
	btn(Rect2(657,510,240,53),"重开" if retry else "开始","retry" if retry else "new",true)

func _help():
	label("九 战　·　行 棋 要 诀",Rect2(170,62,940,65),34,INK)
	var lessons = [
		["胜负","击败敌将即可过关，生命会带到下一战。第三、六战迎战首领，第九战决胜。"],
		["出牌","每回合有一个免费步和 3 气。点击牌再选高亮位置，部分牌需要选两次。没有目标的牌再点一次打出。数字键 1 到 7 选牌，右键取消，空格结束回合。"],
		["抽牌","空手开战，满 6 张停抽，手牌跨回合保留。普通牌用后进弃牌堆，牌库抽空后洗回。花 1 气弃置一张普通牌，或花 3 气过牌并抽一张。"],
		["敌阵","敌子倒计时归零行动。悬停敌子查看守卫，能按象棋规则吃到同伴位置的敌子会保护它，每回合抵挡 1 点伤害。截断连线可以当场破甲。"],
		["战后","可从三张奖励中选一，也可回血、删牌或放弃。无论如何都要选一张敌策。稀有牌至少配中策，传说牌配重策。状态牌常驻生效，不占手牌。"],
		["试牌","九战自动单独存档。主菜单图鉴可以点选单张牌进入预设棋局，试牌不占存档。"]
	]
	for i in lessons.size():
		var y = 155+i*103
		box(Rect2(119,y,1042,94),SHEET,7,RULE)
		label(lessons[i][0],Rect2(138,y,100,94),22,JADE)
		wrap_text(lessons[i][1],Rect2(260,y+16,870,66),18,INK,3)
	btn(Rect2(326,812,291,56),"声音关闭" if audio.muted else "声音开启","sound")
	btn(Rect2(654,812,291,56),"返回棋局","close",true)
