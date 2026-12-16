extends SceneTree
## godot --headless --path game --script ../tests/nine_run_checks.gd
const Run = preload("res://nine_run.gd")
const SEEDS = 100
const STARTERS = {
	"将":["短剑","短剑","长枪","投石","马行","车行","续命"],
	"马":["短剑","短剑","长枪","进击"],
	"炮车":["短剑","炮击","转进","展开","架炮"]
}
# A real seed-44 win. Each turn uses only the displayed cards, followed by
# the choice paired with its edict (or a non-card choice plus one edict).
const CLAIMS = [
	["借阵", "驿马"],
	["删牌", "冲锋", "短剑"],
	["删牌", "铁骑", "架炮"],
	["放弃", "披甲"],
	["放弃", "援军将至"],
	["放弃", "车马夹击"],
	["放弃", "严阵以待"],
	["放弃", "骑兵增援"],
]
const BATTLES = [
	[[["行军", 4, 8]], [["行军", 4, 9], ["展开"], ["炮击", 4, 0]], [["炮击", 4, 0]]],
	[[["行军", 4, 8]], [["行军", 4, 9]], [["行军", 4, 8], ["展开"], ["炮击", 4, 0]]],
	[[["行军", 4, 8]], [["行军", 4, 9], ["展开"], ["炮击", 4, 0]]],
	[[["行军", 4, 8], ["展开"], ["炮击", 4, 0]]],
	[[["行军", 4, 8], ["炮击", 4, 0]], [["行军", 4, 9], ["展开"], ["炮击", 4, 0]]],
	[[["行军", 4, 8], ["展开"], ["炮击", 4, 0]]],
	[[["行军", 4, 8], ["炮击", 4, 0]], [["行军", 4, 9], ["展开"], ["炮击", 4, 0]]],
	[[["行军", 4, 8]], [["行军", 4, 9], ["展开"], ["炮击", 4, 0]]],
	[[["行军", 4, 8]], [["行军", 4, 9], ["展开"], ["炮击", 4, 0]]],
]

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
	g.offers = ["踏遍山河","连袭","短剑"]
	g.foes = ["后军","接应","增援"]
	before = g.snapshot()
	for i in 3:
		for j in 3:
			check(g.can_pair(g.offers[i], g.foes[j]) == (i == j), "同一组才可选")
			if i != j: check(not g.claim(g.offers[i], g.foes[j]), "不可换绑其他组，即使等级满足")
		for alternative in ["回血","删牌","放弃"]:
			check(g.can_claim(alternative,g.foes[i],1), "不领牌可任配本次三条敌策")
	check(g.snapshot() == before and not g.can_claim("放弃","冲锋"), "错配不改局，不能选未出现的敌策")
	check(g.claim("踏遍山河","后军") and g.passives == ["踏遍山河"] and "踏遍山河" not in g.deck, "状态常驻，不占牌库")
	var next = g.snapshot()
	g.restore(before)
	check(g.offers == before.offers and g.foes == before.foes, "存档恢复原配对")
	check(g.claim("踏遍山河","后军") and g.snapshot() == next, "恢复奖励后仍为同样的棋局与牌序")

func cap_checks() -> void:
	g.start("马", 901)
	g.stage = 6
	g.passives = ["追风蹄铁"]
	g.edicts = ["增援","增援","增援","坚城","坚城","坚城","坚城"]
	g.collection = []
	for i in g.cards["短剑"].cap: g.collection.append("短剑")
	g.begin_stage()
	finish_stage()
	var stackable = false
	for i in 100:
		check("追风蹄铁" not in g.offers and "短剑" not in g.offers and "增援" not in g.foes, "状态唯一，战斗牌与敌策封顶")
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
				g.edicts = ["御林军","炮营","增援","骑兵","冲锋","披甲","巡边车"].slice(0,stage-1)
				g.roll()
				check(g.offers == first, "同牌组与随机状态下关卡和敌策不改变玩家奖励")
		check(ordinary_only > 0 and ordinary_only < samples, "全普通是随机结果之一")
		check(same_cards(seen.keys(), expected), "第一战即有机会取得职业全部非零权重牌")
		print("First-win pool ",role," ",seen.size(),"/",expected.size(),", all common ",ordinary_only,"/",samples)
	# Three legends can coexist without reducing the number of offers. They
	# require three different heavy edicts, including on the very first win.
	g.start("马", 7)
	for stage in [1, 8]:
		g.stage = stage
		if stage == 8:
			g.edicts = ["抢渡","增援","急行营","后军","骑兵增援","百战之师","背城一战"]
		g.rng.seed = 3413
		g.roll()
		check(same_cards(g.offers, ["踏遍山河","千里行","踏阵长缨"]), "首战和后期同样可抽到三张传说")
		check(g.foes.size() == 3 and g.foes.all(func(n):
			return g.foes.count(n) == 1 and g.cards[n].risk == "重" and g.army.eligible(n)
		), "三张传说各绑定不同的可用重策")

func replay() -> void:
	g.start("炮车", 44)
	for i in BATTLES.size():
		var turns = BATTLES[i]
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
		var claim = CLAIMS[i]
		var remove = g.collection.find(claim[2]) if claim.size() > 2 else -1
		if not check(g.claim(claim[0],claim[1],remove), "录像领取 " + str(claim)): return
		check(not g.undo() and g.edicts.back() == claim[1], "不可跨战撤销")
	replay_won = g.phase == "win" and g.stage == 9 and g.lives > 0
	check(replay_won and g.offers.is_empty() and g.foes.is_empty(), "第九战直接通关")
	check(g.passives == ["借阵"] and same_cards(g.collection, ["展开","炮击","转进"]), "通关牌组")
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
					check(g.can_claim("放弃", name), "任何敌策都可配放弃")
				for name in g.offers:
					var c = g.cards[name]
					check(c.kind != "敌策" and c.pool[role][1] > 0 and g.offers.count(name) == 1, "奖励适用且不重复")
					check(name not in g.passives and g.collection.count(name) < c.cap, "奖励未达上限")
					var bound = g.foes[g.offers.find(name)]
					var risk = g.cards[bound].risk
					var legal = g.foes.filter(func(p): return g.can_claim(name, p))
					if not check(legal == [bound], "每张奖励独占一个固定敌策"): return
					if c.grade == "稀有": check(risk != "轻", "稀有牌绑定中或重敌策")
					if c.grade == "传说": check(risk == "重", "传说牌总是绑定重敌策")
					if g.cards[bound].first > stage: check(c.grade == "传说", "提前出现的传说允许提前绑定重敌策")
				var slot = rng.randi_range(0,2)
				var choice = g.offers[slot]
				var foe = g.foes[slot]
				var previous = g.count(choice) + g.collection.count(choice)
				if not check(g.claim(choice,foe) and g.edicts.back() == foe, "合法奖励未能领取"): return
				check(g.count(choice) + g.collection.count(choice) == previous + 1, "只获得一份奖励")
			if not check(g.phase == "win" and g.edicts.size() == 8, "八次配对后通关"): return
			campaigns += 1
