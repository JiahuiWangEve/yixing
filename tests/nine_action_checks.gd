extends SceneTree
## godot --headless --path game --script ../tests/nine_action_checks.gd
const Run = preload("res://nine_run.gd")
const HOME = Vector2i(4, 5)
const N = HOME + Vector2i.UP
const S = HOME + Vector2i.DOWN
const E = HOME + Vector2i.RIGHT
const NE = N + Vector2i.RIGHT
const JUMP = Vector2i(6, 4)
var g = Run.new()
var played = {}
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("nine_actions: " + label)

func piece(p: Vector2i, hp: int = 6, kind: String = "a") -> Dictionary:
	var e := {"uid":g.next_uid, "kind":kind, "pos":p, "hp":hp, "max_hp":hp,
			"cd":99, "period":99, "stun":0}
	g.next_uid += 1
	g.enemies.append(e)
	return e

func fresh(role: String, cards: Array = []) -> void:
	g.start(role, 1314)
	g.player = HOME
	g.enemies = []
	piece(Vector2i(3, 0), 10, "g")
	g.hand = cards.duplicate()
	g.deck = ["短剑", "短剑", "短剑", "短剑", "短剑", "短剑"]
	g.discard = []
	g.energy = 10
	g.t = {}
	g.fx.start_turn()

# For every successful play also check that the UI could reach all its picks.
func play(picks: Array = [], index: int = 0) -> void:
	var card: String = g.free_name() if index == -1 else g.hand[index]
	var path := []
	for point in picks:
		check(point in g.actions.targets(index, path), card + " 可选 " + str(point))
		path.append(point)
	check(g.actions.legal(index, path), card + " 预判合法")
	if g.play(index, path):
		played[card] = true
	else:
		check(false, card + " 实际未能打出")

func basic_steps() -> void:
	fresh("将", ["马行", "车行", "将步"])
	play([N], -1)
	check(g.hand.size() == 3 and g.energy == 10 and not g.play(-1, [HOME]), "帅步不抽、不耗气，每回合限一次")
	play([Vector2i(6, 3)])
	play([Vector2i(6, 5)])
	play([E])
	check(g.moves == 4 and g.discard == ["马行", "车行"] and g.hand.is_empty(), "借子移动不抽牌，临时将步用后移除")

	fresh("马")
	play([JUMP], -1)
	check(g.hand == ["短剑"] and g.moves == 1, "马步抽一张")

	fresh("炮车", ["展开", "转进", "展开"])
	play([Vector2i(1, 5)], -1)
	check(g.hand.size() == 4 and g.moves == 1, "行军直行三格计一次")
	play()
	check(g.hand.size() == 6 and g.mode == "炮" and g.deck.size() == 2, "展开抽三张并转炮")
	check(g.actions.targets(-1).is_empty() and not g.play(1), "炮步和行军共享次数，禁止重复展开")
	check(not g.play(0, [Vector2i(3, 5)]), "炮转进只走一格")
	play([Vector2i(2, 5)])
	check(g.hand.size() == 5 and g.mode == "车" and g.energy == 7, "转进按原炮形态不抽，花两气")
	play()
	check(g.hand.size() == 4 and g.mode == "炮", "第二次展开不抽牌")

	fresh("炮车", ["转移", "转进"])
	play([N])
	play([Vector2i(6, 4)])
	check(g.discard == ["转进"] and g.hand.size() == 2 and not g.free_used, "车转进直行两格，转移和转进各抽一张")
	g.mode = "炮"
	play([Vector2i(6, 5)], -1)
	check(g.hand.size() == 2 and g.moves == 3, "炮步不抽")
	fresh("马", ["短剑", "短剑", "短剑", "短剑", "短剑", "短剑"])
	play([JUMP], -1)
	check(g.deck.size() == 6 and g.hand.size() == 6, "手满仍可走，不烧牌")

