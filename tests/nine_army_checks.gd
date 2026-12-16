extends SceneTree
const Run = preload("res://nine_run.gd")
const Formation = preload("res://nine_formation.gd")
const R = preload("res://rules.gd")
var g = Run.new()
var failures = 0
var stress = "--stress" in OS.get_cmdline_user_args()

func expect(ok: bool, message: String):
	if ok: return
	failures += 1
	if failures <= 15: push_error(message)

func fresh(edicts: Array = [], stage: int = 1):
	g.edicts = edicts
	g.stage = stage
	g.lives = 5
	g.begin_stage()

func units(kind: String) -> Array:
	return g.enemies.filter(func(e): return e.kind == kind)

func formation_checks():
	var rng = RandomNumberGenerator.new()
	rng.seed = 840610
	var pool = Formation.ADD_UNITS
	for trial in (50000 if stress else 2000):
		var stage = rng.randi_range(1, 9)
		var edicts = []
		for n in 8:
			var name = pool[rng.randi_range(0, pool.size() - 1)]
			if edicts.count(name) < g.cards[name].cap and Formation.eligible(stage, edicts, name):
				edicts.append(name)
		var pieces = Formation.new().build(stage, edicts)
		expect(not pieces.is_empty(), "布阵失败 %d %s" % [stage, edicts])
		var cells = {}
		for e in pieces:
			expect(e.source == "基础" or e.source in edicts, "未选择的增援来源")
			expect(R.inside(e.pos) and not cells.has(e.pos) and e.pos.y <= 4, "开局棋位")
			cells[e.pos] = true
			if e.kind == "r": expect(e.pos.x != 4, "边车不得起手瞄准玩家")
			if e.kind in ["p", "q"] and "抢渡" in edicts: expect(e.pos.y == 4, "抢渡河岸")
			if e.kind == "c":
				expect(pieces.any(func(p): return p.kind in ["p","q"] and p.pos.x == e.pos.x and p.pos.y > e.pos.y), "孤炮")
		expect(not R.threatened(Vector2i(4,9), pieces), "开局威胁")
	fresh(["增援", "增援", "增援", "抢渡"])
	expect(units("p").size() == 9 and not g.army.eligible("五卒连营"), "河岸九卒")
	fresh(["五卒连营", "增援"])
	expect(not g.army.eligible("抢渡"), "禁止超出九卒的组合")
	expect(not g.army.eligible("护驾") and not g.army.eligible("精骑") and not g.army.eligible("重装"), "无有效来源")
	fresh(["宫卫", "骑兵增援", "接应"])
	expect(g.army.eligible("护驾") and g.army.eligible("精骑") and g.army.eligible("重装"), "援军来源")
	fresh(["宫卫", "御林军", "象兵", "护驾", "百战之师"])
	expect(units("a").size() == 2 and units("e").size() == 2, "补足御林军")
	expect(units("a")[0].hp == 5 and units("e")[0].hp == 7 and not g.army.eligible("宫卫"), "护驾加3命")
	fresh(["坚城","坚城","坚城","坚城","坚城","百战之师"], 9)
	expect(units("g")[0].hp == 29 and g.army.general_hp(9, g.edicts) == 29, "五份坚城")
	fresh(["骑兵","铁骑","车马夹击","车马炮","巡边车","重车","重装","精骑"])
	expect(units("h").size() == 6 and units("h")[-1].hp == 6 and units("h")[0].hp == 4, "骑兵/铁骑")
	expect(units("r").size() == 4 and units("r")[-1].hp == 6 and units("c")[0].hp == 3, "车马炮/重装")
	fresh(["双炮压阵","炮营","炮营","五卒连营","隔岸炮","隔岸炮"])
	expect(units("c").size() == 6 and units("p").size() == 12, "多炮阵")
	for cannon in units("c").slice(0,4):
		expect(units("p").any(func(p): return R.blockers(cannon.pos, p.pos, g.enemies) == 0 and p.pos.x == cannon.pos.x), "配对炮架不应有阻挡")

func crossing_checks():
	fresh(["抢渡", "冲锋", "老卒", "骑兵增援", "精骑", "披甲"])
	expect(units("h").is_empty(), "敌岸尚未过河")
	var p = units("p")[0]
	g.end_turn()
	expect(p.pos.y == 5 and p.max_hp == 4 and p.hp == 4 and units("h").size() == 3, "三卒同时过河")
	expect(units("h").all(func(h): return h.source == "骑兵增援" and h.hp == 4 and h.cd == 3 and h.pos.y == 0), "援马不即时行动")
	p.pos.y = 4
	g.army.crossing(p)
	p.pos.y = 5
	g.army.crossing(p)
	expect(p.hp == 4 and units("h").size() == 3, "过河不重复")
	g.end_turn()
	g.end_turn()
	expect(p.steps == 3 and p.cd == 2, "冲锋只作用于三次成功移动")
	fresh(["骑兵增援","急行营","催阵","冲锋","老卒"])
	for x in 9: g.army.stake(Vector2i(x,0))
	g.end_turn()
	expect(units("h").is_empty() and g.b.army.pending.size() == 3, "顶排已满，逐卒独立候场")
	for post in units("stake"): g.enemies.erase(post)
	g.end_turn()
	expect(units("h").size() >= 3 and units("h")[0].period == 2, "空位恢复后补交援马")
	fresh(["冲锋"])
	p = units("p")[0]
	g.army.stake(p.pos + Vector2i.DOWN)
	g.end_turn()
	expect(p.steps == 0 and p.cd == 1, "受阻不消耗冲锋")

