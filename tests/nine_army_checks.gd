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

func from_policy(name: String) -> Array:
	return g.enemies.filter(func(e): return e.get("source","") == name)

func formation_checks():
	fresh(["增援", "增援", "增援", "抢渡"])
	expect(units("p").size() == 9 and not g.army.eligible("五卒连营"), "河岸九卒")
	fresh(["五卒连营", "增援"])
	expect(not g.army.eligible("抢渡"), "禁止超出九卒的组合")
	expect(not g.army.eligible("护驾") and g.army.eligible("精骑") and not g.army.eligible("重装"), "底阵已有马，无士象车炮")
	fresh(["宫卫", "骑兵增援", "接应"])
	expect(g.army.eligible("护驾") and g.army.eligible("精骑") and g.army.eligible("重装"), "援军来源")
	fresh(["宫卫", "御林军", "象兵", "护驾", "百战之师"])
	expect(units("a").size() == 2 and units("e").size() == 2, "补足御林军")
	expect(units("a")[0].hp == 5 and units("e")[0].hp == 7 and not g.army.eligible("宫卫"), "护驾加3命")
	fresh(["坚城","坚城","坚城","坚城","坚城","百战之师"], 9)
	expect(units("g")[0].hp == 29 and g.army.general_hp(9, g.edicts) == 29, "五份坚城")
	fresh(["骑兵","铁骑","车马夹击","车马炮","巡边车","重车","重装","精骑"])
	expect(units("h").size() == 8 and from_policy("铁骑")[0].hp == 6 and from_policy("骑兵")[0].hp == 4, "骑兵/铁骑")
	expect(units("r").size() == 4 and units("r")[-1].hp == 6 and units("c")[0].hp == 3, "车马炮/重装")
	fresh(["双炮压阵","炮营","炮营","五卒连营","隔岸炮","隔岸炮"])
	expect(units("c").size() == 6 and units("p").size() == 12, "多炮阵")
	for cannon in units("c").slice(0,4):
		expect(units("p").any(func(p): return R.blockers(cannon.pos, p.pos, g.enemies) == 0 and p.pos.x == cannon.pos.x), "配对炮架不应有阻挡")

func crossing_checks():
	fresh(["抢渡", "冲锋", "老卒", "骑兵增援", "精骑", "披甲"])
	expect(from_policy("骑兵增援").is_empty(), "敌岸尚未过河")
	var p = units("p")[0]
	g.end_turn()
	expect(p.pos.y == 5 and p.max_hp == 4 and p.hp == 4 and from_policy("骑兵增援").size() == 3, "三卒同时过河")
	expect(from_policy("骑兵增援").all(func(h): return h.source == "骑兵增援" and h.hp == 4 and h.cd == 3 and h.pos.y == 0), "援马不即时行动")
	p.pos.y = 4
	g.army.crossing(p)
	p.pos.y = 5
	g.army.crossing(p)
	expect(p.hp == 4 and from_policy("骑兵增援").size() == 3, "过河不重复")
	g.end_turn()
	g.end_turn()
	expect(p.steps == 3 and p.cd == 2, "冲锋只作用于三次成功移动")
	fresh(["骑兵增援","急行营","催阵","冲锋","老卒"])
	for h in units("h"): h.stun = 1
	for x in 9: g.army.stake(Vector2i(x,0))
	g.end_turn()
	expect(from_policy("骑兵增援").is_empty() and g.b.army.pending.size() == 3, "顶排已满，逐卒独立候场")
	for post in units("stake"): g.enemies.erase(post)
	g.end_turn()
	expect(from_policy("骑兵增援").size() >= 3 and from_policy("骑兵增援")[0].period == 2, "空位恢复后补交援马")
	fresh(["冲锋"])
	p = units("p")[0]
	g.army.stake(p.pos + Vector2i.DOWN)
	g.end_turn()
	expect(p.steps == 0 and p.cd == 1, "受阻不消耗冲锋")

