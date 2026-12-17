extends SceneTree
## godot --headless --path game --script ../tests/nine_demo_checks.gd
const Run = preload("res://nine_run.gd")
const Rules = preload("res://rules.gd")
const NORTH = Vector2i(4, 4)
const JUMP = Vector2i(6, 4)
const GENERAL = Vector2i(4, 0)
var g = Run.new()
var checks = 0
var failures = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("nine_demo [%s] %s" % [g.demo, label])

func begin(card: String) -> void:
	var role: String = g.cards[card].role
	if role == "通用": role = "炮车" if card == "转移" else "将"
	g.start(role, 198, card)

func play(card: String, picks: Array = []) -> void:
	var i = g.hand.find(card)
	check((i >= 0 or g.free_name() == card) and g.play(i, picks), "应能打出 " + card)

func combat(card: String) -> void:
	var free: bool = g.cards[card].id.begins_with("__free_")
	var index: int = -1 if free else g.hand.find(card)
	check(g.free_name() == card if free else index >= 0, "试演牌未就位")
	var picks = []
	for step in 2:
		if g.actions.legal(index, picks): break
		var targets = g.actions.targets(index, picks)
		if targets.is_empty(): break
		picks.append(targets[0])
	check(g.play(index, picks), "无法直接用选定战斗牌演示")

func all_demos() -> void:
	for name in g.cards:
		begin(name)
		var c: Dictionary = g.cards[name]
		check(g.phase == "battle" and g.history.is_empty() and g.notes.size() >= 2, "应直接进入试演，不能撤销到前置步骤")
		var used = [g.player]
		for e in g.enemies:
			check(e.pos not in used and Rules.inside(e.pos), "布阵冲突")
			used.append(e.pos)
		var collection = g.collection.duplicate()
		var actual = g.hand.filter(func(card): return card not in g.TEMP) + g.deck + g.discard
		collection.sort()
		actual.sort()
		check(collection == actual and g.hand.size() <= 6, "牌库与牌堆不符")
		var start: Dictionary = g.snapshot()
		match c.kind:
			"战斗牌": combat(name)
			"状态牌": check(g.passives == [name] and g.edicts.is_empty(), "状态牌未单独生效")
			"敌策":
				check(g.edicts == [name] and g.stage == 1, "试演应仅带所选敌策，不依赖关次")
				for e in g.enemies:
					if e.source == "试演预设":
						check("试演预置" in g.notes.back(), "试演应标出辅助棋子")
					else: check(e.source in ["基础", name], "不得添加其他来源的敌军")
				g.end_turn()
		g.restart()
		check(g.snapshot() == start and g.history.is_empty(), "重来没有复现试演开局")
	g.start("将", 198)
	check(g.demo.is_empty() and g.stage == 1 and g.energy == 3 and g.hand.is_empty() and g.edicts.is_empty() and g.passives.is_empty(), "正式出征不能保留试演状态")

func passives() -> void:
	begin("临阵不退")
	play("短剑", [NORTH])
	check(g.at(NORTH).is_empty(), "被将时首击应能斩两命卒")
	begin("乘隙")
	play("短剑", [NORTH])
	play("短剑", [NORTH])
	check(g.at(NORTH).is_empty(), "破甲后补刀斩卒")
	begin("力挽狂澜")
	play("短剑", [NORTH])
	check(g.lives == 3, "击杀后应回至三命")
	begin("断援")
	play("车行", [NORTH])
	check(g.energy == 6 and g.t.get("severed", false), "应能切断最后一条保护线")
	begin("替命金符")
	play("血锋", [NORTH])
	check(g.lives == 1 and g.b.get("saved", false), "自损触发替命")
	begin("燃志")
	play("割袍")
	check(g.energy == 9 and g.lives == 4, "卖血额外回气")
	begin("犒军")
	play("续命")
	check(g.hand.size() == 1 and g.lives == 5, "回复时抽牌")
	begin("长生玉玺")
	check(g.lives == 5 and g.max_lives == 7, "提高上限，原有生命不变")
	begin("行军虎符")
	play("帅步", [NORTH])
	play("车行", [Vector2i(6, 4)])
	play("马行", [Vector2i(7, 2)])
	check("将步" in g.hand, "累计位移给临时将步")

	begin("深入敌阵")
	play("马步", [JUMP])
	check(g.energy == 7, "落点周围两敌回气")
	begin("左右开弓")
	play("马步", [JUMP])
	check(g.hand.size() == 2, "双重马步威胁抽两张")
	for name in ["追风蹄铁", "踏阵长缨", "踏遍山河"]:
		begin(name)
		play("马步", [JUMP])
		play("马行", [Vector2i(4, 3)])
		if name == "追风蹄铁":
			check(g.energy == 6, "两次不同落点回气")
		elif name == "踏阵长缨":
			play("短剑", [Vector2i(4, 2)])
			check(g.at(Vector2i(4, 2)).is_empty(), "第二次位移后加伤")
		else:
			play("马行", [Vector2i(2, 4)])
			play("短剑", [Vector2i(2, 3)])
			check(g.at(Vector2i(2, 3)).is_empty(), "第三个不同落点后无视护甲")

	begin("抢占要津")
	play("行军", [Vector2i(6, 5)])
	play("炮击", [Vector2i(6, 1)])
	check(g.at(Vector2i(6, 1)).is_empty(), "移动后新炮线加伤")
	for name in ["借阵", "连环炮", "镇关炮印", "移形换位"]:
		begin(name)
		var victim := Vector2i(4, 2)
		play("炮击", [victim])
		check(g.at(victim).is_empty(), "应能击杀两命马")
		if name == "连环炮": check("炮击" in g.hand, "击杀返牌")
		if name == "镇关炮印": check(g.energy == 6, "首炮免费")
		if name == "移形换位": check(g.actions.cost(g.hand.find("转进")) == 1, "转进减费")

