extends RefCounted
const Palette = preload("res://palette.gd")
# Add future preferences here; home entry indices remain stable.
const SETTINGS_OPTIONS = [{"id": "sound", "label": "声音"}]
const LESSON_NAMES = ["移动与抽牌", "攻击与能量", "移动牌与留牌", "危险与行动顺序", "破将、奖励与换牌"]
var game
func _init(owner): game = owner
func entries() -> Array:
	match game.screen:
		"home": return ["开始游戏", "教程", "设置", "继续山河棋路存档", "调试模式：" + ("开" if game.settings.debug_mode else "关"), "演武场 · 自由配置"]
		"settings":
			var result = []
			for option in SETTINGS_OPTIONS:
				match option.id:
					"sound": result.append(option.label + "：" + ("关闭" if game.audio_system.muted else "开启"))
			result.append("返回首页");return result
		"skill_selection": return ["将 · 四向一步", "马 · 马步移动" if game.skill_system.is_unlocked("horse") else "马 · 通关后解锁", "炮车 · 行军与驻扎" if game.skill_system.is_unlocked("artillery") else "炮车 · 通关后解锁", "返回首页", "查看全部卡牌"]
		"debug_profile": return ["将 · 5命与恢复", "马 · 3命与机动", "炮车 · 3命与炮击", "返回首页"]
		"tutorial_menu":
			var result = ["继续上次小节：%d" % (game.tutorial_resume_lesson + 1)]
			for i in 5: result.append("%d · %s" % [i + 1, LESSON_NAMES[i]])
			result.append("返回首页");return result
		"debug_menu":
			var result = []
			for n in range(1, game.CAMPAIGN.LAST_STAGE + 1): result.append("第 %d 关 · 预选 %d 轮奖励" % [n, n - 1])
			result.append("返回首页");return result
		"tutorial_pause": return ["继续练习", "重玩本节", "跳过当前练习", "跳过本节", "教程目录", "返回首页"]
		"tutorial_complete": return ["下一节" if game.tutorial.lesson_index < 4 else "完成教程，返回首页", "重玩本节", "教程目录", "返回首页"]
	return []
func button_rect(i: int) -> Rect2:
	var count = entries().size()
	if game.compact_landscape:
		var col = i % 2; var row = i / 2
		return Rect2(70 + col * 430, 140 + row * 72, 390, 58)
	if game.mobile_layout:
		# Appending an independent home entry must not shift the familiar first five.
		var compact_menu = count > 5 and game.screen != "home"
		var top = 142 if compact_menu else maxf(150, game.ui_size.y * 0.25)
		var step = 56 if compact_menu else 74
		return Rect2(24, top + i * step, 432, 52 if compact_menu else 60)
	return Rect2(420, 180 + i * 72, 440, 58)
func nine_rect() -> Rect2:
	if game.mobile_layout:
		return Rect2(161, 20 if game.compact_landscape else 50, 295, 50)
	return Rect2(420, 117, 440, 51)

func click(pos: Vector2):
	if game.screen == "home" and nine_rect().has_point(pos):
		game.get_tree().change_scene_to_file("res://nine.tscn")
		return
	for i in entries().size():
		if button_rect(i).has_point(pos): activate(i);return
func activate(i: int):
	match game.screen:
		"home":
			match i:
				0: game.skill_system.show_selection()
				1: game.open_tutorial_menu()
				2: game.open_settings()
				3:
					if not game.route.resume(): game.notice = "此存档不可续用，请开始新征途。"
				4: game.settings.set_debug_mode(not game.settings.debug_mode);game.queue_redraw()
				5: game.training.open()
		"settings":
			if i == SETTINGS_OPTIONS.size(): game.show_home()
			elif i >= 0 and i < SETTINGS_OPTIONS.size():
				match SETTINGS_OPTIONS[i].id:
					"sound": game.audio_system.toggle_mute();game.queue_redraw()
		"skill_selection":
			match i:
				0: game.skill_system.choose("king")
				1: game.skill_system.choose("horse")
				2: game.skill_system.choose("artillery")
				3: game.show_home()
				4: game.card_picker.open_catalog()
		"debug_profile":
			if i < 3:
				game.player_skill = ["king", "horse", "artillery"][i]
				game.screen = "debug_menu"
			else: game.show_home()
		"tutorial_menu":
			if i == 0: game.start_tutorial(game.tutorial_resume_lesson)
			elif i <= 5: game.start_tutorial(i - 1)
			else: game.show_home()
		"debug_menu":
			if i < game.CAMPAIGN.LAST_STAGE: game.start_debug_stage(i + 1)
			else: game.show_home()
		"tutorial_pause":
			match i:
				0: game.screen = "game"
				1: game.screen = "game";game.tutorial.restart()
				2: game.screen = "game";game.tutorial.skip_step()
				3:
					if game.tutorial.lesson_index < 4: game.start_tutorial(game.tutorial.lesson_index + 1)
					else: game.show_home()
				4: game.open_tutorial_menu()
				5: game.show_home()
		"tutorial_complete":
			match i:
				0:
					if game.tutorial.lesson_index < 4: game.start_tutorial(game.tutorial.lesson_index + 1)
					else: game.show_home()
				1: game.screen = "game";game.tutorial.restart()
				2: game.open_tutorial_menu()
				3: game.show_home()
