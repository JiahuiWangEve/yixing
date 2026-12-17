extends RefCounted
## Each row describes the edicts offered AFTER this victory. Classes, player
## rarity and the number of rerolls never affect the composition of a row.
const TITLES = ["","先锋增兵","马卒联动","士象入阵","巩固中军","城防补强","车炮入阵","三军协同","决战敌策"]
const MIX = [
	{},
	{"增兵":55,"强兵":30,"马卒联动":15},
	{"增兵":25,"强兵":30,"马卒联动":45},
	{"士象":100},
	{"守卫":40,"生命":40,"护军":15,"先锋":5},
	{"守卫":35,"生命":30,"护军":25,"先锋":10},
	{"车炮":100},
	{"重装":35,"全军":20,"协同":25,"增兵":15,"防御":5},
	{"重装":15,"全军":30,"协同":30,"增兵":15,"防御":10}
]
const RANK = {"普通":0,"稀有":1,"传说":2,"轻":0,"中":1,"重":2}
# A link is symmetric. Two different earlier choices can strengthen one
# candidate, but a repeated edict or a second link never counts twice.
const LINKS = {
	"增援":["披甲","抢渡","骑兵增援","升骑","败军重整","冲锋","炮火掩护"],
	"五卒连营":["披甲","抢渡","骑兵增援","升骑","败军重整","老卒","冲锋","炮火掩护"],
	"急行营":["披甲","老卒","升骑","骑兵增援","轻骑渡河","败军重整","炮火掩护"],
	"前锋营":["抢渡","步骑协同","快马","骑兵增援","兵贵神速","精骑","披甲"],
	"抢渡":["老卒","骑兵增援","轻骑渡河","冲锋","升骑","兵贵神速","炮火掩护"],
	"冲锋":["老卒","升骑","骑兵增援","轻骑渡河","炮火掩护"],
	"升骑":["快马","精骑","骑踏先锋","披甲","老卒"],
	"骑兵增援":["精骑","快马","败军重整","骑踏先锋","骑炮协同","轻骑渡河"],
	"骑兵":["精骑","快马","步骑协同","骑踏先锋","兵贵神速","骑炮协同"],
	"游骑":["精骑","快马","步骑协同","骑踏先锋","兵贵神速","骑炮协同"],
	"铁骑":["精骑","快马","骑踏先锋","轻骑渡河","兵贵神速"],
	"驿马":["精骑","快马","步骑协同","骑踏先锋","兵贵神速"],
	"后军":["精骑","快马","步骑协同","升骑","骑兵增援","披甲","轻骑渡河"],
	"骑踏先锋":["快马","步骑协同","败军重整","披甲","轻骑渡河","老卒"],
	"败军重整":["精骑","快马","步骑协同","骑炮协同"],
	"双士护驾":["忠烈","固守九宫","相互照应","困兽","补防","众星拱月"],
	"禁军":["忠烈","固守九宫","护驾","层层设防","补防","相互照应"],
	"双象镇守":["护驾","层层设防","铜墙铁壁","中军厚阵","结阵"],
	"象阵":["护驾","层层设防","铜墙铁壁","中军厚阵","结阵"],
	"重甲亲卫":["随军医官","固守九宫","相互照应","严阵以待","困兽"],
	"宫廷卫队":["勤王","背城一战","众星拱月","固守九宫","殊死一搏"],
	"御林军":["护驾","忠烈","相互照应","补防","铜墙铁壁","层层设防","严阵以待"],
	"严阵以待":["百战之师","坚城","护驾","忠烈","补防","中军厚阵","铜墙铁壁","久经沙场"],
	"坚城":["勤王","孤城","殊死一搏","背城一战","军令如山"],
	"相互照应":["铜墙铁壁","百战之师","护驾"],
	"层层设防":["铜墙铁壁","护驾","百战之师"],
	"双炮压阵":["重装","炮火掩护","抢渡","接应","催阵"],
	"车马夹击":["精骑","重装","催阵","战车护卫","骑炮协同"],
	"车马炮":["炮火掩护","重装","催阵","战车护卫","骑炮协同"],
	"重装战车":["战车护卫","重装","催阵","全军出击"],
	"双车并进":["战车护卫","重装","催阵","军令如山"],
	"重炮营":["炮火掩护","重装","催阵","接应"],
	"车炮协同":["炮火掩护","战车护卫","重装","催阵"],
	"重装":["车马夹击","双炮压阵","援兵不断","援军将至","拱卫王城","车马炮","骑炮协同"],
	"战车护卫":["车马夹击","车马炮","双炮压阵","骑兵增援"]
}

