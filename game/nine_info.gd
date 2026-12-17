extends "res://board_info.gd"
## 九战只提供自己的状态、标签、预告与结算预览。棋子、血条、悬停与长按
## 均交由原有 BoardInfo / InformationPopup 显示。
const ICONS = {
	"长生玉玺":"longevity_seal", "替命金符":"life_talisman", "行军虎符":"tiger_tally",
	"追风蹄铁":"wind_horseshoe", "踏阵长缨":"battle_tassel", "镇关炮印":"gate_cannon_seal",
	"连环炮":"chain_fire_fuse"
}
const ONCE = {
	"临阵不退":"stand", "借阵":"borrowed", "左右开弓":"forked", "断援":"severed",
	"深入敌阵":"crowded", "燃志":"fervor", "犒军":"heal_drawn", "连环炮":"shot_returned",
	"移形换位":"pack_used", "乘隙":"opening_used", "抢占要津":"survey_used"
}
const ARMOR = Color("916024")
const HEALTH_SOURCES = {
	"g":["坚城","宫廷卫队","忠烈","拱卫王城"],
	"a":["护驾","忠烈","禁军","重甲亲卫"],
	"e":["护驾","中军厚阵","象阵","重甲亲卫"],
	"p":["披甲"], "q":["披甲"], "h":["精骑","中军厚阵"],
	"r":["重装","战车护卫"], "c":["重装"]
}
var _preview_key = []
var _result: Dictionary = {}
var _captions = []
var _warnings = []
var _bottom = 0.0

func begin_battle():
	tag_cache_key.clear()
	_preview_key.clear()
	_result.clear()

func bleed_status(enemy: Dictionary) -> Dictionary:
	var bleed = enemy.get("bleed", [])
	return {"this_end":bleed.size(), "next_end":bleed.count(2)}

func enemy_statuses(enemy: Dictionary) -> Array:
	var result = super.enemy_statuses(enemy)
	if R.is_object(enemy): return result
	var g = game.g
	var defense = g.fx.armor_info(enemy)
	if defense.cap > 0:
		var names = []
		for e in g.enemies:
			if e.uid in defense.incoming: names.append("%s（%d，%d）" % [game.piece_name(e.kind),e.pos.x+1,e.pos.y+1])
		var line = "本轮剩余护甲 %d / %d。" % [defense.remaining,defense.cap]
		if names: line += "守卫来自%s。" % "、".join(names)
		if "结阵" in defense.bonuses: line += "正在保护 %d 枚友军。" % defense.outgoing.size()
		if defense.bonuses: line += "护甲加成　"+"、".join(defense.bonuses)
		result.push_front({"key":"armor","glyph":str(defense.remaining),"color":ARMOR if defense.remaining else T.LIGHT,
			"line":line})
	if enemy.get("vulnerable",false):
		result.append({"key":"vulnerable","glyph":"裂","color":T.DANGER,"line":"易伤，下一次受击伤害 +1。"})
	if enemy.uid in g.t.get("marks",[]):
		result.append({"key":"marks","glyph":"隙","color":T.SAFE,"line":"乘隙已标记，本轮下次攻击牌命中时伤害 +1。"})
	if enemy.uid in g.t.get("sights",[]):
		result.append({"key":"sights","glyph":"炮","color":T.SAFE,"line":"抢占要津已标记，本轮首次炮击命中标记目标时伤害 +1。"})
	return result

func enemy_info(enemy: Dictionary) -> Dictionary:
	var info = super.enemy_info(enemy)
	if R.is_object(enemy): return info
	var source = enemy.get("source","基础")
	info.lines.push_front("基础阵容" if source == "基础" else "来自「%s」" % source)
	# Name the policies behind buffs as well as the card that supplied the unit.
	var effects = []
	var buffs = ["百战之师"] + HEALTH_SOURCES.get(enemy.kind,[])
	if enemy.get("bronze",false): buffs.append("铜墙铁壁")
	if enemy.get("base_hp", game.g.army.HEALTH[enemy.kind]) == 1: buffs.append("久经沙场")
	if enemy.kind != "q": buffs.append("催阵")
	if enemy.kind == "h": buffs.append("快马")
	if enemy.get("fast_start",false): buffs.append("兵贵神速")
	if enemy.kind not in ["g","q"] and game.g.b.army.get("march",false): buffs.append("全军出击")
	if enemy.kind in ["p","q"] and enemy.get("crossed",false): buffs.append("老卒")
	if enemy.kind == "p" and enemy.get("steps",0) < 3: buffs.append("冲锋")
	for n in buffs:
		var count: int = game.g.edicts.count(n)
		if count > 0: effects.append(n + (" ×%d" % count if count>1 else ""))
	if effects: info.lines.append("敌策加成　"+"、".join(effects))
	_event_hints(enemy,info.lines)
	if R.attacks(enemy,game.player,game.enemies):
		info.lines.append("正在将军。攻击不受移动倒计时限制。")
	return info

