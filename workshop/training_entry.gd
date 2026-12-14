extends SceneTree

func _initialize():
    call_deferred("_open_editor")

func _open_editor():
    var spec = JSON.parse_string(FileAccess.get_file_as_string("res://workshop.json"))
    var game = load("res://main.tscn").instantiate()
    var fallback = SystemFont.new()
    fallback.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC"])
    game.FONT.fallbacks = [fallback]
    root.add_child(game)
    current_scene = game
    var editor = game.training
    editor.open()
    editor.choose_role(spec.role)
    editor.state.energy = int(spec.energy)
    editor.state.lives = int(spec.lives)
    editor.state.hand = spec.hand
    editor.state.deck = spec.deck
    editor.state.player = Vector2i(4, 6)
    if spec.stationary_guard and "guard" in spec.hand and spec.rules.is_empty():
        # Three simultaneous threats let the reviewer verify all three charges in one turn.
        editor.state.enemies.append(editor.make_piece(8, Vector2i(4, 5), 2))
        editor.state.enemies.append(editor.make_piece(8, Vector2i(3, 6), 3))
        editor.state.enemies.append(editor.make_piece(8, Vector2i(5, 6), 4))
    elif spec.rules.is_empty():
        editor.state.enemies.append(editor.make_piece(8, Vector2i(4, 5), 2))
        editor.state.enemies.append(editor.make_piece(8, Vector2i(3, 5), 3))
    else:
        # A first crossing and an initial crossing can be checked in one battle.
        var reinforcements = "c_bb4f35688666" in spec.rules
        editor.state.enemies.append(editor.make_piece(8, Vector2i(2, 5 if reinforcements else 3), 2))
        editor.state.enemies.append(editor.make_piece(8, Vector2i(6, 4 if reinforcements else 3), 3))
        if "enemy_011" in spec.rules:
            editor.state.enemies.append(editor.make_piece(1, Vector2i(5, 0), 4))
            editor.state.enemies.append(editor.make_piece(2, Vector2i(6, 0), 5))
    editor.tab = 2
    editor.changed()
    var error = editor.validate_preset(editor.state)
    if error.is_empty() and "--smoke-test" in OS.get_cmdline_user_args():
        if not editor.play() or game.hand != spec.hand or game.energy != int(spec.energy):
            error = "workshop preset failed"
        else:
            editor.return_to_editor()
    var reply = {"error": error, "hand": editor.state.hand, "screen": game.screen, "costs": {}}
    if error.is_empty():
        for id in spec.hand:
            reply.costs[id] = game.CARDS[id][1]
    var out = FileAccess.open("res://preview-ready.tmp", FileAccess.WRITE)
    out.store_string(JSON.stringify(reply))
    out.close()
    DirAccess.rename_absolute("res://preview-ready.tmp", "res://preview-ready.json")
    if not error.is_empty() or "--smoke-test" in OS.get_cmdline_user_args():
        quit(0 if error.is_empty() else 1)