func wave_checks():
	fresh(["后军", "催阵", "百战之师", "披甲", "精骑"])
	g.end_turn()
	expect(units("q")[0].hp == 3 and units("h")[-1].hp == 5 and units("h")[-1].cd == 2, "首轮后军")
	g.turn = 3
	g.end_turn()
	expect(units("q").size() == 2 and units("h").size() == 4, "第三轮后军")
	fresh(["驿马", "援军将至"])
	g.turn = 3
	g.end_turn()
	expect(g.army.spawns().size() == 1, "驿马预警")
	g.army.stake(g.army.spawns()[0])
	g.end_turn()
	expect(from_policy("驿马").size()==1, "驿马堵点仅取消第4轮增援，不影响开局马")
	g.end_turn()
	expect(g.army.spawns().size() == 3, "援军将至预警")
	g.army.stake(g.army.spawns()[0])
	g.end_turn()
	expect(units("r").is_empty() and from_policy("援军将至").size() == 2, "堵车不影响另两路")
	g.end_turn()
	g.end_turn()
	expect(from_policy("驿马").size()==1, "驿马不再第八轮出场")
	fresh(["驿马"])
	expect(from_policy("驿马").size()==1, "驿马开局加马")
	for i in 4: g.end_turn()
	expect(from_policy("驿马").size()==2 and from_policy("驿马")[-1].steps==0, "驿马第4轮末入场")
	fresh(["随军医官", "铁骑"])
	var h = from_policy("铁骑")[0]
	var king = units("g")[0]
	king.hp = 1
	g.lives = 50
	for round_number in [4, 5, 6, 10]:
		g.turn = round_number
		h.hp = 1
		g.end_turn()
		expect(king.hp == 1 and h.hp == (3 if round_number in [5,10] else 1), "医官仅5/10轮治疗非将")

func damage_checks():
	fresh(["勤王", "背城一战", "接应", "孤城", "坚城", "重装"])
	var king = units("g")[0]
	g.enemies = [king] + units("p")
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
	g.enemies = units("g") + units("p")
	g.fx.hits(units("p"), [8,8,8])
	g.fx.hit(units("g")[0], 1)
	expect(units("g")[0].hp == 2, "满命也消耗孤城")
	fresh(["孤城","接应","勤王"])
	g.fx.hits(g.enemies.duplicate(), [8,8,8,8,8,8])
	expect(g.enemies.is_empty() and g.army.spawns().is_empty(), "斩将后不复活、不增援")

func health_checks():
	fresh(["宫廷卫队","忠烈","拱卫王城","百战之师","坚城"])
	expect(units("g")[0].hp==18 and units("a")[0].hp==5, "忠烈、宫廷和王城生命累加")
	fresh(["禁军","中军厚阵","久经沙场","重炮营","披甲"])
	expect(units("a").all(func(e):return e.hp==4) and units("e")[0].hp==5, "基础值先于加成")
	expect(units("p")[0].hp==4 and units("h")[0].hp==4 and units("c")[0].hp==3, "久经沙场排除重炮")
	fresh(["象阵","重装战车","战车护卫","重装"])
	expect(units("e").all(func(e):return e.hp==4) and units("r")[0].hp==9, "象阵与重装战车")
	expect(units("q").size()==2 and from_policy("战车护卫").size()==1, "每辆开局车配一卒")
	fresh(["重甲亲卫","久经沙场","铜墙铁壁"])
	expect(units("a")[0].base_hp==3 and units("e")[0].base_hp==5, "重甲亲卫的固有基础生命")
	for e in g.enemies:
		var protected_now = not g.fx.guards(e).is_empty()
		var base = 3 if e.base_hp==1 else e.base_hp
		expect(protected_now==e.get("bronze",false) and e.hp==base+2*int(protected_now), "铜墙铁壁只强化开局受护者")
	var king = units("g")[0]
	expect(king.hp==5 and g.army.general_hp(g.stage,g.edicts)==king.hp, "护将开局预告")
	g.enemies = [king]
	expect(g.fx.guards(king).is_empty() and king.hp==5, "拆阵不收回开局生命")
	var reinforcement = g.army._add("a",Vector2i(4,0))
	expect(reinforcement.hp==3 and not reinforcement.has("bronze"),"援军仅享久经沙场")