func _event_hints(enemy: Dictionary, lines: Array):
	var g = game.g
	var state = g.b.army
	var falls = []
	if enemy.kind in ["p","q","h"] and not enemy.get("crossed",false):
		var crossing = ["骑踏先锋"] if enemy.kind == "h" else ["老卒","骑兵增援","轻骑渡河","炮火掩护"]
		var active = crossing.filter(func(n): return g.has(n))
		if active: lines.append("首次过河触发　"+"、".join(active))
	if enemy.kind in ["p","q"]:
		if g.has("升骑"): lines.append("升骑　抵达底线后变为马，返回河岸。")
		if g.has("败军重整") and state.get("lost_pawns",0) % 3 == 2: falls.append("败军重整")
	if enemy.kind == "h":
		if g.has("步骑协同"): falls.append("步骑协同")
		if g.has("骑炮协同") and state.get("lost_horses",0) < 2: falls.append("骑炮协同")
	if enemy.kind == "g":
		if g.has("军令如山") and not state.get("command",false): lines.append("军令如山　首次失血后余部倒计时归 1。")
		return
	if g.has("补防") and enemy.kind in ["a","e"]: falls.append("补防")
	if g.has("禁军出动") and not state.get("palace",false) and enemy.pos.x in [3,4,5] and enemy.pos.y <= 2:
		falls.append("禁军出动")
	if g.has("困兽"):
		for general in g.enemies:
			if general.kind == "g" and enemy.uid in g.fx.guards(general): falls.append("困兽")
	if falls: lines.append("阵亡触发　"+"、".join(falls))

func player_statuses() -> Array:
	var statuses = super.player_statuses()
	var g = game.g
	for s in statuses:
		if s.key == "guard": s.line = "固守，本回合不能移动，可再抵挡 %d 次受击。自损不抵挡。" % g.shields
	if g.t.get("bait",false):
		statuses.append({"key":"bait","glyph":"饵","color":T.SAFE,"line":"以身作饵，本轮下一张攻击牌少花 1 气。"})
	for n in ["移形换位","踏遍山河","踏阵长缨","镇关炮印"]:
		if g.t.get({"移形换位":"pack_discount","踏遍山河":"roam","踏阵长缨":"tassel","镇关炮印":"gate"}[n],false):
			statuses.append({"key":n,"glyph":n.left(1),"color":T.SAFE,"line":n+"，"+_progress(n)})
	return statuses

func player_info() -> Dictionary:
	var g = game.g
	var lines = ["生命 %d / %d　能量 %d　主动位移 %d 次" % [g.lives,g.max_lives,g.energy,g.moves], g.cards[g.free_name()].effect]
	for status in player_statuses(): lines.append(status.line)
	if R.threatened(g.player,g.enemies): lines.append("正在被将。未能抵挡的攻击会扣 1 命，并迫使我方退到最近的安全格，无处可退则落败。")
	return {"key":"player","title":"我方 · "+(g.mode+"形态" if g.role=="炮车" else g.role),"lines":lines,"anchor":piece_rect(g.player)}

func _progress(n: String) -> String:
	var g = game.g
	var fresh = maxi(0,g.t.get("visited",[]).size()-1)
	match n:
		"替命金符","力挽狂澜":
			return "本战已触发" if g.b.get("saved" if n=="替命金符" else "rally",false) else "本战尚未触发"
		"行军虎符": return "已累计移动 %d / 3 次" % g.b.get("tiger",0)
		"踏遍山河":
			if g.t.get("roam",false): return "下一张攻击牌无视护甲并额外造成 2 伤"
			return "本轮已触发" if fresh>=3 else "新落点 %d / 3" % fresh
		"追风蹄铁": return "本轮已触发" if fresh>=2 else "新落点 %d / 2" % fresh
		"踏阵长缨":
			if g.t.get("tassel",false): return "下一张攻击牌额外造成 1 伤"
			return "本轮已触发" if g.moves>=2 else "主动位移 %d / 2" % g.moves
		"镇关炮印": return "下次炮击少花 1 气" if g.t.get("gate",false) else "本轮无折扣"
		"移形换位":
			if g.t.get("pack_discount",false): return "下次炮转车少花 1 气"
		"乘隙","抢占要津":
			var marked = g.t.get("marks" if n=="乘隙" else "sights",[])
			var count = g.enemies.filter(func(e): return e.uid in marked).size()
			if count: return "标记 %d 名敌子" % count
	if ONCE.has(n): return "本轮已触发" if g.t.get(ONCE[n],false) else "本轮尚未触发"
	return ""

