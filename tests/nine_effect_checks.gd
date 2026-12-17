extends SceneTree
## Deterministic positions for the nine-battle trial. Exercise the shared state
## through the same effect and card resolvers used for play and previews.
const Run = preload("res://nine_run.gd")
var g
var checks = 0
var failures = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("NINE EFFECTS: " + label)

func next_turn() -> void:
	g._reset_turn()
	g.fx.start_turn()

func fixture(role: String, pos: Vector2i, passives: Array, mode: String = "车") -> void:
	g.start(role, 418)
	g.mode = mode
	g.player = pos
	g.enemies = []
	g.passives = passives
	g.edicts = []
	g.hand = []
	g.deck = []
	for i in 10: g.deck.append("短剑")
	g.discard = []
	next_turn()

func piece(kind: String, x: int, y: int, hp: int = 5) -> Dictionary:
	var e = {"kind":kind, "uid":g.next_uid, "pos":Vector2i(x, y), "hp":hp, "max_hp":hp,
		"stun":0, "cd":1, "period":1}
	g.next_uid += 1
	g.enemies.append(e)
	return e

func _initialize() -> void:
	g = Run.new()
	guard_checks()
	armor_checks()
	formation_checks()
	health_checks()
	horse_checks()
	artillery_checks()
	transaction_checks()
	g.dispose()
	print("NINE EFFECTS RESULT ", checks - failures, " passed, ", failures, " failed")
	quit(1 if failures else 0)

func guard_checks() -> void:
	fixture("将", Vector2i(2, 4), ["断援"])
	var rook = piece("r", 0, 3)
	var pawn = piece("p", 5, 3)
	check(g.fx.guards(pawn) == [rook.uid] and g.fx.protects(rook), "rook defends pawn")
	g.fx.hit(pawn, 1)
	check(pawn.hp == 5 and g.fx.armor(pawn) == 0 and g.fx.protects(rook), "spent armor does not sever guard")
	g.actions.resolve("借道", [Vector2i(3, 3)])
	check(g.energy == 5 and g.fx.guards(pawn).is_empty(), "detour and sever each refund")
	g.actions.resolve("借道", [Vector2i(2, 4)])
	check(g.fx.guards(pawn) == [rook.uid] and g.fx.armor(pawn) == 0, "reconnecting does not refresh armor")
	g.actions.resolve("借道", [Vector2i(3, 3)])
	check(g.energy == 5, "both refunds once a turn")
	rook.kind = "c"
	check(g.fx.guards(pawn) == [rook.uid], "player can be a cannon screen")
	piece("stake", 4, 3)
	check(g.fx.guards(pawn).is_empty(), "two screens prevent guard")
	g.fx.move_to(Vector2i(2, 4))
	check(g.fx.guards(pawn) == [rook.uid] and g.fx.armor(pawn) == 0, "stake is a screen, not a protector")
	next_turn()
	check(g.fx.armor(pawn) == 1, "armor restored on new turn")
	fixture("将", Vector2i(1, 1), [])
	var horse = piece("h", 0, 1)
	var elephant = piece("e", 0, 0)
	var target = piece("p", 2, 2)
	check(g.fx.guards(target).is_empty(), "player blocks horse and elephant")
	g.fx.move_to(Vector2i(1, 2))
	check(g.fx.guards(target) == [horse.uid, elephant.uid], "moving restores both guards")

