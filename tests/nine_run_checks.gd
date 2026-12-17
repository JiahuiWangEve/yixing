extends SceneTree
## godot --headless --path game --script ../tests/nine_run_checks.gd
const Run = preload("res://nine_run.gd")
const SEEDS = 100
const GRADES = ["普通","稀有","传说"]
const RISKS = ["轻","中","重"]
const STARTERS = {
	"将":["短剑","短剑","长枪","投石","马行","车行","续命"],
	"马":["短剑","短剑","长枪","进击"],
	"炮车":["短剑","炮击","转进","展开","架炮"]
}
# Both rule and scene replays stop on the first suitable visible offer.
# The bound is only a test timeout. Rerolls are unlimited in game.
const REPLAY_SEED = 44
const MAX_REROLLS = 150
const VANGUARD = ["增援","铁骑","冲锋","披甲","驿马","精骑","老卒","抢渡","骑兵","败军重整","步骑协同"]
const REINFORCEMENTS = ["重装","接应","援军将至","军令如山","全军出击","炮火掩护","骑炮协同","殊死一搏"]
const CLAIMS = [
	["借阵", VANGUARD],
	["抢占要津", VANGUARD],
	["删牌", ["双士护驾","双象镇守","御林军","禁军","象阵","重甲亲卫"], "短剑"],
	["删牌", ["护驾","久经沙场","中军厚阵"], "转进"],
	["放弃", ["补防","随军医官","困兽","勤王","孤城","禁军出动","背城一战","护驾","久经沙场","中军厚阵"]],
	["放弃", ["双车并进"]],
	["放弃", REINFORCEMENTS],
	["放弃", REINFORCEMENTS]
]

static func visible_claim(run) -> Array:
	var target = CLAIMS[run.stage-1]
	var remove = run.collection.find(target[2]) if target.size() > 2 else -1
	for foe in run.foes:
		if foe in target[1] and run.can_claim(target[0],foe,remove):
			return [target[0],foe,remove]
	return []

# Take the central pawn as a screen in battles 1–3, then move to the
# guarded general's file. The two status cards reward a fresh firing line.
static func replay_turns(stage: int) -> Array:
	var move = [["行军",4,8]]
	var back = [["行军",4,9]]
	if stage == 1: return [move, back + [["展开"],["炮击",4,0]], [["炮击",4,0]]]
	if stage <= 3: return [move, back, move + [["展开"],["炮击",4,0]]]
	var shoot = [["行军",5,9 if stage == 4 else 8],["展开"],["炮击",5,0]]
	return [move, back, shoot] if stage == 4 else [move, shoot]

var g = Run.new()
var failures = 0
var checks = 0
var campaigns = 0
var replay_won = false

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures < 12:
			push_error("九战 %s 种子%d 第%d战第%d轮 %s" % [g.role, g.run_seed, g.stage, g.turn, label])
	return ok

func _initialize() -> void:
	draw_checks()
	reward_checks()
	cap_checks()
	pool_checks()
	replay()
	sample_runs()
	check(replay_won and campaigns == SEEDS * Run.ROLES.size(), "所有场次均应完成")
	g.dispose()
	print("NINE RUN RESULT ", checks - failures, " passed, ", failures, " failed; replay won: ", replay_won, "; reward simulations: ", campaigns)
	quit(int(failures > 0))

func same_cards(a: Array, b: Array) -> bool:
	var left = a.duplicate()
	var right = b.duplicate()
	left.sort()
	right.sort()
	return left == right

