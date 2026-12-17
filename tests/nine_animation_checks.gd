extends SceneTree
## Animation acceptance checks use the live Main combat renderer/clock, not an
## instant state-only imitation or a second gameplay simulation.
const Anim = preload("res://nine_animation.gd")
const Run = preload("res://nine_run.gd")
const NORTH = Vector2i(4,4)
const JUMP = Vector2i(6,4)
class Surface:
	extends "res://main.gd"
	var g

var ui
var g
var checks = 0
var failed = 0
var outcome: Dictionary

func _initialize():
	run.call_deferred()

func check(ok: bool, msg: String):
	checks += 1
	if not ok:
		failed += 1
		push_error("Nine animation: " + msg)

func effects(kind: String) -> Array:
	return ui.effects.filter(func(e): return e.kind == kind)

func begin(card: String):
	if g: g.dispose()
	g = Run.new()
	ui.g = g
	g.start("炮车" if card == "转移" else g.cards[card].role, 314, card)
	ui.clear_effects()
	ui.handui.reset()
	ui.hand_ids.clear()

func act(card: String = "", picks: Array = []):
	var before = g.snapshot()
	var i = g.hand.find(card)
	var source = Rect2(372,754,148,148)
	if card.is_empty():
		g.end_turn()
	else:
		before.hand_rect = source
		before.card_uid = 76
		check((i != -1 or g.free_name()==card) and g.play(i,picks), "legal fixture "+card)
	outcome = g.snapshot()
	ui.enemies = g.enemies.duplicate(true)
	ui.hand = g.hand.duplicate()
	ui.sync_hand_ids()
	ui.player = g.player
	ui.lives = g.lives
	ui.energy = g.energy
	Anim.play(ui, before, card, i, picks, card.is_empty())
	if i >= 0:
		var uses = effects("card_use")
		check(uses.size()==1 and uses[0].from==source.position and uses[0].card==card and uses[0].uid==76, "card rises from its original hand slot")

func finish():
	ui._process(8.0)
	check(ui.effects.is_empty() and ui.input_lock <= 0, "timeline releases input")
	check(g.snapshot()==outcome, "rendering must leave complete run and RNG unchanged")

func run():
	ui = Surface.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.screen = "game"
	begin("马步")
	act("马步",[JUMP])
	check(effects("move").size()==1 and effects("move")[0].arc and effects("draw").size()==1, "free knight jump, draw")
	check(effects("card_use").is_empty(), "free step outside hand")
	finish()
	begin("千里行")
	act("千里行",[JUMP,Vector2i(4,3)])
	var steps = effects("move")
	check(steps.size()==2 and steps[0].to==steps[1].from and steps[1].delay==steps[0].duration, "two consecutive jumps")
	check(effects("death").size()==3 and effects("sword")[0].delay>=0.56, "resolve strikes after second landing")
	ui._process(0.28)
	check(ui.player_visual.distance_to(ui.cell_pos(JUMP))<0.01, "player visits actual first landing")
	finish()
	begin("借势")
	act("借势",[Vector2i(6,5),Vector2i(6,1)])
	check(effects("stance").size()==1 and effects("cannon").size()==1 and effects("cannon")[0].from==ui.cell_pos(g.player), "move before firing")
	check(effects("hit").size()==1 and is_equal_approx(effects("hit")[0].delay,0.58), "shot hits on arrival")
	finish()
	begin("震退")
	act("震退",[NORTH])
	check(effects("push").size()==1 and effects("move")[0].piece.uid==g.at(Vector2i(4,3)).uid, "push uses survivor UID")
	finish()
	begin("震退")
	g.player = Vector2i(4,3)
	g.at(NORTH).kind = "p"
	g.edicts = ["老卒","骑兵增援"]
	act("震退",[NORTH])
	check(g.at(Vector2i(4,5)).hp==3 and effects("hit").size()==1, "crossing upgrade never conceals a hit")
	check(effects("spawn").size()==1 and effects("spawn")[0].delay>=0.48, "reinforcements follow actual crossing")
	finish()
	begin("流血")
	act("流血",[NORTH])
	check(effects("spear").size()==1 and effects("hit").is_empty(),"bleed no premature damage")
	finish()
	act()
	check(effects("hit").size()==1 and effects("spear").is_empty(),"delayed damage tick")
	finish()
	act()
	check(effects("death").size()==1 and effects("hit").size()==1, "second tick removes target")
	finish()
	begin("固守")
	act("固守")
	finish()
	act()
	check(effects("guard").size()==3 and effects("enemy_impact").size()==3 and effects("player_hit").is_empty(), "three independent visible blocks")
	finish()
	begin("短剑")
	var start = g.player
	var pawn = g.at(NORTH)
	var hp = g.lives
	act()
	var impact = effects("enemy_impact")
	check(impact.size()==1 and impact[0].attacker_uid==pawn.uid and impact[0].target_cell==start, "attacker and pre-recoil target")
	check(g.player!=start and effects("recoil").size()==1 and effects("player_hit").size()==1, "one hit and retreat")
	ui._process(0.07)
	check(ui.displayed_lives()==hp and ui.player_visual==ui.cell_pos(start), "old HP and origin before contact")
	ui._process(0.075)
	check(ui.displayed_lives()==hp-1 and effects("player_hit")[0].sound_played, "HP and sound at contact")
	finish()
	begin("架炮")
	act("架炮",[NORTH])
	check(effects("stake_place").size()==1, "stake placement")
	finish()
	for t in 3:
		act()
		if t==2: check(effects("stake_expire").size()==1, "stake expiration")
		finish()
	begin("后军")
	act()
	check(effects("spawn").size()==2, "army arrival")
	finish()
	# Conversions and crossing events use the same arrival timeline as the
	# original army. A promoted pawn does not count as a killed unit.
	for n in ["升骑","骑踏先锋","援兵不断"]:
		begin(n)
		act()
		var arrivals = effects("spawn")
		check(arrivals.size()==1 and arrivals.front().piece.source==n, n+" single arrival")
		check(effects("death").is_empty(), n+" no extra casualty")
		if n=="骑踏先锋":
			check(effects("move").any(func(step):return step.arc and step.to.y > step.from.y and arrivals.front().delay >= step.delay+step.duration), "horse crosses before its infantry appears")
		finish()
	for n in Run.CATALOG.CARDS:
		if g.cards[n].kind != "战斗牌": continue
		begin(n)
		var i = g.hand.find(n)
		var picks = []
		for step in 2:
			if g.actions.legal(i,picks): break
			var candidates = g.actions.targets(i,picks)
			if candidates.is_empty(): break
			picks.append(candidates[0])
		act(n,picks)
		check(not ui.effects.is_empty() and ui.input_lock > 0, n + " has visible feedback")
		finish()
	g.dispose()
	ui.free()
	print("Nine animation: %d checks, %d failed" % [checks,failed])
	quit(int(failed != 0))