func speed_checks():
	fresh(["快马","兵贵神速","后军"])
	var horse = units("h")[0]
	var pawn = units("p")[0]
	expect(horse.period==2 and horse.cd==1 and pawn.cd==1, "快马与兵贵神速叠加")
	g.end_turn()
	expect(horse.cd==2 and pawn.cd==2 and not horse.has("fast_start"),"兵贵神速只改首动")
	expect(units("h")[-1].cd==1 and units("q")[0].cd==1,"首动优惠覆盖援军")
	fresh(["全军出击","援兵不断","战车护卫"])
	g.lives=50
	var king = units("g")[0]
	horse = units("h")[0]
	for i in 6:
		g.end_turn()
		var reinforcements = from_policy("援兵不断")
		expect(reinforcements.size()==floori(g.turn / 2.0 - 0.5),"援兵轮次")
		if g.turn==2: expect(horse.period==3, "第二轮不提前")
		if g.turn>=3: expect(horse.period==2 and king.period==3, "第三轮起仅非将加速")
		if g.turn in [3,5,7]:
			var e = reinforcements.back()
			expect(e.steps==0 and e.kind=={3:"p",5:"h",7:"r"}[g.turn], "轮次兵种与入场不行动")
			expect(e.period==(1 if e.kind=="p" else 2), "全军出击作用于援军")
	expect(units("r")[0].hp==3 and from_policy("战车护卫").is_empty(), "增援车只加血")
	fresh(["催阵","快马","全军出击","冲锋","兵贵神速"])
	for i in 3: g.end_turn()
	expect(g.enemies.all(func(e):return e.cd>=1 and e.period>=1),"移动间隔与倒计时最低1")

func promotion_checks():
	fresh(["升骑","精骑","败军重整","披甲","老卒"])
	var pawn = from_policy("升骑")[0]
	expect(pawn.kind=="q" and pawn.pos.y==4,"升骑附带河岸急行卒")
	# A forced position isolates one actual bottom-line move and the return
	# path. A post blocks the preferred file, but not the adjacent ones.
	g.enemies = units("g") + [pawn]
	g.player = Vector2i(8,9)
	pawn.pos = Vector2i(4,8)
	g.army.crossing(pawn)
	g.army.stake(Vector2i(4,4))
	var start = g.snapshot()
	g.end_turn()
	var rider = from_policy("升骑")[0]
	expect(rider.kind=="h" and rider.hp==4 and rider.steps==0, "变马重算生命且本轮不行动")
	expect(rider.pos.y==4 and absi(rider.pos.x-4)==1 and g.b.kills==0, "变马回到最近空格且不计阵亡")
	expect(not g.b.army.has("lost_pawns"), "变马不触发败军重整")
	var finish = g.snapshot()
	expect(g.undo() and start==g.snapshot(),"撤销底线变马")
	g.end_turn()
	expect(finish==g.snapshot(),"变马重放一致")
	fresh(["升骑"])
	g.enemies = units("g")
	for x in 9: g.army.stake(Vector2i(x,4))
	var stalled = g.army._add("p",Vector2i(0,9))
	g.army.crossing(stalled)
	expect(units("p").is_empty() and units("h").is_empty() and g.b.army.pending.size()==1,"河岸占满暂候")
	g.enemies.erase(g.at(Vector2i(7,4)))
	g.end_turn()
	expect(g.at(Vector2i(7,4)).get("kind","")=="h" and g.b.army.pending.is_empty(),"河岸空位恢复后入场")

func synergy_checks():
	fresh(["轻骑渡河","炮火掩护","车炮协同","骑踏先锋"])
	var p = units("p")[0]
	var h = units("h")[0]
	var c = units("c")[0]
	p.pos.y = 5
	g.army.crossing(p)
	expect(h.cd==2 and c.cd==2 and h.period==3 and c.period==3, "过河催马炮")
	p.pos.y = 4
	g.army.crossing(p)
	p.pos.y = 5
	g.army.crossing(p)
	expect(h.cd==2 and c.cd==2, "每卒仅触发一次")
	var before = Vector2i(4,4)
	h.pos = Vector2i(3,6)
	g.army.crossing(h,before)
	expect(g.at(before).get("kind","")=="q", "马过河在出发格添急行卒")
	h.pos = Vector2i(5,5)
	g.army.crossing(h,before)
	expect(units("q").size()==1, "每马只增一卒")
	var reserve = g.army._add("h",Vector2i(7,5))
	g.army.crossing(reserve,before)
	expect(units("q").size()==2 and units("q")[-1].pos.distance_squared_to(before)==1, "援马过河改投邻格")
	fresh(["增援","急行营","败军重整","快马"])
	var victims = units("p").slice(0,3) + units("q")
	g.fx.hits(victims,[9,9,9,9,9,9])
	expect(g.b.army.pending.size()==2 and from_policy("败军重整").is_empty(),"普通卒和急行卒合计六枚预告两援马")
	g.end_turn()
	expect(from_policy("败军重整").size()==2 and from_policy("败军重整").all(func(e):return e.pos.y==4 and e.cd==2), "整军在河岸生效")
	fresh(["步骑协同","骑炮协同","骑兵","重装"])
	g.fx.hit(units("h")[0],9)
	expect(units("p").all(func(e):return e.cd==1 and e.period==2), "死马催卒")
	g.fx.hits(units("h"),[9,9,9])
	expect(g.army.spawns().size()==2 and units("c").is_empty(),"骑炮每战两次")
	g.end_turn()
	expect(units("c").size()==2 and units("c").all(func(e):return e.hp==3 and e.steps==0), "援炮重装")