func draw_checks() -> void:
	for role in Run.ROLES:
		g.start(role, 128)
		var initial = g.snapshot()
		var kinds = g.enemies.map(func(e): return e.kind)
		check(same_cards(kinds,["g","p","p","p","h","h"]), "开局一将三卒两马")
		check(not g.reroll() and initial == g.snapshot(), "战斗中不能重抽")
		check(g.hand.is_empty() and g.energy == 3 and same_cards(g.deck, STARTERS[role]), "初始手牌、气和牌组")
		check(not g.cycle(-1, false) and not g.cycle(0, true) and g.snapshot() == initial, "不可弃免费步或过空手牌")
		var step = Vector2i(3,7) if role == "马" else Vector2i(4,8)
		check(g.play(-1, [step]) and g.hand.size() == (0 if role == "将" else 1), "免费步抽牌")
		check(g.free_used and not g.cycle(-1, true), "免费步不可重复过牌")
		g.end_turn()
		check(g.turn == 2 and g.hand.size() == (1 if role == "马" else 2), "回合末抽牌")
		check(g.energy == 3 and not g.free_used and g.moves == 0 and g.last_pos == Vector2i(-1,-1), "移步与费用重置")
		var before = g.snapshot()
		var old = g.hand[0]
		check(g.cycle(0, false) and g.energy == 2 and g.discard == [old] and g.hand.size() == before.hand.size()-1, "弃牌花1气不补抽")
		var discarded = g.snapshot()
		check(not g.cycle(-1, true) and g.snapshot() == discarded, "气不足时原样保留")
		check(g.undo() and g.snapshot() == before, "撤销弃牌")
		check(g.cycle(0, true) and g.energy == 0 and g.discard == [old] and g.hand.back() == before.deck.back(), "3气换牌")
		g.restart()
		check(g.snapshot() == initial and not g.undo(), "本战重来恢复牌序并清空历史")
		check(g.cycle(-1, true) and g.energy == 0 and g.free_used and g.discard.is_empty() and g.hand == [initial.deck.back()], "过免费步不入弃堆")
	g.start("将", 38)
	g.draw(10)
	var full = g.snapshot()
	g.draw()
	check(g.hand.size() == 6 and g.deck.size() == 1 and g.snapshot() == full, "第七张保留在牌库")
	g.start("马", 38)
	g.draw(6)
	check(g.cycle(0, false) and g.cycle(0, false), "建立弃牌堆")
	var empty = g.snapshot()
	g.draw(2)
	var reshuffled = g.snapshot()
	check(g.discard.is_empty() and same_cards(g.hand, g.collection), "耗尽牌库才回洗")
	g.restore(empty)
	g.draw(2)
	check(g.snapshot() == reshuffled, "还原后回洗顺序不变")
	g.start("炮车", 38)
	g.give("转移")
	check(not g.cycle(0, false) and g.cycle(0, true) and g.discard.is_empty(), "临时牌不能弃，过牌后移除")
	g.give("转移")
	g.end_turn()
	check("转移" not in g.hand + g.discard + g.deck, "回合末移除临时牌")

# Skip combat only in the independent reward tests. Keep the real formation,
# damage resolver, victory check, offer generator and stage transition.
func finish_stage() -> bool:
	for e in g.enemies:
		if e.kind == "g":
			return g.fx.hit(e, e.hp + 3) and g.check_end()
	return false

func reward_checks() -> void:
	g.start("马", 112)
	finish_stage()
	var policy = g.foes[0]
	var before = g.snapshot()
	check(not g.claim(g.offers[0], "") and not g.claim("放弃", "") and not g.claim("", policy), "奖励和放弃都要敌策")
	check(not g.claim("回血", policy) and not g.claim("删牌", policy, -1) and g.snapshot() == before, "满命、无效删牌不可领取")
	check(g.claim("删牌", policy, 0) and g.collection == before.collection.slice(1) and g.edicts == [policy], "只删除指定副本")
	finish_stage()
	policy = g.foes[0]
	check(not g.claim("删牌", policy, 0), "至少保留三张")
	before = g.snapshot()
	check(g.claim("放弃", policy) and g.edicts == before.edicts + [policy] and g.collection == before.collection, "放弃也要承受所选敌策")
	g.fx.lose(2, false)
	finish_stage()
	policy = g.foes[0]
	check(g.claim("回血", policy) and g.lives == 2 and g.edicts.back() == policy, "伤势跨战，休整只回复1命")
	finish_stage()
	g.collection = ["短剑","马行","车行","借道"]
	check(not g.can_claim("删牌", g.foes[0], 0) and g.can_claim("删牌", g.foes[0], 1), "保留最后一种攻击手段")
	# Keep the real offer generator in this test, too. Find a permanent
	# status and use the enemy paired with it, without editing either row.
	var status = ""
	for _i in MAX_REROLLS:
		for name in g.offers:
			if g.cards[name].kind == "状态牌":
				status = name
				break
		if not status.is_empty(): break
		if not check(g.reroll(), "合法重抽"): return
	if not check(status != "", "奖励池可抽到状态牌"): return
	var pair = g.foes[g.offers.find(status)]
	before = g.snapshot()
	for i in 3:
		for j in 3:
			check(g.can_pair(g.offers[i], g.foes[j]) == (i == j), "同一组才可选")
			if i != j: check(not g.claim(g.offers[i], g.foes[j]), "不可换绑其他组，即使等级满足")
		for alternative in ["回血","删牌","放弃"]:
			check(g.can_claim(alternative,g.foes[i],1), "不领牌可任配本次三条敌策")
	check(g.snapshot() == before and not g.can_claim("放弃","双车并进"), "错配不改局，不能选未出现的敌策")
	check(g.claim(status,pair) and g.passives == [status] and status not in g.deck, "状态常驻，不占牌库")
	var next = g.snapshot()
	g.restore(before)
	check(g.offers == before.offers and g.foes == before.foes, "存档恢复原配对")
	check(g.claim(status,pair) and g.snapshot() == next, "恢复奖励后仍为同样的棋局与牌序")