func wave_checks():
	fresh(["后军", "催阵", "百战之师", "披甲", "精骑"])
	g.end_turn()
	expect(units("q")[0].hp == 3 and units("h")[0].hp == 5 and units("h")[0].cd == 2, "首轮后军")
	g.turn = 3
	g.end_turn()
	expect(units("q").size() == 2 and units("h").size() == 2, "第三轮后军")
	fresh(["驿马", "援军将至"])
	g.turn = 3
	g.end_turn()
	expect(g.army.spawns().size() == 1, "驿马预警")
	g.army.stake(g.army.spawns()[0])
	g.end_turn()
	expect(units("h").is_empty(), "驿马堵点取消")
	g.end_turn()
	expect(g.army.spawns().size() == 3, "援军将至预警")
	g.army.stake(g.army.spawns()[0])
	g.end_turn()
	expect(units("r").is_empty() and units("h").size() == 2, "堵车不影响另两路")
	g.end_turn()
	g.end_turn()
	expect(units("h").size() == 3, "第八轮驿马")
	fresh(["随军医官", "铁骑"])
	var h = units("h")[0]
	var king = units("g")[0]
	king.hp = 1
	for round_number in [4, 5, 6, 10]:
		g.turn = round_number
		h.hp = 1
		g.end_turn()
		expect(king.hp == 1 and h.hp == (3 if round_number in [5,10] else 1), "医官仅5/10轮治疗非将")

func damage_checks():
	fresh(["勤王", "背城一战", "接应", "孤城", "坚城", "重装"])
	var king = units("g")[0]
	g.fx.hit(king, 4)
	expect(g.army.spawns().size() == 2 and units("p")[0].cd == 1 and units("p")[0].period == 2, "半血触发")
	g.army.stake(Vector2i(0,6))
	g.fx.hits(units("p"), [8,8,8])
	expect(g.b.kills == 3 and king.hp == 7 and g.army.spawns().size() == 4, "范围击杀后同时检查接应、孤城")
	g.fx.hit(king, 3)
	expect(g.army.spawns().size() == 4 and king.hp == 4, "半血与孤城只触发一次")
	g.end_turn()
	expect(units("h").is_empty() and units("c").is_empty(), "勤王/接应留出完整一轮")
	g.end_turn()
	expect(units("h").size() == 2 and units("c").size() == 2 and units("c")[0].hp == 3, "勤王/接应结算")
	fresh(["孤城"])
	g.fx.hits(units("p"), [8,8,8])
	g.fx.hit(units("g")[0], 1)
	expect(units("g")[0].hp == 2, "满命也消耗孤城")
	fresh(["孤城","接应","勤王"])
	g.fx.hits(g.enemies.duplicate(), [8,8,8,8])
	expect(g.enemies.is_empty() and g.army.spawns().is_empty(), "斩将后不复活、不增援")

func stage_invariance_checks():
	fresh()
	var opening = g.enemies.duplicate(true)
	expect(opening.size() == 4 and units("g").size() == 1 and units("p").size() == 3, "底阵只有一将三卒")
	expect(units("g")[0].hp == 3 and units("p").all(func(p): return p.hp == 1 and p.cd == 2), "底阵三命将与普通卒")
	for stage in range(1, 10):
		fresh([], stage)
		expect(g.enemies == opening, "第%d战无敌策不得改变底阵" % stage)
		expect(("首领" in g.army.title(stage)) == (stage in [3,6,9]), "只保留首领标识")
		for name in ["护驾", "精骑", "重装"]:
			expect(not Formation.eligible(stage, [], name), "强化牌不可假定关卡自带对应兵种")
		g.fx.hit(units("g")[0], 2)
		expect(g.army.spawns().is_empty() and g.army.warnings().is_empty(), "未选敌策不得有半血机制")
		for i in 10: g.end_turn()
		expect(g.enemies.size() == 4 and g.enemies.all(func(e): return e.source == "基础"), "未选敌策不得增援")
	# Show that policies alone determine the same opening and turn sequence
	# across all nine battles, including wave and half-health triggers.
	var policies = ["宫卫", "精骑", "骑兵", "双炮压阵", "坚城", "重装", "勤王", "后军"]
	var baseline = []
	for stage in range(1, 10):
		fresh(policies, stage)
		g.rng.seed = 1301
		g.fx.hit(units("g")[0], 5)
		for i in 5:
			var state = [g.enemies, g.army.warnings(), g.army.spawns(), g.player, g.lives]
			if stage == 1: baseline.append(state.duplicate(true))
			else: expect(state == baseline[i], "敌策相同，任何关次不得改变阵容或触发事件")
			g.end_turn()
	fresh(["宫卫"], 3)
	expect(units("a").size() == 1 and units("a")[0].source == "宫卫", "仅一张宫卫只增一士")
	fresh(["宫卫","宫卫","严阵以待","固守九宫","层层设防"], 3)
	expect(units("a").size() == 2 and g.fx.armor(units("g")[0]) == 3, "两张宫卫增双士，守卫强化由已选敌策触发")
	fresh(["双炮压阵"], 6)
	expect(units("c").size() == 2 and units("p").size() == 5 and units("q").is_empty(), "两炮与炮架仅由所选敌策授予")
	expect(g.enemies.filter(func(e):return e.source == "双炮压阵").size() == 4, "双炮与炮架标明同一来源")
	fresh(["勤王"], 9)
	g.fx.hit(units("g")[0], 2)
	expect(g.b.army.pending.size() == 2 and g.b.army.pending.all(func(e): return e.source == "勤王"), "半血只触发已选勤王")
	g.end_turn()
	g.end_turn()
	expect(units("h").size() == 2 and units("r").is_empty(), "无额外车马")