static func linked(a: String, b: String) -> bool:
	return a in LINKS.get(b,[]) or b in LINKS.get(a,[])

static func multiplier(name: String, edicts: Array) -> int:
	var first = ""
	for previous in edicts:
		if previous == first or not linked(name,previous): continue
		if not first.is_empty(): return 3
		first = previous
	return 1 if first.is_empty() else 2

static func fortifies(card: Dictionary) -> bool:
	return card.groups.get("4") in ["守卫","生命"] and card.name != "随军医官"

static func needs_defense(g) -> bool:
	return g.stage == 5 and not g.edicts.any(func(n): return fortifies(g.cards[n]))

# First choose a family, then choose a card within that family. The number of
# different cards in a family must not silently change its listed probability.
static func _pick(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total = 0
	for weight in weights.values(): total += weight
	if total <= 0: return ""
	var ticket = rng.randi_range(0,total-1)
	for name in weights:
		ticket -= weights[name]
		if ticket < 0: return name
	return ""

static func pool(g) -> Dictionary:
	var groups = {}
	var round_key = str(g.stage)
	var defense = needs_defense(g)
	for n in g.cards:
		var c: Dictionary = g.cards[n]
		if c.kind != "敌策" or not c.groups.has(round_key): continue
		if defense and not fortifies(c): continue
		var weight = c.pool[g.role][1]
		if weight <= 0 or g.edicts.count(n) >= c.cap or not g.army.eligible(n): continue
		var category = c.groups[round_key]
		if not groups.has(category): groups[category] = {}
		groups[category][n] = weight * multiplier(n,g.edicts)
	return groups

static func guaranteed(g, n: String) -> bool:
	if g.stage == 1: return g.cards[n].groups.get("1") == "增兵"
	if g.stage == 2: return multiplier(n,g.edicts) > 1
	return true

static func choose(g, groups: Dictionary) -> Array:
	var result = []
	var satisfied = g.stage > 2
	var mix: Dictionary = MIX[g.stage]
	for slot in 3:
		# Restrict only the final slot if the first two missed the guarantee.
		var choices = groups
		if slot == 2 and not satisfied:
			var required = {}
			for bucket in groups:
				for n in groups[bucket]:
					if not guaranteed(g,n): continue
					if not required.has(bucket): required[bucket] = {}
					required[bucket][n] = groups[bucket][n]
			if required: choices = required
		var weights = {}
		for bucket in choices:
			if not choices[bucket].is_empty(): weights[bucket] = mix[bucket]
		var bucket = _pick(g.rng, weights)
		if bucket.is_empty(): return []
		var n = _pick(g.rng, choices[bucket])
		groups[bucket].erase(n)
		result.append(n)
		satisfied = satisfied or guaranteed(g,n)
	return result

static func pair(g, rewards: Array, policies: Array) -> Array:
	# Leave the player's original lottery order intact. Break ties at random
	# before assigning the more threatening edicts to higher grades.
	var positions = range(rewards.size())
	g._shuffle(positions)
	g._shuffle(policies)
	positions.sort_custom(func(i,j):return RANK[g.cards[rewards[i]].grade] < RANK[g.cards[rewards[j]].grade])
	policies.sort_custom(func(a,b):return RANK[g.cards[a].risk] < RANK[g.cards[b].risk])
	var result = []
	result.resize(rewards.size())
	for i in positions.size(): result[positions[i]] = policies[i]
	return result