func cap_checks() -> void:
	g.start("马", 901)
	g.stage = 5
	g.passives = ["追风蹄铁"]
	g.edicts = ["披甲","披甲","双士护驾","坚城"]
	g.collection = []
	for i in g.cards["短剑"].cap: g.collection.append("短剑")
	g.begin_stage()
	finish_stage()
	var stackable = false
	for i in 100:
		check("追风蹄铁" not in g.offers and "短剑" not in g.offers and "披甲" not in g.foes, "状态唯一，战斗牌与敌策封顶")
		if "坚城" in g.foes:
			stackable = true
		g.roll()
	check(stackable, "未到上限仍可叠加")

func pool_checks() -> void:
	# Compare draws from the exact same RNG state across the entire run. The
	# starting deck is held fixed so only stage and enemy pressure can differ.
	var samples = 320
	for role in Run.ROLES:
		g.start(role, 1203)
		var expected = g.cards.keys().filter(func(n):
			var c = g.cards[n]
			return c.kind != "敌策" and c.pool[role][1] > 0 and g.collection.count(n) < c.cap)
		var seen = {}
		var ordinary_only = 0
		for seed_value in samples:
			g.stage = 1
			g.edicts = []
			g.rng.seed = 91234 + seed_value
			g.roll()
			var first = g.offers
			if first.all(func(n): return g.cards[n].grade == "普通"): ordinary_only += 1
			for name in first: seen[name] = true
			for stage in range(2,9):
				g.rng.seed = 91234 + seed_value
				g.stage = stage
				g.edicts = ["增援","披甲","御林军","护驾","补防","双车并进","重装"].slice(0,stage-1)
				g.roll()
				check(g.offers == first, "同牌组与随机状态下关卡和敌策不改变玩家奖励")
		check(ordinary_only > 0 and ordinary_only < samples, "全普通是随机结果之一")
		check(same_cards(seen.keys(), expected), "第一战即有机会取得职业全部非零权重牌")
		print("First-win pool ",role," ",seen.size(),"/",expected.size(),", all common ",ordinary_only,"/",samples)
	# Three legends can coexist. High grades must never bypass the phase.
	g.start("马", 7)
	for stage in [1, 8]:
		g.stage = stage
		if stage == 8:
			g.edicts = ["抢渡","骑兵增援","禁军","护驾","勤王","双车并进","重装"]
		g.rng.seed = 3413
		g.roll()
		check(same_cards(g.offers, ["踏遍山河","千里行","踏阵长缨"]), "首战和后期同样可抽到三张传说")
		check(g.foes.size() == 3 and g.foes.all(func(n):
			return g.foes.count(n) == 1 and stage in g.cards[n].stages and g.army.eligible(n)
		), "三张传说各绑定不同且在当前阶段可用的敌策")