func armor_checks() -> void:
	fixture("将", Vector2i(4, 2), ["乘隙"])
	var pawn = piece("p", 4, 1)
	var rook = piece("r", 3, 1, 1)
	var other = piece("r", 4, 4)
	g.edicts = ["严阵以待", "层层设防", "固守九宫"]
	check(g.fx.armor(pawn) == 3, "palace applies to protected square only")
	g.player = Vector2i(5, 2)
	check(g.fx.armor(pawn) == 3, "combined armor caps at three")
	g.edicts = ["层层设防"]
	check(g.fx.armor(pawn) == 2, "two guards add one armor")
	g.fx.hit(pawn, 1)
	g.enemies.erase(other)
	check(g.fx.armor(pawn) == 0, "spent amount retained when losing one guard")
	g.player = Vector2i(4, 2)
	next_turn()
	g.fx.begin_card("横扫")
	var victims = g.fx.hits([rook, pawn], [1, 1])
	check(victims == [rook.uid] and g.b.kills == 1 and pawn.hp == 5, "one formation snapshot across simultaneous damage")
	check(g.t.marks.is_empty(), "opening is not triggered by the same card")
	g.fx.finish_card("横扫")
	check(g.t.marks == [pawn.uid], "mark after armor breaks")
	g.actions.resolve("短剑", [pawn.pos])
	g.actions.resolve("短剑", [pawn.pos])
	check(pawn.hp == 2 and g.t.marks.is_empty(), "opening damage only once")
	piece("r", 3, 1)
	next_turn()
	pawn.vulnerable = true
	g.fx.hit(pawn, 1, false)
	check(pawn.hp == 1 and not pawn.vulnerable and g.fx.armor(pawn) == 0, "vulnerability before armor on bleed")
	check(g.t.marks.is_empty() and not g.t.get("opening_used", false), "bleed cannot award opening")

func formation_checks() -> void:
	fixture("将", Vector2i(4,9), [])
	var rook = piece("r",3,3)
	var flank = piece("r",6,3)
	var rear = piece("r",3,7)
	g.edicts = ["相互照应"]
	check(g.fx.armor(rook) == 2 and g.fx.armor(flank) == 2, "one mutual bonus, even with multiple pairs")
	rook.stun = 1
	check(g.fx.armor(rook) == 1 and g.fx.armor(flank) == 0, "stunned unit cannot reciprocate protection")
	rook.stun = 0
	flank.kind = "p"
	rear.kind = "p"
	piece("h",1,2)
	check(g.fx.armor(rook) == 1, "different incoming and outgoing links do not form a mutual pair")
	g.edicts.append("结阵")
	check(g.fx.armor(rook) == 2, "defending two allies adds armor")
	g.enemies.pop_back()
	check(g.fx.armor(rook) == 1 and g.fx.guards(rook).is_empty(), "formation does not require inbound protection")
	g.fx.hit(rook,1)
	check(rook.hp == 5 and g.fx.armor(rook) == 0, "formation armor absorbs damage")
	g.fx.move_to(Vector2i(4,3))
	check(g.fx.armor_info(rook).cap == 0, "block one outgoing link")
	g.fx.move_to(Vector2i(4,9))
	check(g.fx.armor_info(rook).cap == 1 and g.fx.armor(rook) == 0, "formation cannot be refreshed by walking")
	next_turn()
	flank.kind = "stake"
	check(g.fx.armor(rook) == 0 and g.fx.armor(flank) == 0, "objects do not count for formation")
	flank.kind = "r"
	check(g.fx.armor(rook) == 3, "base, mutual and formation bonuses stack")

	fixture("将",Vector2i(4,9),[])
	g.edicts = ["众星拱月"]
	var general = piece("g",4,1,9)
	var left = piece("a",3,0,1)
	check(g.fx.armor(general) == 1, "first royal guard grants no extra point")
	var right = piece("a",5,0,1)
	check(g.fx.armor(general) == 2, "second guard grants one royal point")
	general.kind = "p"
	check(g.fx.armor(general) == 1, "royal bonus only applies to the general")
	general.kind = "g"
	g.edicts.append_array(["层层设防","固守九宫","严阵以待"])
	check(g.fx.armor(general) == 3, "combined guard effects cap at three")
	g.edicts = ["众星拱月","困兽"]
	general.hp = 5
	g.fx.hits([left,general,right],[1,4,1])
	check(general.hp == 7 and g.fx.armor(general) == 0, "both guardians shield first and then heal on simultaneous death")
	var bystander = piece("a",3,1,1)
	g.fx.hit(bystander,3)
	check(general.hp == 7, "an advisor outside the diagonal is not a fallen guard")

