extends "res://attack_targeting.gd"
## The original targeting system handles directional attacks, upward auto-aim,
## and victim highlights. Supply geometry only for new attack types.
func is_attack(id: String) -> bool:
	return game.g.cards.get(id,{}).get("type","") == "攻击"

func _in_range(id: String, cell: Vector2i) -> bool:
	var cards = game.g.cards
	if id == cards["临危"].id: id = "spear"
	elif id == cards["凯歌"].id or id == cards["夹攻"].id: id = "sword"
	elif id == cards["捉双"].id: id = "knight_assault"
	elif id == cards["解围"].id: return cell in game.nine_targets(game.hand.find("解围"))
	return super._in_range(id,cell)