func _tags(group: Array, title: String) -> Array:
	var tags = []
	var summary = []
	var g = game.g
	var placed = {}
	for n in group:
		if placed.has(n): continue
		placed[n] = true
		var c: Dictionary = g.cards[n]
		var label = n + (" ×%d" % group.count(n) if group.count(n)>1 else "")
		var lines = [c.effect]
		if not c.detail.is_empty(): lines.append(c.detail)
		var note = _progress(n)
		if note != "": lines.append(note)
		summary.append(label+"　"+c.effect)
		tags.append({"key":"mechanism:"+n,"label":label,"title":label+" · "+title,"lines":lines,"icon":ICONS.get(n,"")})
	if game.mobile_layout and not tags.is_empty():
		return [{"key":"mechanism:"+title,"label":title+" %d" % group.size(),"title":title,"lines":summary}]
	return tags

func mechanism_tags() -> Array:
	return _tags(game.g.passives,"状态牌") + _tags(game.g.edicts,"敌策")

func tag_items() -> Array:
	var g = game.g
	var key = [g.passives.hash(),g.edicts.hash(),g.t.hash(),g.b.hash(),g.moves,g.turn,g.enemies.hash(),game.ui_size]
	if key == tag_cache_key: return tag_cache
	tag_cache_key = key
	tag_cache_builds += 1
	tag_cache = []
	_captions = []
	_warnings = g.army.warnings()
	_bottom = 123.0
	var x = 410 if game.compact_landscape else 180
	for title in ["状态牌","敌策"]:
		var tags = _tags(g.passives if title == "状态牌" else g.edicts,title)
		if tags.is_empty(): continue
		if game.mobile_layout:
			tags[0].anchor = Rect2(x,82 if game.compact_landscape else 89,82,19)
			x += 90
		else:
			_captions.append([title, _bottom])
			_bottom += 10
			for i in tags.size():
				var item = tags[i]
				item.anchor = Rect2(24 + (i % 3) * 109,_bottom + floori(i / 3.0) * 28,102,20)
				if item.icon != "": item.label = "　　"+item.label
			_bottom += ceili(tags.size()/3.0)*28 + 24
		tag_cache.append_array(tags)
	return tag_cache

func draw_hud():
	if game.phase != "play": return
	super.draw_hud()
	if game.mobile_layout: return
	var g = game.g
	game.text_at(Vector2(24,91),"手牌 %d / 6　牌库 %d　弃牌堆 %d" % [g.hand.size(),g.deck.size(),g.discard.size()],16,T.LIGHT)
	for row in _captions:
		game.text_at(Vector2(24,row[1]),row[0],16,T.SAFE if row[0]=="状态牌" else T.DANGER)
	for item in tag_cache:
		if item.icon != "":
			game.draw_texture_rect(game.treasureui.ICONS[item.icon],Rect2(item.anchor.position+Vector2(6,-1),Vector2(22,22)),false)
	var y = _bottom
	if g.demo != "" and not g.opening.is_empty():
		game.text_at(Vector2(24,y),"试演 · "+g.demo,16,T.HEADING)
		game.wrapped_text(g.opening.notes.back(),Rect2(24,y+10,320,85),15,T.LIGHT)
		y += 112
	elif g.edicts.is_empty():
		game.wrapped_text("敌方以一将两马三卒开局。战后所选的敌策将在后续战斗中持续生效。",Rect2(24,y,320,64),15,T.LIGHT)
	for msg in _warnings:
		if y > 551: break
		game.text_at(Vector2(24,y),msg,14,T.DANGER)
		y += 22

func markers() -> Array:
	var result = []
	for order in game.g.b.get("army",{}).get("pending",[]):
		if R.inside(order.pos):
			result.append({"kind":"reinforcement","pos":order.pos,"label":"援","order":order})
	return result

func marker_info(marker: Dictionary) -> Dictionary:
	var o: Dictionary = marker.order
	var lines = ["第 %d 回合末增援一枚%s。" % [o.due,game.piece_name(o.kind)]]
	lines.append("占住此格可阻止增援。" if o.blockable else "此格被占时另选合法位置。")
	return {"key":"marker:"+str(o.pos),"title":"援军 · "+o.source,"lines":lines,"anchor":piece_rect(marker.pos)}

