extends RefCounted
## 单牌试演专用。预置对局的棋位、手牌和回合，不另写一套卡牌效果。
const ORIGIN = Vector2i(4, 5)
const JUMP = Vector2i(6, 4)

static func _deal(g, names: Array) -> void:
	for card in names:
		if card not in g.TEMP:
			if card in g.deck: g.deck.erase(card)
			else: g.collection.append(card)
		g.give(card)

# Player-card examples use small, readable positions. Units still come from
# the normal factory and have the same movement, defenses, AI and triggers.
static func _place(g, kind: String, x: int, y: int, hp: int = 0) -> void:
	var e = g.army._add(kind, Vector2i(x, y), hp)
	g.army.crossing(e)

static func _board(g, card: String) -> void:
	g.player = ORIGIN
	g.enemies.clear()
	_place(g, "g", 4, 0)
	match card:
		"夹攻", "血锋":
			_place(g, "p", 4, 4, 2)
			_place(g, "h", 4, 3)
		"横扫", "千里行":
			for x in [3, 4, 5]: _place(g, "p", x, 2 if card == "千里行" else 4)
		"固守", "回天", "浴血破阵":
			_place(g, "p", 4, 4)
			_place(g, "p", 3, 5)
			_place(g, "p", 5, 5)
		"乘隙":
			_place(g, "r", 1, 4)
			_place(g, "p", 4, 4, 2)
		"凯歌":
			_place(g, "r", 4, 4)
			_place(g, "p", 1, 4)
		"借道", "断援":
			_place(g, "r", 1, 4)
			_place(g, "p", 7, 4)
		"背水斩", "临危":
			_place(g, "p", 4, 4, 3)
		"临阵不退", "解围":
			_place(g, "p", 4, 4, 2)
		"震退", "流血":
			_place(g, "h", 4, 4)
		"短剑", "进击", "追斩", "回马枪", "破绊", "力挽狂澜":
			_place(g, "p", 4, 4)
		"斜斩": _place(g, "p", 5, 4)
		"钩爪": _place(g, "p", 6, 3)
		"捉双", "马踏连营":
			_place(g, "h", 6, 4)
			_place(g, "h", 2, 4)
		"连袭", "深入敌阵", "踏尘":
			_place(g, "p", 6, 3, 2)
			if card != "连袭": _place(g, "p", 7, 3)
		"左右开弓":
			_place(g, "p", 5, 2)
			_place(g, "p", 7, 2)
		"追风蹄铁", "踏阵长缨": _place(g, "p", 4, 2, 2)
		"踏遍山河":
			_place(g, "r", 0, 3)
			_place(g, "p", 2, 3, 3)
		"借势", "抢占要津":
			_place(g, "p", 6, 3)
			_place(g, "h", 6, 1)
		"架炮": _place(g, "h", 4, 2)
		"投石", "炮击", "借阵", "装填", "回膛", "移形换位", "镇关炮印", "连环炮":
			_place(g, "p", 4, 3)
			_place(g, "h", 4, 2, 3 if card == "回膛" else 2)
		_: _place(g, "p", 4, 3)

