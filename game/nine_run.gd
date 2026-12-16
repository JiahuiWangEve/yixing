extends RefCounted
## A run has one random stream. Checkpoints include its position, so looking at a
## move, undoing, or continuing a run can never reroll a draw or a formation.
const R = preload("res://rules.gd")
const CATALOG = preload("res://nine_data.gd")
const ACTIONS = preload("res://nine_actions.gd")
const FX = preload("res://nine_effects.gd")
const ARMY = preload("res://nine_army.gd")
const DEMO = preload("res://nine_demo.gd")
const TEMP = ["转移", "将步"]
const ROLES = ["将","马","炮车"]
const FIELDS = ["phase","stage","role","mode","turn","lives","max_lives","energy","moves",
	"last_pos","player","enemies","next_uid","free_used","shields","t","b","notes","hand",
	"deck","discard","collection","passives","edicts","offers","foes","run_seed","demo"]
var cards: Dictionary = CATALOG.CARDS
var actions = ACTIONS.new()
var army = ARMY.new()
var fx = FX.new()
var rng = RandomNumberGenerator.new()
var run_seed: int
var role = "将"
var phase = "start"
var mode = "车"
var demo = ""
var stage = 1
var turn = 1
var lives = 5
var max_lives = 5
var energy = 3
var free_used = false
var last_pos = Vector2i(-1,-1)
var player = Vector2i(4,9)
var next_uid = 1
var moves = 0
var shields = 0
var hand: Array = []
var deck: Array = []
var discard: Array = []
var collection: Array = []
var passives: Array = []
var edicts: Array = []
var offers: Array = []
var foes: Array = []
var enemies: Array = []
var notes: Array = []
var t: Dictionary = {}
var b: Dictionary = {}
var history: Array = []
var opening: Dictionary = {}
var simulating = false

func _init():
	actions.g = self
	fx.g = self
	army.g = self

func dispose():
	actions.g = null
	fx.g = null
	army.g = null

func has(card: String) -> bool:
	return card in passives or card in edicts

func count(card: String) -> int:
	return edicts.count(card) + passives.count(card)

func at(p: Vector2i) -> Dictionary:
	var i = R.occupied(p,enemies)
	return {} if i < 0 else enemies[i]

func log_line(msg: String) -> void:
	notes.append(msg)
	if notes.size() > 40: notes.pop_front()

func free_name() -> String:
	if role == "将": return "帅步"
	if role == "马": return "马步"
	return "行军" if mode == "车" else "炮步"

func starting(who: String) -> Array:
	var result = []
	for name in cards:
		var c: Dictionary = cards[name]
		if c.kind != "战斗牌": continue
		for _i in int(c.pool[who][0]): result.append(name)
	return result

func start(who: String, seed_value: int, sample: String = "") -> void:
	role = who if who in ROLES else "将"
	demo = sample if cards.has(sample) else ""
	run_seed = seed_value
	rng.seed = run_seed
	stage = 1
	max_lives = 5 if role == "将" else 3
	lives = max_lives
	collection = starting(role)
	edicts = []
	passives = []
	if not demo.is_empty():
		match cards[demo].kind:
			"敌策": edicts.append(demo)
			"状态牌": passives.append(demo)
			"战斗牌":
				if demo not in collection and not cards[demo].id.begins_with("__free_") and demo not in TEMP:
					collection.append(demo)
	begin_stage()

func _shuffle(pile: Array) -> void:
	for i in range(pile.size()-1,0,-1):
		var j = rng.randi_range(0,i)
		var temp = pile[i]
		pile[i] = pile[j]
		pile[j] = temp

func give(card: String) -> bool:
	if hand.size() >= 6: return false
	hand.append(card)
	return true

func draw(n: int = 1) -> void:
	for _i in n:
		if hand.size() >= 6: return
		if deck.is_empty():
			deck = discard
			discard = []
			_shuffle(deck)
		if deck.is_empty(): return
		give(deck.pop_back())

func begin_stage() -> void:
	phase = "battle"
	turn = 1
	mode = "车"
	notes = []
	enemies = []
	next_uid = 1
	player = Vector2i(4,9)
	b = {}
	t = {}
	hand = []
	discard = []
	deck = collection.duplicate()
	_shuffle(deck)
	offers = []
	foes = []
	_reset_turn()
	army.setup()
	fx.start_turn()
	history.clear()
	log_line("第%d战　%s" % [stage,army.title(stage)])
	if not demo.is_empty(): DEMO.prepare(self)
	opening = snapshot()

func _reset_turn() -> void:
	t = {}
	energy = 3
	if b.get("tuna",0) > 0:
		energy += 1
		t.tuna_active = true
		b.tuna -= 1
	moves = 0
	free_used = false
	last_pos = Vector2i(-1,-1)
	shields = 0

func snapshot() -> Dictionary:
	var state = {"random_state":rng.state}
	for field in FIELDS:
		state[field] = get(field)
	return state.duplicate(true)

func restore(state: Dictionary) -> void:
	var copy = state.duplicate(true)
	for field in FIELDS:
		set(field,copy[field])
	rng.seed = run_seed
	rng.state = copy.random_state

func _record() -> void:
	if simulating: return
	history.append(snapshot())
	if history.size()>32: history.pop_front()

func undo() -> bool:
	if history.is_empty(): return false
	restore(history.pop_back())
	return true

func restart() -> void:
	if opening.is_empty(): return
	restore(opening)
	history.clear()

