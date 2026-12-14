extends SceneTree
# Drive the actual training session, action handlers, chess rules and undo snapshots.
var g
var passed = 0
var failed = 0
const HERE = Vector2i(4,6)
const BANK = "c_5a80711959d6"
const AID = "c_bb4f35688666"

func _initialize():
	call_deferred("run")

func verify(ok: bool, label: String):
	if not ok:
		failed += 1
		printerr("FAIL ", label)
	else: passed += 1

func count(kind):
	return g.enemies.filter(func(e): return e.kind == kind).size()

func first(kind):
	return g.enemies.filter(func(e): return e.kind == kind).front()

func start(ids, hand = [], deck = [], role = "king", enemies = []):
	if g.training.is_playing(): g.training.return_to_editor()
	var t = g.training
	var settings = g.trial.settings
	settings.rules = []
	for n in ids: settings.rules.append("enemy_%03d" % n if n is int else n)
	settings.seal = "spear"
	t.state = t.new_state()
	t.choose_role(role)
	t.state.energy = 20
	t.state.hand = hand
	t.state.deck = deck
	t.state.player = HERE
	t.state.enemies[0].cd = 30
	t.state.enemies[0].period = 30
	for row in enemies:
		t.state.enemies.append(t.make_piece(row[0],Vector2i(row[1],row[2]),t.state.enemies.size()+1))
	verify(t.play(), "start %s" % str(ids))

func army():
	start([1,3,4,5,6,7,10,11,12,12,BANK], [], [], "horse", [[8,2,3],[8,6,3]])
	verify(count("p")==4 and g.enemies.all(func(e): return e.kind!="p" or e.pos.y==4), "all on bank")
	var used = [g.player]
	for e in g.enemies:
		verify(e.pos not in used and g.R.inside(e.pos), "unique on board")
		used.append(e.pos)
	verify(count("a")==1 and first("a").hp==2 and first("e").hp==4, "guard elephant bonus")
	verify(count("h")==2 and first("h").hp==2, "cavalry")
	verify(first("c").pos.x in [0,2,6,8] and not g.R.attacks(first("r"),g.player,g.enemies), "aligned cannon and safe rook")
	verify(first("g").hp==13 and first("g").max_hp==13 and first("p").cd==1 and first("p").period==1, "fortress and timer")
	start([3],[],[],"king",[[1,3,0],[1,5,0]])
	verify(count("a")==2,"only two guards")
	g.trial.settings.escort_bonus = 3
	start([11,46],[],[],"king",[[1,3,0],[2,2,0]])
	verify(count("a")==2 and count("e")==2,"palace fills only missing units")
	verify(g.enemies.all(func(e): return e.kind=="g" or (e.max_hp==e.hp and e.hp==(4 if e.kind=="a" else 6))),"escort +3 current and max")
	g.trial.settings.escort_bonus = 1
	start([43,1,AID,BANK],[],[],"king",[[8,2,3],[8,6,3]])
	verify(count("q")==3 and count("p")==4 and count("h")==0,"rush on bank")
	verify(g.enemies.all(func(e):return e.kind!="q" or (e.pos.y==4 and e.period==1)), "rush cadence")
	start([44],[],[],"king",[[8,2,3],[8,6,3]])
	verify(count("c")==2 and count("p")==4,"double cannon pairs")
	for e in g.enemies:
		if e.kind=="c": verify(g.R.occupied(Vector2i(e.pos.x,3),g.enemies)>=0,"matching screen")
	start([45,5,7])
	verify(count("r")==2 and count("h")==4,"reinforcements stack")
	var occupied = [HERE]
	for e in g.enemies:
		verify(e.pos not in occupied and g.R.inside(e.pos), "flank placement")
		occupied.append(e.pos)
		if e.kind=="r": verify(not g.R.attacks(e,HERE,g.enemies),"safe edge")
	start([47])
	g.end_turn()
	verify(count("h")==1 and count("q")==1,"wave one")
	g.end_turn()
	verify(count("h")==1 and count("q")==1,"no wave two")
	g.end_turn()
	verify(count("h")==2 and count("q")==2,"wave three")
	g.clear_effects();g.input_lock=0;g.navigation_lock=0
	verify(g.undo_action() and count("h")==1 and count("q")==1,"undo wave")
	g.end_turn()
	verify(count("h")==2 and count("q")==2,"replay wave")
	start([AID],[],[],"king",[[8,1,5],[9,7,5]])
	verify(count("h")==2, "both spawn on start")
	g.end_turn()
	verify(count("h")==2,"no duplicate")
	start([AID,15],[],[],"king",[[8,0,4]])
	g.end_turn()
	verify(first("p").pos.y==5 and count("h")==1,"actual crossing")
	g.end_turn()
	verify(first("p").period==1 and first("p").cd==1,"third move still fast")
	g.end_turn()
	verify(first("p").period==2 and first("p").cd==2 and first("p").ws_steps==3,"third move restores cadence")
	start([10,15],[],[],"king",[[8,0,2],[9,8,2]])
	first("p").stun = 1
	g.end_turn()
	verify(first("p").ws_steps==0 and first("q").ws_steps==1,"stun does not spend quota")
	for i in 3: g.end_turn()
	verify(first("p").period==1 and first("q").period==1,"floor with haste")
	start([AID],[],[],"king",[[8,0,5],[8,0,0],[8,1,0],[8,2,0],[8,3,0],[8,5,0],[8,6,0],[8,7,0],[8,8,0]])
	verify(count("h")==0 and g.trial.state.waiting==1,"full back rank")
	g.enemies.pop_back()
	g.trial.cavalry()
	verify(count("h")==1 and g.trial.state.waiting==0, "retry only once")
	start([BANK,1,AID],[],[],"king",[[8,0,5],[9,8,3],[8,4,4]])
	verify(count("h")==0 and g.enemies.all(func(e):return e.kind=="g" or e.pos.y==4),"bank before cavalry")
	verify(g.enemies.map(func(e): return e.pos).count(Vector2i(0,4))==1, "no overlap after reinforcements")