func health_checks() -> void:
	fixture("将", Vector2i(4, 9), ["长生玉玺", "替命金符", "燃志", "犒军", "力挽狂澜", "临阵不退"])
	check(g.lives == 5 and g.max_lives == 7, "seal raises cap without healing")
	g.lives = 1
	g.fx.begin_card("浴血破阵")
	g.fx.lose(1)
	check(g.lives == 1 and g.energy == 3 and g.hand.is_empty(), "talisman is not healing, payment refund waits")
	g.fx.finish_card("浴血破阵")
	check(g.energy == 4, "saved payment still refunds")
	var target = piece("p", 4, 8, 2)
	var second = piece("p", 5, 9, 2)
	g.t.bait = true
	check(g.fx.cost("短剑", 1) == 0 and g.fx.cost("固守", 1) == 1, "bait discounts only attacks")
	g.actions.resolve("横扫", [])
	check(target.hp == 0 and second.hp == 0 and g.fx.cost("短剑", 1) == 1, "under threat bonus on every direct target")
	check(g.lives == 3 and g.hand.size() == 1, "rally heals once and rewards one draw")
	g.fx.begin_card("割袍")
	g.fx.lose(1)
	g.fx.finish_card("割袍")
	check(g.energy == 4 and g.fx.heal(10) == 5 and g.hand.size() == 1, "healing capped and passive triggers once")
	next_turn()
	check(g.fx.heal(1) == 0 and g.hand.size() == 1, "full health does not trigger draw")
	g.fx.lose(1, false)
	g.fx.heal(1)
	check(g.energy == 3 and g.hand.size() == 2, "enemy damage no refund, actual heal draws")
	g.fx.lose(7, false)
	check(g.lives == 0, "talisman cannot save twice")
	fixture("将", Vector2i(4, 9), ["行军虎符"])
	g.fx.move_to(Vector2i(4, 8))
	g.fx.move_to(Vector2i(4, 7))
	next_turn()
	g.fx.move_to(Vector2i(4, 6))
	check(g.hand == ["将步"], "tiger progress across turns and no ordinary move draw")
	g.actions.resolve("将步", [Vector2i(4, 5)])
	check(g.b.tiger == 1, "temporary movement counts toward next tiger")

func horse_checks() -> void:
	fixture("马", Vector2i(4, 9), ["追风蹄铁", "踏阵长缨", "踏遍山河"])
	g.fx.move_to(Vector2i(3, 7))
	g.actions.resolve("折返", [Vector2i(4, 9)])
	check(g.moves == 2 and g.energy == 4 and g.hand.size() == 2, "return draws but gives no new-square bonus")
	g.fx.move_to(Vector2i(5, 7))
	check(g.energy == 5, "second distinct new square refunds")
	g.fx.move_to(Vector2i(3, 6))
	var pawn = piece("p", 3, 5)
	piece("r", 6, 5)
	g.actions.resolve("短剑", [pawn.pos])
	check(pawn.hp == 1 and g.fx.armor(pawn) == 1, "tassel and roaming stack and bypass armor")
	g.actions.resolve("短剑", [pawn.pos])
	check(pawn.hp == 1 and g.fx.armor(pawn) == 0, "next hit pays armor again")
	fixture("马", Vector2i(3, 7), ["踏阵长缨"])
	var target = piece("p", 4, 4)
	g.fx.move_to(Vector2i(4, 5))
	g.actions.resolve("回马枪", [target.pos])
	check(target.hp == 3 and g.hand.size() == 2 and not g.t.tassel, "move before attack earns immediate bonus")
	fixture("马", Vector2i(3, 7), ["踏阵长缨"])
	var weak = piece("p", 4, 4, 1)
	g.fx.move_to(Vector2i(4, 5))
	g.actions.resolve("进击", [weak.pos])
	check(g.player == weak.pos and g.t.tassel, "advance after lethal hit saves bonus for later")
	fixture("马", Vector2i(3, 7), ["深入敌阵", "左右开弓"])
	piece("p", 3, 4)
	piece("stake", 5, 4)
	piece("p", 6, 6)
	piece("p", 2, 6)
	g.fx.move_to(Vector2i(4, 5))
	check(g.energy == 3 and g.hand.size() == 2, "fork grants extra draw, nearby object excluded")
	next_turn()
	g.fx.move_to(Vector2i(3, 7))
	piece("p", 5, 5)
	g.fx.move_to(Vector2i(4, 5))
	check(g.energy == 4 and g.hand.size() == 4, "second adjacent enemy grants energy and blocks fork")
	g.fx.move_to(Vector2i(3, 7))
	g.fx.move_to(Vector2i(4, 5))
	check(g.energy == 4 and g.hand.size() == 6, "crowded refund is once per turn")