func profile_summaries() -> Array:
	return ["5/5命 · 凯旋：胜利回1命", "3/3命 · 马步与进退攻击 · 击杀切入", "3/3命 · 行军走 1–2 格 · 展开抽 3 张"]
func draw():
	game.draw_rect(Rect2(Vector2.ZERO, game.ui_size), game.THEME.BACKGROUND)
	var titles = {"nine_start":"九战 · 选择开局", "nine_replace":"开始新局", "home": "弈 行", "settings": "设置", "skill_selection": "选择开局", "debug_profile": "调试 · 选择开局", "tutorial_menu": "教程 · 选择小节", "debug_menu": "调试选关", "tutorial_pause": "教学菜单", "tutorial_complete": "本节完成"}
	var origin = (Vector2(24, 60) if game.compact_landscape else Vector2(24, 90)) if game.mobile_layout else Vector2(420, 100)
	game.text_at(origin, titles.get(game.screen, "弈 行"), 32, game.THEME.HEADING)
	if game.screen == "home":
		var nine = nine_rect()
		game.panel(nine, Palette.LEGAL, Palette.LEGAL)
		game.text_at(nine.position + Vector2(20, 33), "九战试玩 · 选将出征", 20, Palette.WHITE)
		if game.notice in ["暂无可继续的章节", "此存档不可续用，请开始新征途。"]: game.text_at(Vector2(24, game.ui_size.y - 48), game.notice, 16, game.THEME.HEADING)
	elif game.screen == "settings":
		game.text_at(origin + Vector2(0, 28), "点击切换声音开关", 16, game.THEME.LIGHT)
		if game.settings.save_error != OK: game.text_at(Vector2(24, game.ui_size.y - 48), "设置已生效，本地保存暂不可用", 16, game.THEME.HEADING)
	elif game.screen == "skill_selection":
		game.text_at(origin + Vector2(0, 28), "各有 4 张初始牌；移动抽牌，回合保留手牌", 16, game.THEME.LIGHT)
		game.text_at(origin + Vector2(0, 48), "消耗：每张每关使用一次，下关恢复", 16, game.THEME.LIGHT)
	elif game.screen == "debug_profile":
		game.text_at(origin + Vector2(0, 28), "调试可直接选择全部开局", 16, game.THEME.LIGHT)
	elif game.screen == "debug_menu":
		var profile_name = {"king": "将", "horse": "马", "artillery": "炮车"}.get(game.player_skill, "将")
		game.text_at(origin + Vector2(0, 30), profile_name + " · 先选专属奖励，再入关", 16, game.THEME.LIGHT)
	elif game.screen == "tutorial_menu": game.text_at(origin + Vector2(0, 28), "预设练习；仅教学限制非目标操作", 16, game.THEME.LIGHT)
	elif game.screen == "tutorial_complete":
		var summary = game.tutorial.hint()
		game.text_at(origin + Vector2(0, 30), summary.substr(0, 26), 16, game.THEME.LIGHT)
		if summary.length() > 26: game.text_at(origin + Vector2(0, 50), summary.substr(26), 16, game.THEME.LIGHT)
	for i in entries().size():
		var rect = button_rect(i)
		var locked = game.screen == "skill_selection" and i in [1, 2] and not game.skill_system.is_unlocked("horse" if i == 1 else "artillery")
		game.panel(rect, Palette.HAND if locked else Palette.SURFACE, Palette.ACCENT if i == 0 else Palette.BORDER)
		var profile_entry = game.screen in ["skill_selection", "debug_profile", "nine_start"] and i < 3
		game.text_at(rect.position + Vector2(20, 26 if profile_entry else 35), entries()[i], 20, Palette.INK_SECONDARY if locked else Palette.INK)
		if profile_entry:
			var summaries = profile_summaries()
			game.text_at(rect.position + Vector2(20, 47), summaries[i], 14, Palette.INK_SECONDARY if locked else Palette.LEGAL)
	if game.screen == "home":
		game.text_at(button_rect(5).position + Vector2(0, button_rect(5).size.y + 24), "征途调试关闭：悔棋3次；演武始终不限次", 14, game.THEME.LIGHT)
	if game.screen == "skill_selection":
		var bottom = button_rect(entries().size() - 1).end.y
		var footer = "解锁记录仅保存在当前浏览器；清除数据后会重置"
		if game.skill_system.horse_unlocked and game.skill_system.save_error != OK: footer = "马与炮车已解锁；本地保存暂不可用"
		game.text_at(Vector2(24 if game.mobile_layout else 420, bottom + 28), footer, 14, game.THEME.LIGHT)

	if game.screen in ["skill_selection", "debug_profile"]:
		var help_y = button_rect(entries().size() - 1).end.y + (52 if game.screen == "skill_selection" else 28)
		var help_x = 24 if game.mobile_layout else 420
		game.text_at(Vector2(help_x, help_y), "炮车：展开抽3张；攻击走1格，行军走1～2格", 14, game.THEME.LIGHT)
		game.text_at(Vector2(help_x, help_y + 22), "炮击须隔恰好一子；木桩也可被敌炮利用", 14, game.THEME.LIGHT)

	game.text_at(Vector2(game.ui_size.x - 112, game.ui_size.y - 16), "游戏 " + game.BUILD_VERSION, 12, Palette.INK_SECONDARY)
