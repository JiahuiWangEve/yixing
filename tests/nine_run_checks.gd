extends SceneTree
## godot --headless --path game --script ../tests/nine_run_checks.gd
const Run = preload("res://nine_run.gd")
const SEEDS = 100
const STARTERS = {
	"将":["短剑","短剑","长枪","投石","马行","车行","续命"],
	"马":["短剑","短剑","长枪","进击"],
	"炮车":["短剑","炮击","转进","展开","架炮"]
}
# Full seed-38 run with no state edits. Each row is a turn, including passes.
# A targeted action stores the card name and its zero-based file and row.
const CLAIMS = [
	["删牌","增援","短剑"],
	["借阵","护驾"],
	["回膛","老卒"],
	["镇关炮印","随军医官"],
	["删牌","披甲","转进"],
	["放弃","援军将至"],
	["抢占要津","重装"],
	["放弃","急行营"]
]
const BATTLES = [
	[ # 第1战
		[["行军",4,8]],
		[["行军",4,9],["展开"],["炮击",4,0]],
		[],
		[["炮步",3,9],["架炮",3,8],["炮击",3,0]]
	],
	[ # 第2战
		[["行军",4,8],["展开"],["炮击",4,0]],
		[["炮击",4,0]]
	],
	[ # 第3战
		[["行军",5,9],["展开"],["架炮",5,8],["炮击",5,0]],
		[],
		[["炮击",5,0]],
		[["架炮",5,8]],
		[["炮击",5,0]],
		[],
		[["炮击",5,0]]
	],
	[ # 第4战
		[["行军",4,8]],
		[["行军",4,9],["展开"],["炮击",4,0],["回膛"],["炮击",4,0]]
	],
	[ # 第5战
		[["行军",4,8]],
		[["行军",4,9],["展开"],["炮击",4,0],["回膛"],["炮击",4,0]]
	],
	[ # 第6战
		[["行军",5,9],["展开"],["架炮",5,8],["炮击",5,0]],
		[["炮击",5,0],["回膛"],["炮击",5,0]],
		[["炮步",4,9]],
		[],
		[["炮击",4,0]]
	],
	[ # 第7战
		[["行军",5,9]],
		[["行军",5,8],["展开"],["架炮",5,7],["炮击",5,0]],
		[["炮步",5,9]],
		[["炮步",4,9]],
		[["炮击",4,0],["回膛"],["炮击",4,0]]
	],
	[ # 第8战
		[["行军",4,8],["展开"],["炮击",4,0],["回膛"],["炮击",4,0]]
	],
	[ # 第9战
		[["行军",5,9],["架炮",5,8]],
		[["行军",4,9]],
		[["行军",5,9],["展开"],["炮击",5,0],["回膛"],["炮击",5,0]],
		[["架炮",5,8],["炮击",5,0]],
		[["回膛"],["炮击",5,0]],
		[],
		[["炮步",5,8]],
		[["炮步",5,7]],
		[["炮击",5,0],["回膛"],["炮击",5,0]]
	]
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
	for c in ["短剑","连袭","踏遍山河"]:
		for p in ["增援","接应","后军"]:
			var allowed = c == "短剑" or p == "后军" or (c == "连袭" and p == "接应")
			check(g.can_pair(c, p) == allowed, "奖励与敌策等级搭配 %s / %s" % [c, p])
	g.offers = ["踏遍山河","连袭","短剑"]
	g.foes = ["增援","接应","后军"]
	before = g.snapshot()
	check(not g.claim("踏遍山河","接应") and not g.claim("连袭","增援") and g.snapshot() == before, "错误等级不能提交")
	check(g.claim("踏遍山河","后军") and g.passives == ["踏遍山河"] and "踏遍山河" not in g.deck, "状态常驻，不占牌库")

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

func replay() -> void:
	g.start("炮车", 38)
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
	check(g.passives == ["借阵","镇关炮印","抢占要津"] and same_cards(g.collection, ["展开","架炮","炮击","回膛"]), "通关牌组")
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
					check(c.kind == "敌策" and c.first <= stage and c.pool[role][1] > 0 and g.foes.count(name) == 1, "敌策适用且不重复")
					check(g.edicts.count(name) < c.cap and g.army.eligible(name), "敌策上限与下一战适用性")
					check(g.can_claim("放弃", name), "任何敌策都可配放弃")
				for name in g.offers:
					var c = g.cards[name]
					check(c.kind != "敌策" and c.first <= stage and c.pool[role][1] > 0 and g.offers.count(name) == 1, "奖励适用且不重复")
					check(name not in g.passives and g.collection.count(name) < c.cap, "奖励未达上限")
					if not check(g.foes.any(func(p): return g.can_claim(name, p)), "奖励必须有可配敌策"): return
				var choice = g.offers[rng.randi_range(0,2)]
				var legal = g.foes.filter(func(p): return g.can_claim(choice, p))
				var foe = legal[rng.randi_range(0,legal.size()-1)]
				var previous = g.count(choice) + g.collection.count(choice)
				if not check(g.claim(choice,foe) and g.edicts.back() == foe, "合法奖励未能领取"): return
				check(g.count(choice) + g.collection.count(choice) == previous + 1, "只获得一份奖励")
			if not check(g.phase == "win" and g.edicts.size() == 8, "八次配对后通关"): return
			campaigns += 1