func hand_rules():
	start([17],["sword","sword","sword","sword","sword"],["spear"])
	g.draw_card()
	verify(g.phase=="discard","narrow")
	g.discard_hand(0)
	verify(g.hand.size()==5 and g.phase=="play","discard to 5")
	start([18],["sword"],["horse","sword","sword"],"king",[[8,4,5]])
	g.draw_card();g.draw_card();g.draw_card()
	verify(g.can_commit_card(0,Vector2i(4,5)) and not g.can_commit_card(2,Vector2i(4,5)) and not g.trial.frozen(3),"freeze physical non-move")
	g.play_card(2,Vector2i(4,5))
	verify(g.hand.size()==4, "no bypass")
	g.end_turn()
	verify(not g.trial.frozen(2), "thaw")
	start([19],["sword","spear"],["spear"])
	verify(g.hand==["sword"] and g.deck==["spear"] and g.training.state.hand.size()==2, "one sealed copy")
	start([21,21],[],["spear"])
	g.draw_card();g.draw_card()
	verify(g.hand==["spear","trial_junk"], "junk at bottom")
	g.play_card(1,HERE)
	verify(g.hand==["spear"] and g.discard.is_empty() and g.energy==20 and g.deck.size()==1,"free consumption")
	start([22],["sword","sword","sword","sword","sword","spear"])
	g.end_turn();g.discard_hand(2)
	verify(g.turn==1 and g.phase=="discard","hold four waiting")
	g.discard_hand(4)
	verify(g.turn==2 and g.phase=="play" and g.hand.size()==4, "end once after selection")
	start([23])
	g.end_turn();g.trial.title()
	verify("下回合少回" in g.trial.last_title, "forecast")
	g.end_turn()
	verify(g.energy==2, "turn 3")
	g.end_turn()
	verify(g.energy==3, "turn 4")
	start([24],["straight","straight","straight","straight"])
	g.play_card(0,HERE+Vector2i.LEFT);g.play_card(0,HERE)
	verify(g.card_cost("straight")==2, "third card")
	g.play_card(0,HERE+Vector2i.RIGHT)
	verify(g.energy==16 and g.card_cost("straight")==1, "fourth normal")
	g.clear_effects();g.input_lock=0;g.navigation_lock=0
	verify(g.undo_action() and g.card_cost("straight")==2,"undo restores count")
	g.clear_effects();g.input_lock=0;g.navigation_lock=0
	verify(g.reset_training() and g.trial.state.moves==0, "reset restores count")

func king():
	start([25],["straight","straight"])
	g.basic_move(HERE+Vector2i.LEFT);g.play_card(0,HERE)
	verify(not g.card_legal("straight",HERE+Vector2i.RIGHT),"heavy armor")
	g.end_turn()
	verify(g.basic_legal(HERE+Vector2i.RIGHT),"next turn reset")
	start([26],["life","life"])
	g.lives=2;g.play_card(0,HERE);g.end_turn()
	verify(g.energy==2,"first life")
	g.play_card(0,HERE);g.end_turn()
	verify(g.energy==3,"second life")
	start([29],["straight","horse","straight"])
	g.play_card(0,HERE)
	verify(g.trial.state.rides==0,"invalid movement")
	g.play_card(0,HERE+Vector2i.LEFT);g.play_card(0,Vector2i(4,4));g.end_turn()
	verify(not g.card_legal("straight",Vector2i(4,5)) and g.basic_legal(Vector2i(4,5)), "shared battle limit")
	start([30],["guard"],[],"king",[[8,4,5]])
	g.play_card(0,HERE);g.end_turn()
	verify(g.life_limit()==5,"shield")
	g.end_turn()
	verify(g.life_limit()==4,"hit")
	g.trial.hit()
	verify(g.life_limit()==4,"once")