func common_cards() -> void:
	fresh("将", ["短剑", "长枪", "斜斩", "横扫", "夹攻", "投石"])
	var front := piece(N)
	var rear := piece(Vector2i(4, 3))
	var diagonal := piece(NE)
	check(not g.play(1, [rear.pos]) and not g.play(0, [NE]), "长枪不穿透，短剑不斜斩")
	play([N])
	play([N])
	play([NE])
	play()
	play([N])
	play([rear.pos])
	check(front.hp == 1 and rear.hp == 4 and diagonal.hp == 4, "近战、横扫、夹攻及隔子投石")

	fresh("将", ["解围", "临危"])
	var source := piece(N, 5, "p")
	var other := piece(E)
	check(not g.play(0, [E]), "解围只能命中当前威胁")
	play([N])
	play([E])
	check(source.hp == 3 and other.hp == 3, "被将时临危可以攻击其他敌子")

	fresh("将", ["借道"])
	piece(Vector2i(0, 4), 2, "r")
	piece(Vector2i(8, 4))
	play([NE])
	check(g.energy == 10, "借道切断守卫回气")

	fresh("马", ["钩爪"])
	var anchor := piece(JUMP, 1, "stake")
	check(not g.play(0, [JUMP]) and not g.play(0, [JUMP, HOME]), "钩爪须选有效落点")
	play([anchor.pos, NE])
	check(g.player == NE and g.hand.size() == 1 and g.energy == 9, "木桩可作锚点，二段确认只结算一次")

	fresh("将", ["调息", "短剑", "调息", "将步", "长枪"])
	check(g.actions.targets(0) == [1, 2, 4] and not g.play(0, [3]) and not g.play(0, [0]), "调息不得弃临时步或自身")
	play([4])
	play([0], 1)
	check(g.hand == ["将步"] and g.energy == 12 and g.discard.size() == 4, "调息可精确弃左右手牌，每次净回一气")

func king_cards() -> void:
	fresh("将", ["固守", "固守", "车行", "割袍", "续命", "吐纳"])
	play()
	check(g.shields == 3 and not g.play(-1, [E]) and not g.play(1, [E]), "固守阻止主动移动")
	g.shields = 1
	play()
	check(g.shields == 3 and not g.play(2), "固守刷新至三次，满命不可续命")
	play([], 1)
	check(g.shields == 3 and g.lives == 4 and g.energy == 10, "固守不抵消割袍")
	play([], 1)
	play([], 1)
	check(g.lives == 5 and g.b.tuna == 3 and g.discard.size() == 5, "续命、吐纳均进弃牌堆")

	fresh("将", ["血锋", "浴血破阵"])
	var a := piece(N)
	var b := piece(Vector2i(4, 2))
	var c := piece(NE)
	var d := piece(S)
	piece(Vector2i(4, 3), 1, "stake")
	play([Vector2i(4, 3)])
	play()
	check(g.lives == 3 and a.hp == 1 and b.hp == 4 and c.hp == 6 and d.hp == 3, "血锋贯穿木桩，浴血破阵只打正交两格")

	fresh("将", ["背水斩", "回天", "凯歌"])
	g.lives = 1
	var guard := piece(N, 5, "r")
	piece(Vector2i(1, 4))
	piece(E, 2, "p")
	play([N])
	play()
	check(g.lives == 3 and g.energy == 9, "背水斩一命增伤，回天按两道威胁返气")
	play([N])
	check(guard.hp == 0 and g.lives == 4, "凯歌击杀守卫回复一命")

	fresh("将", ["以身作饵", "短剑", "流血", "流血", "震退"])
	var pawn := piece(Vector2i(4, 3), 6, "p")
	play([N])
	check(g.actions.cost(0) == 0, "以身作饵从安全格进入威胁格")
	play([pawn.pos])
	check(g.actions.cost(0) == 1, "仅减下一张攻击费用")
	play([pawn.pos])
	play([pawn.pos])
	play([pawn.pos])
	check(pawn.hp == 4 and pawn.bleed == [2, 2] and pawn.pos == Vector2i(4, 2), "流血可叠加并跟随震退目标")

func horse_cards() -> void:
	fresh("马", ["破绊", "折返", "连袭"])
	var blocker := piece(E)
	check(not g.play(-1, [JUMP]) and g.actions.targets(1).is_empty(), "蹩马腿，未移动不能折返")
	play([JUMP])
	play([HOME])
	play([E])
	check(blocker.hp == 2 and g.moves == 2 and g.energy == 7 and g.hand.size() == 2, "破绊先伤，折返回气，连袭计两次移动")

	fresh("马", ["踏尘"])
	var near := piece(Vector2i(7, 4))
	var far := piece(Vector2i(2, 4))
	play([JUMP])
	play([near.pos])
	check(not near.vulnerable and near.hp == 4 and not far.get("vulnerable", false), "踏尘五格见方，易伤仅下一次生效")

	fresh("马", ["进击", "进击", "回马枪", "追斩"])
	piece(N, 2)
	piece(Vector2i(4, 3), 2)
	play([N])
	check(g.player == HOME and g.hand.size() == 3, "进击未击杀不进格、不抽")
	play([N])
	play([Vector2i(4, 3)])
	check(g.player == HOME and g.hand.size() == 3 and g.moves == 2, "进击击杀和回马枪各移一次、抽一次")
	piece(E, 1)
	play([E])
	check(g.player == HOME and g.hand.size() == 3, "追斩击杀抽一张但不移动")

	fresh("马", ["捉双", "马踏连营"])
	var a := piece(JUMP, 4)
	check(g.actions.targets(0).is_empty(), "少于两个目标不能捉双")
	var b := piece(Vector2i(2, 4))
	check(not g.play(0, [a.pos, a.pos]), "捉双不可重复")
	play([a.pos, b.pos])
	play([a.pos])
	check(b.hp == 4 and g.player == JUMP and g.moves == 1 and g.hand.size() == 1, "捉双不进格，马踏击杀后进格抽牌")

	fresh("马", ["千里行"])
	var end := Vector2i(7, 6)
	var victim := piece(Vector2i(8, 7))
	check(not g.play(0, [JUMP, HOME]) and g.player == HOME and g.energy == 10, "千里行不能回到原格，失败不扣费")
	play([JUMP, end])
	check(victim.hp == 4 and g.hand.size() == 2 and g.last_pos == JUMP and g.moves == 2, "千里行两次落点，终点群伤")

