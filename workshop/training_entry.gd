extends SceneTree

func _initialize():
    call_deferred("_open_editor")

func _open_editor():
    var spec = JSON.parse_string(FileAccess.get_file_as_string("res://workshop.json"))
    var game = load("res://main.tscn").instantiate()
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
    editor.state.enemies.append(editor.make_piece(8, Vector2i(4, 5), 2))
    editor.state.enemies.append(editor.make_piece(8, Vector2i(3, 5), 3))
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