func play(index: int, picks: Array = []) -> bool:
	if phase != "battle" or not actions.legal(index,picks): return false
	_record()
	fx.impacts.clear()
	army.impacts.clear()
	var card: String = free_name() if index == -1 else hand[index]
	var paid: int = actions.cost(index)
	energy -= paid
	if index == -1: free_used = true
	else: hand.remove_at(index)
	if card == "调息":
		picks = [picks[0] - (1 if picks[0] > index else 0)]
	t.return_card = false
	log_line("使用「%s」" % card)
	actions.resolve(card,picks)
	if index >= 0 and card not in TEMP and not t.return_card: discard.append(card)
	check_end()
	return true

func cycle(index: int, redraw: bool) -> bool:
	var fee = 3 if redraw else 1
	if phase != "battle" or energy < fee or index < -1 or index >= hand.size(): return false
	if index == -1 and (not redraw or free_used): return false
	if not redraw and hand[index] in TEMP: return false
	_record()
	fx.impacts.clear()
	army.impacts.clear()
	energy -= fee
	var card = free_name() if index < 0 else str(hand.pop_at(index))
	if index < 0: free_used = true
	elif card not in TEMP: discard.append(card)
	if redraw: draw()
	log_line(("过牌" if redraw else "弃置") + "「" + card + "」")
	return true

func end_turn() -> void:
	if phase != "battle": return
	_record()
	fx.impacts.clear()
	army.impacts.clear()
	for enemy in enemies.duplicate():
		if not enemy.has("bleed"): continue
		for i in range(enemy.bleed.size()-1,-1,-1):
			enemy.bleed[i] -= 1
			if enemy.bleed[i] <= 0: enemy.bleed.remove_at(i)
			if fx.hit(enemy,1,false): break
	if check_end(): return
	army.end_turn()
	if check_end(): return
	hand = hand.filter(func(n): return n not in TEMP)
	draw(2 if role == "将" else (1 if role == "炮车" else 0))
	turn += 1
	_reset_turn()
	fx.start_turn()

func check_end() -> bool:
	if phase != "battle": return true
	if lives <= 0:
		phase = "dead"
		return true
	if enemies.any(func(e):return e.kind == "g"): return false
	phase = "win" if stage == 9 or demo != "" else "reward"
	if phase == "reward" and not simulating: roll()
	return true

func can_pair(reward: String, policy: String) -> bool:
	if policy.is_empty() or policy not in foes: return false
	if reward in ["回血","删牌","放弃"]: return true
	var index = offers.find(reward)
	return index >= 0 and index < foes.size() and foes[index] == policy

func _pick(bag: Array) -> String:
	var total = 0
	for n in bag: total += cards[n].pool[role][1]
	if total <= 0: return ""
	var ticket = rng.randi_range(0,total-1)
	for n in bag:
		ticket -= cards[n].pool[role][1]
		if ticket < 0: return n
	return ""

func roll() -> void:
	# Draw all three player cards before any enemy rolls. Progress and edicts
	# must not affect which rewards the same deck and random state will see.
	var options = []
	var plans = []
	offers = []
	foes = []
	for n in cards:
		var c: Dictionary = cards[n]
		if c.pool[role][1] <= 0: continue
		if c.kind == "敌策":
			if edicts.count(n) < c.cap and army.eligible(n): plans.append(n)
		elif c.kind == "状态牌":
			if n not in passives: options.append(n)
		else:
			if collection.count(n) < c.cap: options.append(n)
	for i in 3:
		var choice = _pick(options)
		if choice.is_empty(): break
		offers.append(choice)
		options.erase(choice)

	# Slot i is one indivisible offer. First appearance only controls enemy
	# pacing. A high-grade card draws its matching edict even on the first win.
	var risks = ["轻","轻","中"]
	if stage >= 6: risks = ["中","重","重"]
	elif stage == 5: risks = ["轻","中","重"]
	elif stage >= 3: risks = ["轻","中","中"]
	_shuffle(risks)
	for i in offers.size():
		var tier = risks[i]
		var grade = cards[offers[i]].grade
		match grade:
			"传说": tier = "重"
			"稀有":
				if tier == "轻": tier = "中"
		var candidates = plans.filter(func(n): return cards[n].risk == tier)
		if candidates.is_empty():
			# Never leave a blank policy if a tier is exhausted by earlier picks.
			candidates = plans.filter(func(n): return grade == "普通" or cards[n].risk != "轻")
			if candidates.is_empty(): candidates = plans
		var ready = candidates.filter(func(n): return cards[n].first <= stage)
		var policy = _pick(ready if not ready.is_empty() else candidates)
		foes.append(policy)
		plans.erase(policy)

func can_claim(reward: String, policy: String, remove: int = -1) -> bool:
	if phase != "reward" or not can_pair(reward,policy): return false
	if reward == "回血": return lives < max_lives
	if reward == "删牌":
		if collection.size() <= 3 or remove < 0 or remove >= collection.size(): return false
		var rest = collection.duplicate()
		rest.remove_at(remove)
		return rest.any(func(n): return cards[n].type == "攻击" or n in ["借势","千里行","破绊"])
	return reward == "放弃" or reward in offers

func claim(reward: String, policy: String, remove: int = -1) -> bool:
	if not can_claim(reward,policy,remove): return false
	match reward:
		"回血": lives += 1
		"删牌": collection.remove_at(remove)
		"放弃": pass
		_:
			if cards[reward].kind == "状态牌":
				passives.append(reward)
				if reward == "长生玉玺": max_lives = 7
			else: collection.append(reward)
	edicts.append(policy)
	stage += 1
	begin_stage()
	return true
