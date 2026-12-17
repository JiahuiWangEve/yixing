extends RefCounted
## Stateless resolver. Transient state belongs to the simulated run so that
## hover previews, undo, and actual actions see identical armor and triggers.
const R = preload("res://rules.gd")
var g
# Transient playback only. A healed or reinforced piece can end the action
# with more HP than it started with, even though it was actually struck.
var impacts: Array = []

func start_turn() -> void:
	if g.has("长生玉玺"):
		g.max_lives = 7
	for e in g.enemies:
		e.spent = 0
	g.t.visited = [g.player]
	g.t.gate = g.mode == "炮" and g.has("镇关炮印")
	g.t.marks = []
	g.t.sights = []

# A guard is a legal capture of the defended square, including screens made
# by the player. Only the amount already absorbed persists across moves.
func _links(e: Dictionary, incoming: bool) -> Array:
	var ids = []
	if e.is_empty() or R.is_object(e): return ids
	var board: Array = g.enemies.duplicate()
	board.append({"pos":g.player})
	for other in g.enemies:
		if R.is_object(other) or other.uid == e.uid: continue
		var linked = R.attacks(other,e.pos,board) if incoming else R.attacks(e,other.pos,board)
		if linked: ids.append(other.uid)
	return ids

func guards(e: Dictionary) -> Array:
	return _links(e, true)

func protects(e: Dictionary) -> bool:
	return not _links(e, false).is_empty()

# Shared with the HUD. A mutual pair must contain the same two pieces in both
# directions. Stunned pieces can still receive protection, but cannot give it.
func armor_info(e: Dictionary) -> Dictionary:
	var incoming = guards(e)
	var count = incoming.size()
	var outgoing = _links(e,false) if g.has("结阵") or g.has("相互照应") else []
	var bonuses = []
	var cap = int(count > 0)
	if count > 0:
		if g.has("严阵以待"):
			cap += 1
			bonuses.append("严阵以待")
		if count > 1 and g.has("层层设防"):
			cap += count - 1
			bonuses.append("层层设防")
		if count > 1 and e.kind == "g" and g.has("众星拱月"):
			cap += count - 1
			bonuses.append("众星拱月")
		if g.has("固守九宫") and e.pos.x >= 3 and e.pos.x <= 5 and e.pos.y <= 2:
			cap += 1
			bonuses.append("固守九宫")
		if g.has("相互照应") and incoming.any(func(uid): return uid in outgoing):
			cap += 1
			bonuses.append("相互照应")
	# A piece protecting two allies can gain its own point even when unguarded.
	if g.has("结阵") and outgoing.size() >= 2:
		cap += 1
		bonuses.append("结阵")
	cap = mini(cap,3)
	return {"incoming":incoming, "outgoing":outgoing, "bonuses":bonuses, "cap":cap,
		"remaining":maxi(0,cap-int(e.get("spent",0)))}

func armor(e: Dictionary) -> int:
	return armor_info(e).remaining

func _gain(source: String) -> void:
	g.energy += 1
	g.log_line(source + "　回1气")

func _bonus_draw(source: String) -> void:
	var count: int = g.hand.size()
	g.draw()
	if g.hand.size() > count: g.log_line(source + "　抽1张")

func heal(amount: int) -> int:
	var actual = clampi(amount, 0, maxi(0, g.max_lives - g.lives))
	if g.lives <= 0 or actual == 0: return 0
	g.lives += actual
	g.log_line("回复%d命" % actual)
	if g.phase == "battle" and g.has("犒军") and not g.t.get("heal_drawn", false):
		g.t.heal_drawn = true
		_bonus_draw("犒军")
	return actual

func lose(amount: int, voluntary: bool = true) -> void:
	if g.lives <= 0 or amount <= 0: return
	g.lives = maxi(0, g.lives - amount)
	if g.lives == 0 and g.has("替命金符") and not g.b.get("saved", false):
		g.b.saved = true
		g.lives = 1
		g.log_line("替命金符　保留1命")
	if voluntary and g.lives > 0 and g.has("燃志") and not g.t.get("fervor", false):
		g.t.pending_fervor = true

func _attack(card: String) -> bool:
	return g.cards.get(card, {}).get("type", "") == "攻击"

func cost(card: String, base_cost: int) -> int:
	var amount = base_cost
	if card == "炮击" and g.t.get("gate", false): amount -= 1
	if card == "转进" and g.mode == "炮" and g.t.get("pack_discount", false): amount -= 1
	if g.t.get("bait", false) and _attack(card): amount -= 1
	return maxi(0, amount)