static func _player_card(g, card: String) -> String:
	_board(g, card)
	if card in ["回天", "背水斩", "替命金符", "力挽狂澜"]: g.lives = 1
	if card in ["凯歌", "犒军", "续命"]: g.lives = g.max_lives - 1
	if card in ["炮步", "转进", "移形换位", "镇关炮印", "连环炮"]: g.mode = "炮"
	g.fx.start_turn()
	if g.cards[card].kind == "战斗牌" and not g.cards[card].id.begins_with("__free_"):
		_deal(g, [card])
	match card:
		"固守": return "打出后结束回合，观察三次抵挡。"
		"流血": return "对马使用，连续结束两次回合。"
		"凯歌": return "击杀保护卒的车，观察回血。"
		"调息":
			_deal(g, ["短剑", "长枪"])
			return "选择另一张手牌，观察气数与弃牌堆。"
		"以身作饵":
			_deal(g, ["短剑"])
			return "向上一步进入被将格，再用短剑。"
		"临阵不退", "力挽狂澜":
			_deal(g, ["短剑"])
			return "用短剑攻击正上方的卒。"
		"乘隙":
			_deal(g, ["短剑", "短剑"])
			return "对受护卒连用两次短剑。"
		"断援":
			_deal(g, ["车行"])
			return "用车行向上一格，挡住车的保护线。"
		"借道": return "向左上或右上斜走，切断保护线。"
		"替命金符":
			_deal(g, ["血锋"])
			return "仅剩一命，向上打出血锋。"
		"燃志":
			_deal(g, ["割袍"])
			return "打出割袍，观察额外回气。"
		"犒军", "长生玉玺":
			_deal(g, ["续命"])
			return "打出续命，观察生命与手牌。"
		"行军虎符":
			_deal(g, ["车行", "马行"])
			return "连走帅步、车行、马行，查看临时将步。"
		"折返", "连袭":
			g.play(-1, [JUMP])
			return "已走一次马步，选中折返再点原格。" if card == "折返" else "已走一次马步，攻击正上方的卒。"
		"千里行": return "先右二上一，再左二上一，落到三卒下方。"
		"破绊": return "向上跳过紧邻的卒，对比普通马步。"
		"左右开弓", "深入敌阵": return "用马步右二上一，观察手牌与气数。"
		"踏尘":
			_deal(g, ["短剑"])
			return "右二上一，再用短剑攻击上方的卒。"
		"追风蹄铁", "踏阵长缨":
			_deal(g, ["马行", "短剑"])
			return "马步右二上一，马行左二上一。"
		"踏遍山河":
			_deal(g, ["马行", "马行", "短剑"])
			return "右二上一、左二上一、左二下一，再刺卒。"
		"借势": return "向右走两格，隔卒攻击后方的马。"
		"抢占要津":
			_deal(g, ["炮击"])
			return "行军向右两格，再隔卒炮击马。"
		"借阵", "连环炮", "镇关炮印":
			_deal(g, ["炮击"])
			return "用炮击隔卒打马，观察费用与手牌。"
		"移形换位":
			_deal(g, ["炮击", "转进"])
			return "先用炮击打马，再查看转进费用。"
		"装填", "架炮":
			_deal(g, ["炮击"])
			return "先装填再炮击，击杀马可抽牌。" if card == "装填" else "在马下方放木桩，再打出炮击。"
		"回膛":
			_deal(g, ["展开", "炮击"])
			g.play(g.hand.find("展开"))
			g.play(g.hand.find("炮击"), [Vector2i(4, 2)])
			return "已展开并炮击过一次，试试取回炮击。"
		"转进":
			_deal(g, ["转进"])
			return "连用两次转进，对比炮与车的移动抽牌。"
	return g.cards[card].effect

# Conditional edicts use small, labelled positions. A trial never adds another
# edict or bypasses its actual combat event to demonstrate a result.
static func _palace(g, card: String) -> String:
	g.enemies.clear()
	var corner = card in ["结阵","众星拱月","困兽","补防","禁军出动"]
	_place(g, "g", 5 if corner else 4, 0)
	_place(g, "a", 4, 1)
	if card in ["层层设防","相互照应","结阵"]: _place(g, "a", 3, 0)
	g.player = Vector2i(4, 2)
	if card in ["困兽","补防","禁军出动"]:
		_deal(g, ["短剑"])
		if card == "困兽":
			g.at(Vector2i(5, 0)).hp = 1
			return "试演预置残将，刺杀上方士看回血。"
		return "试演预置一士，刺杀后结束回合看援军。"
	_deal(g, ["短剑","短剑","短剑"])
	match card:
		"层层设防": return "试演预置双士，连刺上方士看双重守卫。"
		"相互照应": return "试演预置双士互保，连刺上方士看护甲。"
		"结阵": return "试演预置双士，中士护两子，刺士看护甲。"
		"众星拱月":
			_place(g, "h", 6, 2)
			g.player = Vector2i(5, 1)
			return "试演预置马士护将，连刺上方敌将。"
	return "试演预置一士，连刺上方士看护甲。"