func replay() -> void:
	g.start("炮车", REPLAY_SEED)
	var rounds = 0
	var rerolls = 0
	for i in 9:
		var turns = replay_turns(i+1)
		rounds += turns.size()
		if not check(g.stage == i+1 and g.phase == "battle" and g.edicts.size() == i, "录像开局"): return
		for j in turns.size():
			if not check(g.turn == j+1 and g.phase == "battle", "录像回合"): return
			for action in turns[j]:
				var free = action[0] == g.free_name()
				var index = -1 if free else g.hand.find(action[0])
				var picks = [] if action.size() == 1 else [Vector2i(action[1],action[2])]
				if not check((free or index >= 0) and g.play(index,picks), "录像出牌 " + str(action)): return
			if j+1 < turns.size(): g.end_turn()
		if i == 8: break
		if not check(g.phase == "reward" and g.lives > 0, "击败敌将后结算"): return
		# Exercise the mouse and keyboard rerolls from the UI replay.
		if i == 0:
			if not check(g.reroll() and g.reroll(), "首胜两次重抽"): return
		var claim = visible_claim(g)
		for attempt in MAX_REROLLS:
			if claim: break
			if not check(g.reroll(), "重抽"): return
			claim = visible_claim(g)
		if not check(not claim.is_empty(), "未出现目标组合 " + str(CLAIMS[i])): return
		rerolls += g.rerolls
		if not check(g.claim(claim[0],claim[1],claim[2]), "录像领取 " + str(claim)): return
		check(not g.undo() and g.edicts.back() == claim[1], "不可跨战撤销")
	replay_won = g.phase == "win" and g.stage == 9 and g.lives > 0
	check(replay_won and g.offers.is_empty() and g.foes.is_empty() and not g.reroll(), "第九战直接通关")
	check(g.passives == ["借阵","抢占要津"] and same_cards(g.collection, ["展开","炮击","架炮"]), "通关牌组")
	print("Replay seed ",REPLAY_SEED,", turns ",rounds,", rerolls ",rerolls,", lives ",g.lives,", edicts ",g.edicts)
	g.restart()
	check(g.stage == 9 and g.phase == "battle" and g.edicts.size() == 8 and g.snapshot() == g.opening, "只重来本战")

func sample_runs() -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = 912
	for role in Run.ROLES:
		for seed_value in range(1, SEEDS+1):
			g.start(role, seed_value)
			for stage in range(1, 10):
				if not check(g.phase == "battle" and g.stage == stage and g.edicts.size() == stage-1, "连续九战"): return
				check(g.hand.is_empty() and g.discard.is_empty() and same_cards(g.deck, g.collection), "每战空手重新洗牌")
				if not check(finish_stage(), "斩将结算"): return
				if stage == 9: break
				if not check(g.phase == "reward" and g.offers.size() == 3 and g.foes.size() == 3, "各三张备选"): return
				for name in g.foes:
					var c = g.cards[name]
					check(c.kind == "敌策" and c.pool[role][1] > 0 and g.foes.count(name) == 1, "敌策适用且不重复")
					check(g.edicts.count(name) < c.cap and g.army.eligible(name), "敌策上限与下一战适用性")
					check(stage in c.stages, "敌策仅在所属阶段出现")
					check(g.can_claim("放弃", name), "任何敌策都可配放弃")
				for slot in g.offers.size():
					var name = g.offers[slot]
					var c = g.cards[name]
					check(c.kind != "敌策" and c.pool[role][1] > 0 and g.offers.count(name) == 1, "奖励适用且不重复")
					check(name not in g.passives and g.collection.count(name) < c.cap, "奖励未达上限")
					var bound = g.foes[slot]
					var risk = RISKS.find(g.cards[bound].risk)
					var legal = g.foes.filter(func(p): return g.can_claim(name, p))
					if not check(legal == [bound], "每张奖励独占一个固定敌策"): return
					for other in g.offers.size():
						if GRADES.find(g.cards[g.offers[other]].grade) >= GRADES.find(c.grade): continue
						var other_risk = RISKS.find(g.cards[g.foes[other]].risk)
						check(risk >= other_risk, "稀有度更高的玩家牌不能配到更轻的敌策")
				var slot = rng.randi_range(0,2)
				var choice = g.offers[slot]
				var foe = g.foes[slot]
				var previous = g.count(choice) + g.collection.count(choice)
				if not check(g.claim(choice,foe) and g.edicts.back() == foe, "合法奖励未能领取"): return
				check(g.count(choice) + g.collection.count(choice) == previous + 1, "只获得一份奖励")
			if not check(g.phase == "win" and g.edicts.size() == 8 and not g.reroll(), "八次配对后通关"): return
			campaigns += 1