func begin_card(card: String) -> void:
	var attack = _attack(card)
	var state = {"name":card, "attack":attack, "hp":g.lives, "bonus":0,
		"killed":false, "broken":[], "used_mark":false, "loaded":false}
	if attack:
		g.t.bait = false
		if g.has("临阵不退") and not g.t.get("stand", false) and R.threatened(g.player, g.enemies):
			g.t.stand = true
			state.bonus += 1
			g.log_line("临阵不退　伤害+1")
	if card == "炮击":
		g.t.gate = false
		if g.t.get("loaded", false):
			g.t.loaded = false
			state.loaded = true
			state.bonus += 1
	if card == "转进" and g.mode == "炮": g.t.pack_discount = false
	g.t.card = state

func finish_card(card: String) -> void:
	var state: Dictionary = g.t.card
	if state.used_mark: g.t.marks = []
	if not state.broken.is_empty():
		g.t.opening_used = true
		for e in g.enemies:
			if e.uid in state.broken: g.t.marks.append(e.uid)
		if not g.t.marks.is_empty(): g.log_line("乘隙　已标出破甲目标")
	if g.lives > 0 and state.attack and state.killed and state.hp == 1 and g.has("力挽狂澜") and not g.b.get("rally", false):
		g.b.rally = true
		g.log_line("力挽狂澜")
		heal(2)
	if g.t.get("pending_fervor", false):
		g.t.pending_fervor = false
		if g.lives > 0:
			g.t.fervor = true
			_gain("燃志")
	if card == "炮击" and state.killed and g.lives > 0 and g.enemies.any(func(e): return e.kind == "g"):
		if g.mode == "炮" and g.has("连环炮") and not g.t.get("shot_returned", false):
			g.t.shot_returned = true
			g.t.return_card = g.give("炮击")
			if g.t.return_card: g.log_line("连环炮　收回炮击")
		if state.loaded: _bonus_draw("装填击杀")
	g.t.erase("card")

func stance(mode: String) -> void:
	if g.mode == mode: return
	g.mode = mode
	g.t.gate = false
	if mode == "炮": g.t.deployed = true

func _cannon_range() -> Array:
	var ids = []
	for e in g.enemies:
		if not R.is_object(e) and R.blockers(g.player, e.pos, g.enemies) == 1:
			ids.append(e.uid)
	return ids

func _cut_edges(before: Dictionary) -> void:
	var broken = false
	var unguarded = false
	for e in g.enemies:
		if not before.has(e.uid): continue
		var now = guards(e)
		if now.is_empty(): unguarded = true
		for uid in before[e.uid]:
			if uid not in now: broken = true
	if broken and g.t.get("card", {}).get("name") == "借道" and not g.t.get("detour", false):
		g.t.detour = true
		_gain("借道")
	if unguarded and g.has("断援") and not g.t.get("severed", false):
		g.t.severed = true
		_gain("断援")

func _horse_landing(fresh: bool) -> void:
	if fresh and g.t.visited.size() == 3 and g.has("追风蹄铁"):
		_gain("追风蹄铁")
	if g.moves == 2 and g.has("踏阵长缨"):
		g.t.tassel = true
		g.log_line("踏阵长缨　下次攻击+1")
	if fresh and g.t.visited.size() == 4 and g.has("踏遍山河"):
		g.t.roam = true
		g.log_line("踏遍山河　下次攻击+2并无视护甲")
	var n = 0
	var forks = 0
	var horse = {"kind":"h", "pos":g.player}
	for e in g.enemies:
		if R.is_object(e): continue
		var d: Vector2i = (e.pos - g.player).abs()
		if maxi(d.x, d.y) <= 1: n += 1
		if R.attacks(horse, e.pos, g.enemies): forks += 1
	if n >= 2 and g.has("深入敌阵") and not g.t.get("crowded", false):
		g.t.crowded = true
		_gain("深入敌阵")
	if forks >= 2 and g.has("左右开弓") and not g.t.get("forked", false):
		g.t.forked = true
		_bonus_draw("左右开弓")

