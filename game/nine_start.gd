extends "res://frontend.gd"
## Same menus as the expedition. The trial opens all roles without touching unlocks.

func entries() -> Array:
	if game.screen == "nine_replace": return ["保留存档，返回", "开始新局 · " + game.g.role]
	return ["将 · 四向一步", "马 · 马步移动", "炮车 · 车炮转换",
		"继续九战" + (" · " + game.save_info if game.save_info else " · 暂无存档"),
		"查看全部卡牌 · 试牌", "返回首页"]

func profile_summaries() -> Array:
	return ["5命 · 移动不抽牌，回合末抽2张", "3命 · 每次主动移动抽1张，回合末不抽",
		"3命 · 车走1–3格抽1张，炮走1格，两形态回合末抽1张"]

func activate(i: int):
	if game.screen == "nine_replace":
		if i == 0: game.screen = "nine_start"
		else: game.start_nine()
		return
	match i:
		0,1,2:
			game.g.role = game.g.ROLES[i]
			if game.save_info.is_empty(): game.start_nine()
			else: game.screen = "nine_replace"
		3: game.continue_nine()
		4: game.open_catalog()
		5: game.get_tree().change_scene_to_file("res://main.tscn")

func draw():
	super.draw()
	var x = 24 if game.mobile_layout else 420
	var top = button_rect(0).position.y - 18
	if game.screen == "nine_replace":
		game.text_at(Vector2(x,top), "新局将替换九战存档　" + game.save_info,16,game.THEME.LIGHT)
		return
	var info = "每战零手牌开局，空格结束回合，手牌满6张停抽。"
	game.text_at(Vector2(x,top), info, 15, game.THEME.LIGHT)
	var bottom = button_rect(5).end.y + 16
	var width = 860 if game.compact_landscape else (432 if game.mobile_layout else 460)
	var tips = "每战从一将三卒起步。第3、6、9战为首领战。\n战后选一组牌，我方得牌，敌方获得绑定的敌策。\n也可回血、删牌或跳过，再任选一条敌策。"
	game.wrapped_text(tips,Rect2(x,bottom,width,90),16,game.THEME.LIGHT)
