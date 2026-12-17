extends RefCounted
## Replay one resolved nine-battle action through the original combat renderer.
## Only the display copies receive tween positions. Never replay a rule or roll.
const HOP = ["马步", "马行", "马踏连营", "千里行", "踏尘", "破绊", "钩爪"]
const SHOTS = ["投石", "炮击", "借势"]

static func _by_uid(pieces: Array) -> Dictionary:
	var result = {}
	for e in pieces: result[e.uid] = e
	return result

static func _step(game, before: Dictionary, card: String, picks: Array) -> float:
	if before.player == game.player: return 0.0
	var start = game.cell_pos(before.player)
	game.player_visual = start
	var delay = 0.2 if card in ["进击", "马踏连营"] else 0.0
	if card == "千里行":
		var middle = game.cell_pos(picks[0])
		game.move_piece({}, start, middle, 0.0, true)
		start = middle
		delay = 0.28
	game.move_piece({}, start, game.cell_pos(game.player), delay, card in HOP)
	return delay + 0.28

static func _strikes(game, before: Dictionary, old: Dictionary, live: Dictionary,
		card: String, picks: Array, landing: float, turn_end: bool):
	var after_move = card in ["千里行", "借势", "回马枪"]
	var start = game.cell_pos(game.player if after_move else before.player)
	var delay = landing if after_move else 0.0
	if card == "流血":
		game.effect("spear", start, game.cell_pos(picks[0]))
		return
	var kind = "sword"
	if card in SHOTS: kind = "cannon"
	elif card in ["长枪", "血锋", "临危"]: kind = "spear"
	var contact = delay + (0.30 if kind == "cannon" else 0.12)
	if turn_end: contact = 0.0 # Bleed does not launch the original attack again.
	var seen = {}
	for hit in game.g.fx.impacts:
		if not old.has(hit.uid) or seen.has(hit.uid): continue
		seen[hit.uid] = true
		var victim = old[hit.uid]
		var point = game.cell_pos(victim.pos)
		if not turn_end: game.effect(kind, start, point, 0.30, delay)
		game.effect("hit", point, point, 0.24, contact, {"piece":live.get(hit.uid, victim)})
		if not live.has(hit.uid) and hit.get("lethal", true):
			game.effect("death", point, point, 0.42, contact + 0.08,
				{"symbol":game.piece_name(victim.kind), "impact":contact})
		elif card == "震退" and live.has(hit.uid) and victim.pos != live[hit.uid].pos:
			var actor = live[hit.uid]
			actor.visual = point
			game.effect("push", start, point, 0.2, 0.2)
			game.move_piece(actor, point, game.cell_pos(actor.pos), 0.2)

static func _enemy_phase(game, before: Dictionary, old: Dictionary, live: Dictionary) -> float:
	# Resolve visible bleeding first, then the real attack order. In particular
	# a blocked attack spends that piece's move and never causes recoil.
	var at = game.input_lock
	var target = game.cell_pos(before.player)
	if game.g.phase not in ["reward", "win"]:
		for action in game.g.army.impacts:
			if not live.has(action.uid): continue
			var fx = game.enemy_impact(live[action.uid], at)
			# enemy_impact ordinarily runs before logical recoil. Here the run has
			# already settled, so its contact point and pre-hit HP come from before.
			fx.target_cell = before.player
			fx.to = target
			fx.lives_before = before.lives
			var contact = at + fx.impact_at
			game.effect("guard" if action.blocked else "player_hit", fx.from, target, 0.2, contact)
			at += fx.duration
			if not action.blocked and game.player != before.player:
				game.player_visual = target
				game.effect("recoil", target, game.cell_pos(game.player), 0.34, contact)
				at = contact + 0.34
	for actor in game.enemies:
		if not old.has(actor.uid) or old[actor.uid].pos == actor.pos: continue
		actor.visual = game.cell_pos(old[actor.uid].pos)
		game.move_piece(actor, actor.visual, game.cell_pos(actor.pos), at, actor.kind == "h")
		at += 0.28
	for e in before.enemies:
		if e.kind == "stake" and not live.has(e.uid):
			var cell = game.cell_pos(e.pos)
			game.effect("stake_expire", cell, cell, 0.18, at)
	game.input_lock = maxf(game.input_lock, 0.30)
	return at

static func _player_effects(game, before: Dictionary, card: String, landing: float):
	var p = game.cell_pos(game.player)
	if before.mode != game.g.mode:
		game.effect("stance", p, p, 0.35, landing, {"label":"展开" if game.g.mode == "炮" else "转进"})
	match card:
		"固守": game.effect("guard", p, p, 0.35)
		"吐纳": game.effect("tuna", p, p, 0.35)
		"调息", "割袍", "回天":
			var gain = game.energy - before.energy + game.g.cards[card].cost
			if gain > 0: game.effect("breath", p, p, 0.35, 0.18, {"label":"+%d气" % gain})
	if game.lives > before.lives:
		game.effect("life", p, p, 0.40, landing, {"label":"+%d" % (game.lives - before.lives)})
	elif game.lives < before.lives:
		game.effect("player_hit", p, p, 0.20)

static func _hand(game, before: Dictionary, card: String, index: int, turn_end: bool):
	# FanHand tracks individual UIDs for the actual flip and slide. Queue the
	# matching original sound only when a card really entered the hand.
	var kept = before.hand.size()
	if turn_end:
		if game.g.phase != "battle": return
		for n in before.hand:
			if n in game.g.TEMP: kept -= 1
	elif index >= 0:
		kept -= 2 if card == "调息" else 1
		if card not in ["弃牌","过牌"]:
			var rect: Rect2 = before.hand_rect
			game.effect("card_use", rect.position, rect.position - Vector2(0,60), 0.34, 0,
				{"card":card, "size":rect.size, "uid":before.card_uid})
	if game.hand.size() > kept: game.effect("draw", Vector2.ZERO, Vector2.ZERO, 0.32)

static func play(game, before: Dictionary, card: String, index: int, picks: Array, turn_end: bool):
	if card in ["弃牌", "过牌"]:
		if index >= 0: game.handui.notify_discard()
		_hand(game, before, card, index, false)
		return
	var old = _by_uid(before.enemies)
	var live = _by_uid(game.enemies)
	var landing = 0.0 if turn_end else _step(game, before, card, picks)
	_strikes(game, before, old, live, card, picks, landing, turn_end)
	var arrival = 0.0
	if turn_end:
		arrival = _enemy_phase(game, before, old, live)
	else:
		_player_effects(game, before, card, landing)
		arrival = game.input_lock
	for e in game.enemies:
		if old.has(e.uid): continue
		var cell = game.cell_pos(e.pos)
		if e.kind == "stake": game.effect("stake_place", cell, cell, 0.30)
		else: game.effect("spawn", cell, cell, 0.65, arrival, {"piece":e})
	_hand(game, before, card, index, turn_end)