func move_to(p: Vector2i) -> void:
	if p == g.player: return
	var before = {}
	if (g.has("断援") and not g.t.get("severed", false)) or g.t.get("card", {}).get("name") == "借道":
		for e in g.enemies:
			var ids = guards(e)
			if not ids.is_empty(): before[e.uid] = ids
	var rook: bool = g.role == "炮车" and g.mode == "车"
	var survey: bool = rook and g.has("抢占要津") and not g.t.get("survey_used", false)
	var old = _cannon_range() if survey else []
	g.last_pos = g.player
	g.player = p
	g.moves += 1
	g.t.gate = false
	var fresh: bool = not g.t.visited.has(p)
	if fresh: g.t.visited.append(p)
	if g.role == "马" or rook: g.draw()
	if not before.is_empty(): _cut_edges(before)
	if g.role == "马": _horse_landing(fresh)
	if g.has("行军虎符"):
		g.b.tiger = (int(g.b.get("tiger", 0)) + 1) % 3
		if g.b.tiger == 0 and g.give("将步"): g.log_line("行军虎符　获得将步")
	g.t.sights = []
	if survey:
		for uid in _cannon_range():
			if uid not in old: g.t.sights.append(uid)
		if not g.t.sights.is_empty(): g.log_line("抢占要津　已标出新炮线")

func _shot_bonus(e: Dictionary) -> int:
	var bonus = 0
	if e.uid in g.t.sights:
		g.t.survey_used = true
		g.t.sights = []
		bonus += 1
		g.log_line("抢占要津　伤害+1")
	if g.has("借阵") and not g.t.get("borrowed", false):
		var step: Vector2i = (e.pos - g.player).sign()
		var p: Vector2i = g.player + step
		while R.inside(p) and p != e.pos and step != Vector2i.ZERO:
			var screen: Dictionary = g.at(p)
			if not screen.is_empty():
				if not R.is_object(screen):
					g.t.borrowed = true
					bonus += 1
					g.log_line("借阵　伤害+1")
				break
			p += step
	return bonus

func hit(e: Dictionary, amount: int, direct: bool = true) -> bool:
	return _resolve([e], [amount], direct).has(e.uid)

func hits(targets: Array, amounts: Array) -> Array:
	return _resolve(targets, amounts, true)

func _resolve(targets: Array, amounts: Array, direct: bool) -> Array:
	var state: Dictionary = g.t.get("card", {}) if direct else {}
	var attack: bool = state.get("attack", false)
	# 回马枪 moves before resolving damage. 进击 earns any new bonus after
	# resolving damage, so it must remain available to the next attack.
	var bonus: int = state.get("bonus", 0)
	var bypass: bool = attack and g.t.get("roam", false)
	if bypass:
		g.t.roam = false
		bonus += 2
	if attack and g.t.get("tassel", false):
		g.t.tassel = false
		bonus += 1
	var killed = []
	var dead = []
	var general_hit = false
	var protectors = []
	if g.has("困兽"):
		for general in g.enemies:
			if general.kind == "g":
				protectors = guards(general)
				break
	var guard_losses = 0
	# Resolve simultaneous damage against one formation. Keep even a lethal
	# protector on the board until all affected pieces have absorbed damage.
	var shields = []
	for e in targets:
		shields.append(0 if bypass else armor(e))
	for i in targets.size():
		var e: Dictionary = targets[i]
		if R.is_object(e) or e.hp <= 0: continue
		var raw: int = amounts[i] + bonus
		var shot: bool = state.get("name") == "炮击"
		if shot: raw += _shot_bonus(e)
		if attack and e.uid in g.t.marks:
			raw += 1
			state.used_mark = true
		if e.get("vulnerable", false):
			raw += 1
			e.vulnerable = false
		var blocked = mini(raw, shields[i])
		if blocked > 0:
			e.spent = int(e.get("spent", 0)) + blocked
			if direct and blocked == shields[i] and not state.is_empty() and g.has("乘隙") and not g.t.get("opening_used", false):
				state.broken.append(e.uid)
		var damage = raw - blocked
		impacts.append({"uid":e.uid, "damage":damage, "blocked":blocked,"lethal":damage>=e.hp})
		if e.kind == "g" and damage > 0: general_hit = true
		e.hp = maxi(0, e.hp - damage)
		if shot and damage > 0 and g.mode == "炮" and g.has("移形换位") and not g.t.get("pack_used", false):
			g.t.pack_used = true
			g.t.pack_discount = true
			g.log_line("移形换位　转进少1气")
		if e.hp == 0:
			killed.append(e.uid)
			dead.append(e)
			if e.uid in protectors: guard_losses += 1
			if e.kind != "g": g.b.kills = int(g.b.get("kills", 0)) + 1
			if not state.is_empty(): state.killed = true
	if not killed.is_empty():
		for i in range(g.enemies.size() - 1, -1, -1):
			if g.enemies[i].uid in killed: g.enemies.remove_at(i)
	g.army.after_damage(dead,general_hit,guard_losses)
	return killed