# Compare stable identities, not array indices. A capture, a shove or a newly
# severed guard can change several other preview results at the same time.
func preview(index: int, target: Vector2i) -> Dictionary:
	if game.screen != "game" or game.phase != "play" or game.input_lock > 0 or game.navigation_lock > 0: return {}
	if game.presentation.active() or game.card_picker.active or game.encounter_info_open: return {}
	if index < -1 or index >= game.hand.size(): return {}
	var g = game.g
	if index >= 0 and game.hand[index] in g.actions.SELF and not game.gesture.dragging: target = g.player
	if not R.inside(target): return {}
	var trial = game.nine_preview(index,target)
	if trial == null: return {}
	var key = [trial.get_instance_id(),index,target,g.enemies.hash(),trial.enemies.hash(),g.lives,trial.lives]
	if key == _preview_key: return _result
	_preview_key = key
	var affected = []
	var lines = []
	var links = []
	var after = {}
	for e in trial.enemies: after[e.uid] = e
	var strikes = {}
	for hit in trial.fx.impacts: strikes[hit.uid] = hit
	for e in g.enemies:
		if R.is_object(e): continue
		var next: Dictionary = after.get(e.uid,{})
		var guards: Array = g.fx.guards(e)
		var remaining: Array = trial.fx.guards(next)
		for uid in guards:
			if uid not in remaining: links.append([uid,e.uid,true])
		for uid in remaining:
			if uid not in guards: links.append([uid,e.uid,false])
		var hp = next.get("hp",0)
		var hit = strikes.get(e.uid,{})
		var spent = hit.get("blocked",0)
		var delayed = next.get("bleed",[]).size()>e.get("bleed",[]).size()
		if delayed or not hit.is_empty():
			var damage = hit.get("damage",0)
			# A pushed pawn can leave the board without being killed.
			var promoted = next.is_empty() and not hit.get("lethal",true) and e.kind in ["p","q"] and g.has("升骑")
			affected.append({"uid":e.uid,"pos":e.pos,"hp_before":e.hp,"hp_after":hp,"damage":damage,"down":next.is_empty() and not promoted,"delayed":delayed})
			var result = "击倒" if next.is_empty() else "剩余 %d 血" % hp
			if promoted: result = "升骑返回河岸"
			lines.append("本轮末和下轮末各结算 1 次流血。" if delayed else "%s受 %d 伤，%s。" % [game.piece_name(e.kind),damage,result])
		if spent > 0: lines.append("守卫护甲抵挡 %d 点伤害。" % spent)
		if hp > e.hp: lines.append("%s将恢复到 %d 血。" % [game.piece_name(e.kind),hp])
	if trial.phase == "battle":
		var calls = {}
		for order in trial.b.army.pending:
			if order not in g.b.army.pending: calls[order.source] = calls.get(order.source,0)+1
		for source in calls: lines.append("%s将增援 %d 枚棋子。" % [source,calls[source]])
	if g.lives != trial.lives: lines.append("我方剩余 %d 命。" % trial.lives)
	_result = {"card":g.free_name() if index<0 else game.hand[index],"target":target,"affected":affected,"lines":lines,
		"self_damage":maxi(0,g.lives-trial.lives),"self_defeat":trial.lives<=0,"links":links}
	return _result

func current_preview(target: Vector2i) -> Dictionary:
	if game.gesture.dragging and game.gesture.free_move: return preview(-1,game.gesture.preview_target())
	return super.current_preview(target)

func draw_signals():
	super.draw_signals()
	if game.phase != "play" or game.input_lock > 0: return
	var focus: Vector2i = game.gesture.target_cell() if game.gesture.dragging else game.hover
	var data = current_preview(focus)
	var links: Array = data.get("links",[]).duplicate()
	var g = game.g
	var inspected: Dictionary = g.at(focus)
	if not inspected.is_empty():
		var defense = g.fx.armor_info(inspected)
		for uid in defense.incoming:
			if [uid,inspected.uid,true] not in links: links.append([uid,inspected.uid,false])
		if "结阵" in defense.bonuses:
			for uid in defense.outgoing:
				if uid not in defense.incoming and [inspected.uid,uid,true] not in links:
					links.append([inspected.uid,uid,false])
	if links.is_empty(): return
	var points = {}
	for e in g.enemies: points[e.uid] = game.cell_pos(e.pos)
	for link in links:
		if not points.has(link[0]) or not points.has(link[1]): continue
		var a: Vector2 = points[link[0]]
		var b: Vector2 = points[link[1]]
		if link[2]: game.draw_dashed_line(a,b,T.DANGER,2.0,5.0)
		else: game.draw_line(a,b,ARMOR,2.5,true)
		game.draw_arc(a,game.CELL*0.53,0,TAU,32,T.DANGER if link[2] else ARMOR,2.0,true)