func palace_checks():
	fresh(["御林军","禁军出动","补防","殊死一搏","军令如山","困兽"])
	var king = units("g")[0]
	g.fx.hit(king,1)
	expect(king.hp==3 and not g.b.army.has("command"), "完全抵挡不触发军令")
	g.fx.hit(king,1)
	expect(king.hp==2 and g.enemies.all(func(e):return e==king or e.cd==1), "首次受伤军令生效")
	var h = units("h")[0]
	h.cd = 3
	var guard = units("a")[0]
	g.fx.hits([king,guard],[1,99])
	expect(king.hp==3 and h.cd==3 and g.b.army.half, "半血先于困兽，军令不重复")
	expect(g.army.spawns().size()==5, "同次半血、士亡、九宫阵亡")
	g.fx.hits([units("a")[0],units("e")[0]],[9,9])
	expect(g.army.spawns().size()==7, "补防逐个计数，禁军只触发一次")
	g.end_turn()
	expect(from_policy("禁军出动").size()==2 and from_policy("补防").size()==3, "九宫和补防的增援均到场")
	expect(from_policy("殊死一搏").size()==2 and units("c").size()==1 and units("r").size()==1, "残将召车炮")
	fresh(["御林军","困兽","补防","禁军出动","殊死一搏","军令如山"])
	g.fx.hits([units("g")[0],units("a")[0]],[20,20])
	expect(not g.b.army.has("command") and units("g").is_empty() and g.army.spawns().is_empty(), "斩将终止援军与回血")

func stage_invariance_checks():
	fresh()
	var opening = g.enemies.duplicate(true)
	expect(opening.size() == 6 and units("g").size() == 1 and units("p").size() == 3 and units("h").size() == 2, "底阵一将二马三卒")
	expect(units("g")[0].hp == 3 and units("p").all(func(p): return p.hp == 1 and p.cd == 2), "底阵三命将与普通卒")
	for stage in range(1, 10):
		fresh([], stage)
		expect(g.enemies == opening, "第%d战无敌策不得改变底阵" % stage)
		expect(("首领" in g.army.title(stage)) == (stage in [3,6,9]), "只保留首领标识")
		expect(Formation.eligible(stage, [], "精骑"), "底阵已有马")
		for name in ["护驾", "重装"]:
			expect(not Formation.eligible(stage, [], name), "强化牌不可假定关卡自带对应兵种")
		g.fx.hit(units("g")[0], 2)
		expect(g.army.spawns().is_empty() and g.army.warnings().is_empty(), "未选敌策不得有半血机制")
		for i in 10: g.end_turn()
		expect(g.enemies.size() == 6 and g.enemies.all(func(e): return e.source == "基础"), "未选敌策不得增援")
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
	expect(units("h").size() == 4 and units("r").is_empty(), "无额外车马")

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
	var pawn = units("p").filter(func(e): return g.fx.guards(e).is_empty())[0]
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
	expect(pool.size() > 37 and "升骑" in pool and "援兵不断" in pool, "新敌策已入库")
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
	health_checks()
	speed_checks()
	promotion_checks()
	synergy_checks()
	palace_checks()
	stage_invariance_checks()
	attack_checks()
	trial_checks()
	g.dispose()
	if failures == 0: print("Nine army checks passed")
	else: print("Nine army checks failed: ", failures)
	quit(int(failures > 0))
