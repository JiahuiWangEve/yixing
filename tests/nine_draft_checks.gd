extends SceneTree
## Distribution tests draw through the production picker. Use a fixed RNG and
## compare the FIRST slot before sorting, without late-slot constraints.
const Run = preload("res://nine_run.gd")
const Draft = preload("res://nine_draft.gd")
const PATH = ["增援","抢渡","双士护驾","层层设防","补防","车炮协同","重装"]
const EXPECTED = [
	{}, {"增兵":55,"强兵":30,"马卒联动":15}, {"增兵":25,"强兵":30,"马卒联动":45},
	{"士象":100}, {"守卫":40,"生命":40,"护军":15,"先锋":5},
	{"守卫":35,"生命":30,"护军":25,"先锋":10}, {"车炮":100},
	{"重装":35,"全军":20,"协同":25,"增兵":15,"防御":5},
	{"重装":15,"全军":30,"协同":30,"增兵":15,"防御":10}
]
var g = Run.new()
var checks = 0
var failures = 0

func check(ok: bool, note: String):
	checks += 1
	if not ok:
		if failures < 12: push_error(note + " " + str(g.edicts))
		failures += 1

func distribution():
	g.start("将", 7065)
	var seen = {}
	for stage in range(1,9):
		g.stage = stage
		g.edicts = PATH.slice(0,stage-1)
		var groups = Draft.pool(g)
		var counts = {}
		for bucket in EXPECTED[stage]:
			check(groups.has(bucket),"missing bucket " + bucket)
			counts[bucket] = 0
		for i in 3000:
			var row = Draft.choose(g,groups.duplicate(true))
			if row.size() != 3:
				check(false,"incomplete draft")
				return
			counts[g.cards[row[0]].groups[str(stage)]] += 1
			for n in row: seen[n] = true
		for bucket in counts:
			check(absf(counts[bucket] / 30.0 - EXPECTED[stage][bucket]) < 3.2,"category weights "+str(counts))
		print("Draft ",stage," first-slot counts ",counts)
	var active = g.cards.keys().filter(func(n): return g.cards[n].kind=="敌策" and g.cards[n].stages)
	check(active.size()==72 and seen.size()==active.size(),"all live edicts appear")
	check("宫卫" not in seen and "象兵" not in seen,"single pieces reserved for trials")
	check(Draft.multiplier("骑兵增援",[])==1 and Draft.multiplier("骑兵增援",["增援"])==2 and Draft.multiplier("骑兵增援",["增援","抢渡"])==3,"synergy multipliers")
	check(Draft.multiplier("骑兵增援",["增援","增援"])==2,"no double counting")
	for n in Draft.LINKS:
		check(n in g.cards and Draft.LINKS[n].all(func(m):return m in g.cards and n!=m),"unknown link "+n)

func constraints():
	g.start("马",7000)
	g.stage = 2
	for first in g.cards:
		if 1 not in g.cards[first].get("stages",[]): continue
		g.edicts = [first]
		for i in 30:
			check(g.roll() and g.foes.any(func(n):return Draft.linked(n,first)),"second victory lacks link to "+first)
	g.stage = 5
	g.edicts = ["增援","披甲","宫廷卫队","勤王"]
	for i in 100:
		check(g.roll() and g.foes.all(func(n):return Draft.fortifies(g.cards[n])),"missing defensive catch-up")
	g.edicts[3] = "护驾"
	check(not Draft.needs_defense(g) and Draft.pool(g).has("护军"),"already fortified")
	g.edicts = ["五卒连营","抢渡","双士护驾","固守九宫","困兽","双车并进","重装"]
	g.stage = 8
	for i in 40:
		check(g.roll() and g.foes.all(func(n):return g.cards[n].risk=="重" and g.army.eligible(n)),"finale uses legal heavy edicts only")

func sampling():
	for role in Run.ROLES:
		g.start(role, 912347)
		var opening = g.snapshot()
		check(not g.reroll() and g.snapshot()==opening,"no battle reroll")
		for stage in range(1,9):
			g.enemies = g.enemies.filter(func(e):return e.kind!="g")
			g.check_end()
			var first = g.snapshot()
			var counts = {}
			for roll_index in 60:
				if roll_index: check(g.reroll(),"reroll blocked")
				check(g.rerolls==roll_index and g.foes.size()==3 and g.offers.size()==3,"sample count")
				if stage==1: check(g.foes.any(func(n):return g.cards[n].groups["1"]=="增兵"),"opening guarantee")
				for n in g.offers + g.foes:
					var tag = g.cards[n].grade
					counts[tag] = counts.get(tag,0) + 1
				check(counts==g.roll_stats,"first deal and rerolls counted once")
				for i in 3:
					var foe = g.foes[i]
					var reward = g.offers[i]
					check(g.foes.count(foe)==1 and g.offers.count(reward)==1 and stage in g.cards[foe].stages,"stage or duplicate")
					for j in 3:
						check(g.can_claim(reward,g.foes[j])==(i==j),"column mismatch")
						if Draft.RANK[g.cards[reward].grade] > Draft.RANK[g.cards[g.offers[j]].grade]:
							check(Draft.RANK[g.cards[foe].risk]>=Draft.RANK[g.cards[g.foes[j]].risk],"inverted pair")
			var now = g.snapshot()
			for k in first:
				if k not in ["random_state","offers","foes","rerolls","roll_stats"]:
					check(now[k]==first[k],"reroll changed "+str(k))
			check(g.claim("放弃",g.foes[0]) and g.rerolls==0 and g.roll_stats.is_empty(),"advance and reset")
		g.enemies.clear()
		g.check_end()
		check(g.phase=="win" and not g.reroll() and not g.roll() and g.foes.is_empty(),"no ninth draft")
	g.start("将",2401,"升骑")
	check(not g.reroll(),"trial stays isolated")

func _initialize():
	distribution()
	constraints()
	sampling()
	g.dispose()
	print("Nine draft: ",checks," checks, ",failures," failures")
	quit(int(failures>0))
