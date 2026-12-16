extends "res://card_description.gd"
## Each card supplies both faces of the original fan and picker. Their type,
## cost and full description come from the same reviewed design.
const TYPES = {"攻击":"攻","移动":"移","辅助":"术"}

func data(id: String, battle: bool = false) -> Array:
	var n = game.g.free_name() if id.begins_with("__free_") else id
	if not game.g.cards.has(n): return super.data(id,battle)
	var c: Dictionary = game.g.cards[n]
	var tag = TYPES.get(c.type,"术")
	var cost = c.cost
	if c.kind == "状态牌":
		tag = "常驻状态"
		cost = "常"
	elif c.kind == "敌策":
		tag = "敌策"
		cost = c.risk
	elif battle: cost = game.card_cost(n)
	var summary = c.effect
	if n == "炮击":
		summary = "隔一子命中首个敌子。车形态2费1伤，炮形态1费2伤。"
	var detail = summary
	if c.detail and c.detail != summary: detail += "\n" + c.detail
	if battle:
		if n == "连袭": summary += "\n当前基础伤害 %d" % (game.g.moves+1)
		if n == "炮击":
			summary = "正交隔一子，命中首敌。\n%s形态 · 基础伤害 %d" % [game.g.mode, 2 if game.g.mode=="炮" else 1]
			if game.g.t.get("loaded",false): summary += "\n已装填，伤害+1"
		# The fan has limited space. Preserve the complete effect there and
		# keep the longer rules in the shared catalog.
		if detail.length() > 68: detail = summary
	return [n,cost,summary,tag,detail]