static func _edict(g, card: String) -> String:
	match card:
		"严阵以待","层层设防","固守九宫","相互照应","结阵","众星拱月","困兽","补防","禁军出动":
			return _palace(g, card)
		"精骑": return "查看两匹基础马的生命上限。"
		"战车护卫":
			# Demonstrate the real flank placement with a single sample rook.
			var formation = g.army.Formation.new()
			formation.build(g.stage, g.edicts)
			formation._flank("r", true, "试演预设", true)
			for unit in formation.pieces:
				if unit.source != "基础":
					g.army._add(unit.kind,unit.pos,unit.base,unit.source)
			return "试演预置一车，查看车的生命与邻卒。"
		"重装":
			_place(g, "c", 2, 2)
			return "试演预置一炮。重装使其从1命变为3命。"
		"护驾","忠烈":
			_place(g, "a", 4, 1)
			return "试演预置一士，查看士和将的生命上限。"
		"中军厚阵":
			_place(g, "e", 2, 0)
			return "试演预置一象，查看马和象的生命上限。"
		"骑兵增援","老卒","轻骑渡河","炮火掩护":
			for e in g.enemies:
				if e.kind == "p":
					e.pos.y = 4
					e.cd = 1
			if card == "炮火掩护":
				_place(g, "c", 2, 2)
				return "试演预置一炮，结束回合看卒过河催炮。"
			return "三卒已到河边，结束回合看过河效果。"
		"升骑":
			g.player = Vector2i(6, 9)
			for e in g.enemies:
				if e.kind == "q":
					e.pos = Vector2i(4, 8)
					g.army.crossing(e)
			return "急行卒距底线一步，结束回合看升骑。"
		"骑踏先锋":
			for e in g.enemies:
				if e.kind != "h": continue
				e.pos = Vector2i(4, 4)
				e.cd = 1
				break
			return "河岸马即将过河，结束回合看增援。"
		"步骑协同","骑炮协同":
			g.player = ORIGIN
			g.at(Vector2i(4, 3)).pos = Vector2i(0, 3)
			for e in g.enemies:
				if e.kind != "h": continue
				e.pos = Vector2i(4, 4)
				break
			_deal(g, ["短剑","短剑"])
			return "连刺两次击杀上方马，查看卒的倒计时。" if card == "步骑协同" else "连刺两次击杀上方马，结束回合看援炮。"
		"背城一战","勤王","殊死一搏":
			_deal(g, ["投石","投石"])
			return "隔卒连续投石两次，让敌将降至半血以下。"
		"军令如山":
			_deal(g, ["投石"])
			return "隔卒投石伤将，观察全军倒计时。"
		"接应","孤城","败军重整":
			# The normal cavalry would still protect two pawns or keep 孤城
			# from triggering. Show this late position after both horses fell.
			g.enemies = g.enemies.filter(func(e): return e.kind != "h")
			g.player = Vector2i(4, 4)
			g.at(Vector2i(2, 3)).pos = Vector2i(3, 3)
			g.at(Vector2i(6, 3)).pos = Vector2i(5, 3)
			if card == "孤城": _deal(g, ["投石"])
			_deal(g, ["横扫"])
			return "先投石伤将，再横扫三卒。" if card == "孤城" else "横扫三卒，观察援军落点。"
		"随军医官":
			g.enemies.clear()
			_place(g, "g", 4, 0)
			_place(g, "e", 2, 0)
			g.turn = 5
			g.player = Vector2i(2, 1)
			_deal(g, ["短剑"])
			return "试演预置一象。用短剑伤象，结束第5回合。"
		"驿马","援军将至":
			g.turn = 3 if card == "驿马" else 5
			return "结束回合查看落点预告，再结束一次看增援。"
		"全军出击":
			g.turn = 2
			return "进入第3轮，查看马卒移动间隔。"
		"援兵不断":
			g.end_turn()
			return "结束第2、4、6轮，观察三批援军。"
		"后军": return "结束第1回合，观察马和急行卒入场。"
	return g.cards[card].effect

static func prepare(g) -> void:
	var card: String = g.demo
	if card.is_empty(): return
	g.energy = 6
	var hint: String
	if g.cards[card].kind == "敌策":
		hint = _edict(g, card)
		g.fx.start_turn()
	else:
		g.notes.clear() # The custom board replaces the ordinary stage formation.
		hint = _player_card(g, card)
	g.history.clear()
	g.log_line("试演「%s」" % card)
	g.log_line(hint)