func units(kind: String) -> Array:
	return g.enemies.filter(func(e): return e.kind == kind)

func edicts() -> void:
	for name in ["固守九宫", "严阵以待", "层层设防", "相互照应", "结阵"]:
		begin(name)
		var guard := Vector2i(4, 1)
		check(g.fx.armor(g.at(guard)) == 2, "士应有两点护甲")
		for i in 3: play("短剑", [guard])
		check(g.at(guard).is_empty(), "第三击应击杀")
	begin("精骑")
	check(units("h")[0].hp == 4, "马有生命加成")
	begin("重装")
	check(units("c")[0].hp == 3, "炮有生命加成")
	begin("护驾")
	check(units("a")[0].hp == 4, "士有生命加成")
	for name in ["老卒", "骑兵增援"]:
		begin(name)
		check(units("p").size() == 3 and units("p").all(func(e): return e.pos.y == 4 and e.cd == 1), "普通卒在河边待命")
		g.end_turn()
		if name == "老卒": check(units("p").all(func(e): return e.hp == 3), "过河加命")
		else: check(units("h").size() == 5, "两匹基础马之外，三卒过河增援三马")
	for name in ["背城一战", "勤王"]:
		begin(name)
		play("投石", [GENERAL])
		play("投石", [GENERAL])
		if name == "勤王": check(g.army.spawns().size() == 2, "半血预告两马")
		else: check(units("p").all(func(e): return e.cd == 1), "半血卒提速")
	begin("孤城")
	play("投石", [GENERAL])
	play("横扫")
	check(g.at(GENERAL).hp == 3 and g.b.army.alone, "孤将回血")
	begin("接应")
	play("横扫")
	check(g.army.spawns().size() == 2, "横扫三卒触发接应")
	begin("随军医官")
	var ele = g.at(Vector2i(2, 0))
	play("短剑", [ele.pos])
	check(ele.hp < ele.max_hp, "象应能受伤")
	g.end_turn()
	check(ele.hp == ele.max_hp, "第五轮末医官治疗")
	for name in ["驿马", "援军将至"]:
		begin(name)
		g.end_turn()
		check(g.army.spawns().size() == (1 if name == "驿马" else 3), "提前一回合预告")
		g.end_turn()
		check(units("h").size() == 4, "按预告入场，基础两马和两匹援马")

func wave(name: String, kind: String, count: int) -> void:
	g.end_turn()
	var arrived = units(kind).filter(func(e): return e.source == name)
	check(arrived.size() == count, "本轮末援军应由所试敌策触发")

func new_edicts() -> void:
	begin("众星拱月")
	var king := Vector2i(5, 0)
	check(g.fx.armor(g.at(king)) == 2, "士马护将")
	for i in 3: play("短剑", [king])
	check(g.at(king).hp == 2, "前两次攻击被护将抵挡")
	begin("困兽")
	play("短剑", [Vector2i(4, 1)])
	check(g.at(king).hp == 3, "击杀护将士后敌将满血")
	for name in ["补防","禁军出动"]:
		begin(name)
		play("短剑", [Vector2i(4, 1)])
		wave(name, "h", 1 if name == "补防" else 2)
	begin("忠烈")
	check(units("a")[0].hp == 4 and units("g")[0].hp == 6, "士和将各加三命")
	begin("中军厚阵")
	check(units("e")[0].hp == 5 and units("h")[0].hp == 4, "马象各加二命")
	begin("战车护卫")
	var rook = units("r")[0]
	check(rook.hp == 3 and units("p").any(func(e): return e.source == "战车护卫" and (e.pos - rook.pos).length_squared() == 1), "重装护车和护卫卒")
	begin("铜墙铁壁")
	check(g.enemies.any(func(e): return e.get("bronze", false)), "试演需要合法的守卫对象")
	begin("轻骑渡河")
	g.end_turn()
	check(units("h").all(func(e): return e.cd == 1), "过河后马加速")
	begin("炮火掩护")
	g.end_turn()
	check(units("c")[0].cd == 1, "过河后炮加速")
	begin("升骑")
	wave("升骑", "h", 1)
	check(units("q").is_empty() and units("h").any(func(e):return e.pos.y == 4), "急行卒到底变马")
	begin("骑踏先锋")
	wave("骑踏先锋", "q", 1)
	for name in ["步骑协同","骑炮协同"]:
		begin(name)
		for i in 2: play("短剑", [NORTH])
		if name == "步骑协同": check(units("p").all(func(e): return e.cd == 1), "击杀马后卒加速")
		else: wave(name, "c", 1)
	begin("军令如山")
	play("投石", [GENERAL])
	check(g.enemies.all(func(e): return e.kind == "g" or e.cd == 1), "伤将后其他棋子加速")
	begin("殊死一搏")
	for i in 2: play("投石", [GENERAL])
	wave("殊死一搏", "c", 1)
	check(units("r").size() == 1, "半血车炮同场出现")
	begin("败军重整")
	play("横扫")
	wave("败军重整", "h", 1)
	begin("全军出击")
	g.end_turn()
	check(units("h")[0].period == 2 and units("p")[0].period == 1, "进入第三轮全军加速")
	begin("援兵不断")
	wave("援兵不断", "p", 1)

func _initialize() -> void:
	all_demos()
	passives()
	edicts()
	new_edicts()
	g.dispose()
	print("nine_demo: %d samples, %d checks, %d failures" % [g.cards.size(), checks, failures])
	quit(1 if failures else 0)