func artillery_checks() -> void:
	fixture("炮车", Vector2i(3, 9), ["抢占要津", "借阵", "移形换位", "镇关炮印", "连环炮"])
	piece("g", 3, 0)
	var target = piece("p", 4, 2, 5)
	piece("p", 4, 6)
	g.fx.move_to(Vector2i(4, 9))
	check(g.hand.size() == 1 and g.t.sights == [target.uid], "rook movement draws and marks new line")
	g.fx.stance("炮")
	g.actions.resolve("装填", [])
	g.draw(4)
	g.actions.resolve("炮击", [target.pos])
	check(target.hp == 0 and g.t.sights.is_empty() and g.t.borrowed, "new line, borrowed screen, loaded bonuses stack")
	check(g.t.return_card and g.hand.size() == 6 and g.hand.back() == "炮击", "shot returns before loaded draw at hand cap")
	check(g.fx.cost("转进", 2) == 1, "damaging shot earns cheaper conversion")
	g.hand.clear()
	g.actions.resolve("转进", [Vector2i(3, 9)])
	check(g.mode == "车" and g.hand.is_empty() and g.fx.cost("转进", 2) == 2, "conversion does not draw in cannon mode")
	g.fx.stance("炮")
	next_turn()
	check(g.fx.cost("炮击", 1) == 0, "cannon start grants discount")
	g.fx.move_to(Vector2i(4, 9))
	g.fx.move_to(Vector2i(3, 9))
	check(g.fx.cost("炮击", 1) == 1 and g.hand.is_empty(), "moving back does not restore cannon discount or draw")
	next_turn()
	g.fx.stance("车")
	g.fx.stance("炮")
	check(g.fx.cost("炮击", 1) == 1, "change of stance cancels discount")
	fixture("炮车", Vector2i(4, 9), ["借阵", "移形换位", "镇关炮印", "连环炮"], "炮")
	g.edicts = ["严阵以待"]
	var general = piece("g", 4, 1, 1)
	piece("r", 7, 1)
	piece("stake", 4, 5)
	g.actions.resolve("炮击", [general.pos])
	check(general.hp == 1 and g.fx.cost("转进", 2) == 2, "stake is not enemy screen and armor-only hit gives no discount")
	check(g.fx.cost("炮击", 1) == 1, "first shot consumes cannon discount")
	g.actions.resolve("炮击", [general.pos])
	check(general.hp == 0 and g.hand.is_empty() and g.b.get("kills", 0) == 0, "general defeat neither returns shot nor counts as ordinary casualty")

func transaction_checks() -> void:
	fixture("炮车", Vector2i(4, 9), ["连环炮", "镇关炮印", "移形换位"], "炮")
	piece("g", 3, 0)
	var target = piece("p", 4, 2, 3)
	piece("p", 4, 6)
	g.hand = ["炮击", "装填"]
	check(g.play(1), "loading accepted in actual play")
	var before = g.snapshot()
	check(not g.play(0, [Vector2i(4, 6)]) and g.snapshot() == before, "invalid shot keeps all charges")
	check(g.play(0, [target.pos]) and g.energy == before.energy, "stationary shot is free")
	check(g.hand == ["炮击", "短剑"] and g.discard == ["装填"], "return keeps a single copy and precedes draw")
	var after = g.snapshot()
	check(g.undo() and g.snapshot() == before, "undo restores charges, shot and target")
	check(g.play(0, [target.pos]) and g.snapshot() == after, "same shot reproduces draw and marks")
	fixture("将", Vector2i(4, 2), ["力挽狂澜", "燃志", "犒军"])
	g.lives = 1
	g.hand = ["浴血破阵"]
	piece("g", 4, 1, 1)
	check(g.play(0) and g.phase == "dead" and g.lives == 0 and g.enemies.is_empty(), "lethal payment takes precedence over victory and rally")
	check(g.undo() and g.phase == "battle" and g.lives == 1, "undo restores lethal payment")
	g.passives.append("替命金符")
	check(g.play(0) and g.phase == "reward" and g.lives == 3, "saved attack heals before entering reward phase")
	check(g.hand == ["短剑"] and g.b.saved and g.b.rally and g.t.fervor, "on-survival and on-healing rewards resolve together")
