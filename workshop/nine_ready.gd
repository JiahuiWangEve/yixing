extends Node

# The workshop waits for this disposable project's first playable frame.
func _ready():
	await get_tree().process_frame
	var scene = get_tree().current_scene
	var error = ""
	if (
		not scene or scene.scene_file_path != "res://nine.tscn"
		or not scene.get_script() or not scene.get_script().can_instantiate()
	):
		error = "九战界面加载失败，请检查工坊启动窗口中的引擎日志。"
	else:
		for arg in OS.get_cmdline_user_args():
			if not arg.begins_with("--nine-card="):
				continue
			var run = scene.get("g")
			if (
				not run or run.phase != "battle"
				or run.cards.get(run.demo, {}).get("id") != arg.trim_prefix("--nine-card=")
			):
				error = "未能进入指定试牌局，请检查本地九战版本。"
	var file = FileAccess.open("res://nine_ready.tmp", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"error": error}))
		file.close()
		DirAccess.rename_absolute("res://nine_ready.tmp", "res://preview-ready.json")
	queue_free()