func attack_checks():
	fresh()
	g.enemies = [units("g")[0]]
	for p in [Vector2i(3,9), Vector2i(5,9), Vector2i(4,8)]: g.army._add("p",p)
	g.shields = 3
	g.army.end_turn()
	expect(g.shields == 0 and g.lives == 5 and g.player == Vector2i(4,9), "固守抵挡三次")
	g.army._add("h",Vector2i(2,8))
	g.shields = 3
	g.army.end_turn()
	expect(g.lives == 4 and g.player != Vector2i(4,9), "第四次命中撤退")
	expect(g.army.impacts.size() == 4 and g.army.impacts.filter(func(e): return e.blocked).size() == 3, "战斗动画可复现抵挡和撤退顺序")
	fresh()
	g.army.stake(Vector2i(7,7))
	for i in 3: g.end_turn()
	expect(units("stake").is_empty(), "木桩三轮后消失")
	fresh(["冲锋"])
	var pawn = units("p")[0]
	pawn.bleed = [1]
	expect(not g.army.forecast().has(pawn.uid), "流血先结算，阵亡卒没有移动预告")
	g.end_turn()
	expect(units("p").size() == 2 and g.undo() and units("p").size() == 3, "撤销流血和敌军行动")
	fresh(["车马炮","五卒连营","骑兵","双炮压阵","炮营","催阵","后军","骑兵增援"], 9)
	g.lives = 50
	for i in 12:
		var initial = g.snapshot()
		var plan = g.army.forecast()
		expect(initial == g.snapshot(), "预告不能污染状态和随机数")
		g.end_turn()
		var cells = {g.player:true}
		for e in g.enemies:
			expect(e.pos not in cells and R.inside(e.pos), "敌军移动碰撞")
			cells[e.pos] = true
			if plan.has(e.uid): expect(e.pos == plan[e.uid], "预告与实际冲突")

func play_opening(edicts: Array, stage: int, rounds: int):
	fresh(edicts, stage)
	for i in rounds:
		if g.phase != "battle": break
		var legal = g.actions.targets(-1)
		if i == 0:
			expect(legal.any(func(p): return not R.threatened(p, g.enemies)), "无安全开局 %s %s" % [g.role, edicts])
		if not legal.is_empty():
			var goal = units("g")[0].pos
			legal.sort_custom(func(a,b): return a.distance_squared_to(goal) < b.distance_squared_to(goal))
			expect(g.play(-1, [legal[0]]), "基础移动失败")
		g.end_turn()
		expect(g.turn == i + 2 or g.phase == "dead", "敌方行动未结束")

func trial_checks():
	var pool = g.cards.keys().filter(func(name): return g.cards[name].kind == "敌策")
	expect(pool.size() == 37, "敌策数")
	var pairs = 0
	for role in Run.ROLES:
		g.start(role, 105)
		for i in pool.size():
			var first = pool[i]
			play_opening([first], 1, 5)
			if not stress: continue
			for j in range(i, pool.size()):
				var second = pool[j]
				if first == second and g.cards[first].cap < 2: continue
				for stage in range(maxi(3, g.cards[second].first + 1), 10):
					if not Formation.eligible(stage, [first], second): continue
					play_opening([first,second], stage, 5)
					pairs += 1
					break
	if stress: print("Class and policy pair trials: ", pairs)

func _initialize():
	g.start("将", 104)
	formation_checks()
	crossing_checks()
	wave_checks()
	damage_checks()
	stage_invariance_checks()
	attack_checks()
	trial_checks()
	g.dispose()
	if failures == 0: print("Nine army checks passed")
	else: print("Nine army checks failed: ", failures)
	quit(int(failures > 0))