func guard_variant():
	g.trial.settings.stationary_guard = true
	start([],["guard","straight","sword"],[],"king",[[8,4,5]])
	g.play_card(0,HERE)
	verify(not g.basic_legal(Vector2i(3,6)) and not g.card_legal("straight",Vector2i(3,6)), "guard prevents movement")
	verify(g.card_legal("sword",Vector2i(4,5)), "guard permits normal attacks")
	g.end_turn()
	verify(g.lives==5 and g.basic_legal(Vector2i(3,6)) and "guard" not in g.discard, "guard absorbs and expires")
	start([],["guard","guard","straight"],[],"king",[[8,4,5],[8,3,6],[8,5,6]])
	g.play_card(0,HERE)
	verify(g.shield_charges==3, "three blocks ready")
	g.play_card(0,HERE)
	verify(g.shield_charges==3 and not g.basic_legal(Vector2i(4,7)), "replay refreshes not stacks")
	g.end_turn()
	verify(g.lives==5 and g.player==HERE and g.shield_charges==0 and g.basic_legal(Vector2i(4,7)),"three attacks absorbed and expires")
	start([],["guard"],[],"king",[[8,4,5],[8,3,6],[8,5,6],[6,4,9]])
	g.play_card(0,HERE)
	g.end_turn()
	verify(g.lives==4,"fourth hit penetrates")
	g.trial.settings.stationary_guard = false

func horse():
	start([31,32,33],["straight","straight","straight","straight"],["sword","sword","sword","sword"],"horse",[[2,6,0]])
	g.basic_move(Vector2i(2,5))
	g.play_card(0,Vector2i(2,6))
	verify(g.trial.state.extra==1 and g.trial.damage(2)==2 and g.deck.size()==2,"first two movements")
	g.play_card(0,Vector2i(2,7))
	verify(g.trial.damage(1)==0 and g.trial.damage(2)==1 and g.deck.size()==2,"third move")
	g.play_card(0,Vector2i(2,8))
	g.damage_enemy(1,0.0,2)
	verify(first("e").hp==2 and not g.card_legal("straight",Vector2i(2,7)), "flat -1 on fourth")
	g.end_turn()
	verify(g.trial.damage(2)==2 and g.basic_legal(Vector2i(4,7)) and not g.card_legal("straight",Vector2i(2,7)), "free horse unaffected")
	start([35],[],[],"horse")
	verify(first("stake").pos==HERE+Vector2i.UP and not g.basic_legal(Vector2i(3,4)) and g.basic_legal(Vector2i(2,5)), "front leg blocked")
	g.end_turn()
	verify(count("stake")==0 and g.basic_legal(Vector2i(3,4)), "front leg released")

func cannon():
	start([38,39],["stake","permanent_stake"],[],"artillery")
	g.play_card(0,Vector2i(3,6));g.play_card(0,Vector2i(5,6))
	verify(first("stake").ttl==2 and not g.basic_legal(Vector2i(4,4)), "short stake and axle")
	g.end_turn()
	verify(count("stake")==2 and not g.basic_legal(Vector2i(4,4)),"second turn")
	g.end_turn()
	verify(count("stake")==1 and g.basic_legal(Vector2i(4,4)), "turn three")
	start([40],["deploy","pack"],[],"artillery")
	g.play_card(0,HERE)
	verify(g.card_cost("pack")==int(g.CARDS.pack[1])+1,"second stance")
	g.play_card(0,HERE)
	verify(g.artillery_mode=="march" and g.card_cost("deploy")==g.CARDS.deploy[1],"third stance")
	start([41],["deploy","cannon_shot","pack"],[],"artillery",[[10,4,4]])
	g.play_card(0,HERE);g.play_card(0,Vector2i(4,0))
	verify(not g.card_legal("pack",HERE) and first("g").hp==1,"shot locks stance")
	g.end_turn()
	verify(g.card_legal("pack",HERE),"stance next turn")

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	g.training.open()
	army();hand_rules();king();horse();cannon();guard_variant()
	print("WORKSHOP assertions ",passed," failed ",failed)
	quit(1 if failed>0 else 0)