func artillery_cards() -> void:
	fresh("炮车", ["疾驰"])
	piece(Vector2i(7, 5))
	check(not g.play(0, [E]), "疾驰不得提前停下")
	play([Vector2i(6, 5)])
	check(g.hand.size() == 1 and not g.free_used, "疾驰至障碍前抽牌，不占免费步")

	fresh("炮车", ["架炮", "炮击", "装填", "借势", "炮击"])
	var victim := piece(Vector2i(4, 2), 4)
	play([N])
	play([victim.pos])
	check(g.at(N).kind == "stake" and victim.hp == 3 and g.energy == 7, "车形态炮击两气一伤")
	play()
	piece(Vector2i(6, 3), 3, "stake")
	var other := piece(Vector2i(6, 1), 5)
	check(not g.play(0, [Vector2i(6, 5), victim.pos]) and g.player == HOME, "借势须预选合法炮线")
	play([Vector2i(6, 5), other.pos])
	check(g.t.loaded and not g.b.get("deployed", false) and other.hp == 3 and g.hand.size() == 2, "借势先移动抽牌，保留装填和首次展开")
	play([other.pos])
	check(other.hp == 0 and g.energy == 3 and g.hand.size() == 2, "炮形态一气两伤，装填加一并击杀抽牌")

	fresh("炮车", ["展开", "回膛", "回膛"])
	check(not g.play(1), "弃牌无炮击不可回膛")
	g.discard = ["炮击", "炮击"]
	play()
	play()
	play()
	check(g.hand.count("炮击") == 2 and g.energy == 8, "两次回膛仅首次返气")

func boundaries() -> void:
	fresh("将", ["横扫", "浴血破阵", "割袍", "调息", "将步"])
	g.lives = 1
	check(not g.play(0) and not g.play(1) and not g.play(2), "没有目标不能群伤，最后一命不能割袍")
	g.energy = 0
	var before: Dictionary = g.snapshot()
	check(not g.play(3, [0]) and g.snapshot() == before, "调息仍须先付费，失败不改战局")
	play([E], 4)
	check(g.energy == 0 and not g.free_used, "零气可用临时步")

	fresh("将", ["血锋"])
	g.enemies[0].pos = N
	g.enemies[0].hp = 2
	g.lives = 1
	play([N])
	check(g.phase == "dead" and g.enemies.is_empty(), "自损与斩将同时发生先判落败")

	fresh("马", ["回马枪", "折返"])
	piece(N)
	piece(S)
	check(not g.play(0, [N]), "回马枪退路受阻不能使用")
	play([JUMP], -1)
	piece(HOME)
	check(g.actions.targets(1).is_empty() and not g.play(1, [HOME]), "折返起点被占不能回到原地")

	fresh("马", ["捉双"])
	piece(JUMP)
	var other := piece(Vector2i(2, 4))
	check(other.pos in g.actions.targets(0, [JUMP]), "两侧合法马步可以捉双")
	piece(E, 1, "stake")
	before = g.snapshot()
	check(g.actions.targets(0).is_empty() and not g.play(0, [JUMP, other.pos]) and g.snapshot() == before,
			"蹩腿后重新验证完整路径，不扣气不造成单侧伤害")

	fresh("炮车", ["展开", "架炮", "短剑", "短剑", "短剑", "短剑"])
	play()
	check(g.deck.size() == 5 and g.hand.size() == 6, "满手展开只抽使用展开腾出的一张")
	g.hand = ["借势", "疾驰", "展开"]
	check(g.actions.targets(0).is_empty() and g.actions.targets(1).is_empty() and not g.play(2),
			"炮形态禁止专用车牌")

func _initialize() -> void:
	basic_steps()
	common_cards()
	king_cards()
	horse_cards()
	artillery_cards()
	boundaries()
	for card in g.cards:
		if g.cards[card].kind == "战斗牌": check(played.has(card), "未覆盖 " + card)
	g.dispose()
	print("nine_actions: %s cards, %s checks, %s failures" % [played.size(), checks, failures])
	quit(1 if failures else 0)
