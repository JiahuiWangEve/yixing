extends "res://card_input.gd"
## Keep the original drag threshold, UID checks, pass zone and drag previews.
## The extra one-energy action discards without drawing.
var discarding = false
func cancel():
	discarding = false
	super.cancel()

func _candidate() -> int:
	if active: return -1 if free_move else game.hand_ids.find(uid)
	return -1 if game.free_selected else game.selected

func _available() -> bool:
	var index = _candidate()
	return game.pass_zone_visible() and index >= 0 and index < game.hand.size() and game.hand[index] not in game.g.TEMP

func press(position: Vector2, kind: String = "mouse") -> bool:
	if not active and _available() and game.discard_rect().has_point(position):
		# Reuse the pass gesture's press capture without triggering its release.
		if not super.press(game.pass_drop_rect().get_center(),kind): return false
		down = position
		pointer = position
		discarding = true
		return true
	return super.press(position,kind)

func release(position: Vector2, canceled: bool = false):
	var drop = active and game.discard_rect().has_point(position)
	if not discarding and (not drop or pass_pressed or (not dragging and down.distance_to(position) < DRAG_THRESHOLD)):
		super.release(position,canceled)
		return
	var index = _candidate()
	var valid = drop and _available() and not canceled and source_turn == game.turn and game.hand[index] == source_card
	if discarding: valid = valid and not pass_click_moved and down.distance_to(position) < DRAG_THRESHOLD
	else: valid = valid and (pass_armed or position.x - down.x >= 28)
	cancel()
	if valid: game.discard_hand(index)

func pass_zone_state() -> Dictionary:
	var state = super.pass_zone_state()
	state.title = "过牌"
	state.hint = "补抽1张" if state.enabled else "能量不足"
	state.replacement = ""
	return state

func draw_pass_zone():
	super.draw_pass_zone()
	if not _available(): return
	var area = game.discard_rect()
	var hot = active and area.has_point(pointer)
	game.panel(area, game.THEME.PAPER_SELECTED if hot else game.THEME.BUTTON,game.THEME.SAFE if hot else game.THEME.BORDER)
	var color = game.THEME.INK if game.energy > 0 else game.THEME.GRID
	game.text_at(area.position+Vector2(8,36),"弃置",22,color)
	game.text_at(area.position+Vector2(8,66),"1费",20,color)
	game.text_at(area.position+Vector2(8,100),"不补抽" if game.energy > 0 else "能量不足",14,color)
