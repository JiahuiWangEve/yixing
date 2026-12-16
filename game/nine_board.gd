extends RefCounted
# Nine-battle board. Every overlay reads the live position or a simulated result.
const R = preload("res://rules.gd")
const AREA = Rect2(347, 82, 586, 641)
const ORIGIN = Vector2(400, 131)
const STEP = 60.0
const GRID = Color("805d3a")
const IVORY = Color("fff7e4")
const TEAL = Color("126955")
const RED = Color("ae3c2c")
const GOLD = Color("b47a20")
const GLYPHS = {"g":"将", "r":"车", "c":"炮", "a":"士", "e":"象", "p":"卒", "q":"卒", "h":"马"}

static func point(cell: Vector2i) -> Vector2:
	return ORIGIN + Vector2(cell) * STEP

static func _ring(ui, at: Vector2, radius: float, color: Color, width: float):
	ui.draw_arc(at, radius, 0, TAU, 48, color, width, true)

static func _disc(ui, at: Vector2, radius: float, color: Color):
	ui.draw_circle(at, radius, color, true, -1, true)

static func _word(ui, s: String, p: Vector2, size: int, color: Color):
	ui.label(s, Rect2(p - Vector2(size, size), Vector2(size * 2, size * 2)), size, color)

static func _corners(ui, p: Vector2, radius: float, length: float, color: Color, width: float):
	for dir in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var corner: Vector2 = p + dir * radius
		ui.draw_polyline(PackedVector2Array([corner - Vector2(dir.x * length, 0), corner, corner - Vector2(0, dir.y * length)]), color, width, true)

static func _grid(ui):
	# Lacquer rim and a fine inlaid border. The extra space on all four sides
	# leaves room for edge pieces, including their status and preview markers.
	ui.draw_rect(AREA, Color("765439"))
	ui.draw_rect(AREA.grow(-2), Color("a87546"))
	ui.draw_rect(AREA.grow(-3), Color("eccd95"))
	ui.draw_rect(AREA.grow(-5), Color("f1dbb5"))
	ui.draw_rect(AREA.grow(-9), Color("a77945"), false, 1)
	for u in [-1, 1]:
		for v in [-1, 1]:
			var a := AREA.get_center() + Vector2(u, v) * (AREA.size / 2 - Vector2(9,9))
			var dx := Vector2(-u, 0)
			var dy := Vector2(0, -v)
			ui.draw_polyline(PackedVector2Array([a + dx*26, a + dx*26 + dy*6, a + dx*6 + dy*6, a + dx*6 + dy*26, a + dy*26]), GRID, 1.2, true)
			ui.draw_rect(Rect2(a + (dx+dy)*13 - Vector2(2,2), Vector2(4,4)), GOLD)
	for row in [0, 7]:
		var palace := point(Vector2i(3, row))
		ui.draw_rect(Rect2(palace, Vector2(120,120)), Color(RED if row == 0 else TEAL, 0.055))
		for side in [0, 1]:
			ui.draw_line(palace + Vector2(side * 120, 0), palace + Vector2((1 - side) * 120,120), Color(GRID,0.76), 1.15, true)
	# Only the outer files cross the river.
	var river := ORIGIN + Vector2(0, 4 * STEP)
	ui.draw_rect(Rect2(river, Vector2(STEP * 8, STEP)), Color("eddbb9"))
	for j in [-1, 1]:
		var center := river + Vector2(240,30)
		var motif := center + Vector2(j * 120, 0)
		for s in [-1, 1]:
			for i in 3:
				var start := motif + Vector2(s * (47 + i * 11), (i - 1) * 4)
				ui.draw_line(start, start + Vector2((24 if i == 1 else 13)*s, 0), Color(GRID,0.48), 1)
		ui.label("楚  河" if j < 0 else "汉  界", Rect2(motif - Vector2(46,20),Vector2(92,40)),22,Color("906a43"))
	for y in 10:
		ui.draw_line(point(Vector2i(0,y)),point(Vector2i(8,y)),GRID,1.65 if y in [0,9] else 1.0,true)
	for x in 9:
		for offset in [0,5]:
			ui.draw_line(point(Vector2i(x,offset)),point(Vector2i(x,offset+4)),GRID,1.0,true)
		_word(ui,str(x+1),point(Vector2i(x,0)) - Vector2(0,34),12,GRID)
		_word(ui,"九八七六五四三二一"[x],point(Vector2i(x,9)) + Vector2(0,34),13,GRID)
	for x in [0,8]:
		ui.draw_line(point(Vector2i(x,0)),point(Vector2i(x,9)),GRID,1.7,true)
	for row in [2,3,6,7]:
		for file in ([1,7] if row in [2,7] else [0,2,4,6,8]):
			var p := point(Vector2i(file,row))
			for sx in [-1,1]:
				if file + sx < 0 or file + sx > 8: continue
				for sy in [-1,1]:
					var c := p + Vector2(sx,sy)*4
					ui.draw_polyline(PackedVector2Array([c+Vector2(6*sx,0),c,c+Vector2(0,6*sy)]),GRID,1.15,true)

static func _arrow(ui, source: Vector2, target: Vector2, color: Color, end: float, dashed: bool):
	var dir := (target - source).normalized()
	var tip := target - dir * end
	var start := source + dir * 24
	if (tip-start).dot(dir)<5: return
	if dashed: ui.draw_dashed_line(start,tip,color,2,5)
	else: ui.draw_line(start,tip,color,2.6,true)
	ui.draw_colored_polygon(PackedVector2Array([tip+dir,tip-dir.rotated(0.53)*10,tip-dir.rotated(-0.53)*10]),color)

static func _connection(ui, src: Vector2, dst: Vector2, broken: bool):
	var normal := (dst-src).normalized()
	var a := src+normal*22
	var b := dst-normal*22
	ui.draw_line(a,b,IVORY,5,true)
	if broken:
		ui.draw_dashed_line(a,b,RED,2.5,5)
		# Offset the cross into the first gap. For a cannon the midpoint
		# may be occupied by the screen, hiding the cue behind a piece.
		var mid := dst-normal*30
		_disc(ui,mid,7,RED)
		for s in [-1,1]:
			var arm := Vector2(3.3,3.3*s)
			ui.draw_line(mid-arm,mid+arm,IVORY,1.8,true)
	else:
		_arrow(ui,src,dst,Color("ad700c"),24,false)

static func _plate(ui, p: Vector2, name: String, ally: bool, boss: bool):
	var ink := TEAL if ally else RED
	var fill := ink if ally else Color("fff6df")
	var edge := Color("114639") if ally else Color("a6683d")
	_disc(ui,p+Vector2(1,3),23.5,Color("4e2a193b"))
	_disc(ui,p+Vector2(0,2),22.5,edge)
	_disc(ui,p,22.5,Color("efba63") if boss else IVORY)
	_disc(ui,p,21,fill)
	_ring(ui,p,21.5,edge,1.0)
	_ring(ui,p,18.5,Color("f4d587") if ally else ink,1.6 if boss else 1.2)
	if boss: _ring(ui,p,16.5,Color("ce9246"),0.9)
	_word(ui,name,p-Vector2(0,0.6),26,IVORY if ally else ink)

static func _shield(ui, p: Vector2, value: int, loss: bool):
	var shape := PackedVector2Array([p+Vector2(-9,-8),p+Vector2(9,-8),p+Vector2(8,4),p+Vector2(0,11),p+Vector2(-8,4)])
	ui.draw_colored_polygon(shape,RED if loss else Color("96600b") if value > 0 else Color("8b806f"))
	shape.append(shape[0])
	ui.draw_polyline(shape,IVORY,1.5,true)
	_word(ui,str(value),p-Vector2(0,1),13,Color.WHITE)

static func _health(ui,p: Vector2,hp: int,cap: int,after: int,ally: bool):
	if cap <= 1 and after == hp: return
	var color := TEAL if ally else RED
	var top := p + Vector2(-18,21)
	ui.draw_rect(Rect2(top-Vector2(1,1),Vector2(38,6)),Color("fff3d7"))
	ui.draw_rect(Rect2(top,Vector2(36,4)),Color("b3987e"))
	if hp != after: ui.draw_rect(Rect2(top,Vector2(36.0*maxi(after,hp)/cap,4)),Color("f2b23f"))
	ui.draw_rect(Rect2(top,Vector2(36.0*mini(hp,after)/cap,4)),color)
	if cap <= 8:
		for n in range(1,cap):
			var mark := top+Vector2(36.0*n/cap,0)
			ui.draw_line(mark,mark+Vector2(0,4),IVORY,1.2)
	if cap > 8 or after != hp:
		var badge := p + Vector2(17,15)
		_disc(ui,badge,11,IVORY)
		_disc(ui,badge,9.8,color)
		_word(ui,str(after),badge,12,Color.WHITE)

static func _badge(ui, p: Vector2, glyph: String, color: Color):
	_disc(ui,p,8.3,IVORY)
	_disc(ui,p,7.5,color)
	_word(ui,glyph,p,11,Color.WHITE)

static func _enemy(ui,g,e: Dictionary,after: Dictionary,preview,highlight: bool):
	var p := point(e.pos)
	if e.kind == "stake":
		var wood := Rect2(p - Vector2(12,17),Vector2(24,34))
		ui.draw_rect(wood,Color("856042"))
		ui.draw_rect(wood.grow(-3),Color("b68a57"),false,1.5)
		_word(ui,"桩",p,16,IVORY)
		_disc(ui,p+Vector2(15,-15),8,GRID)
		_word(ui,str(e.get("ttl",3)),p+Vector2(15,-15),12,IVORY)
		return
	if highlight: _ring(ui,p,25.5,GOLD,3)
	_plate(ui,p,GLYPHS.get(e.kind,"卒"),false,e.kind=="g")
	var cd := p + Vector2(18,-18)
	_disc(ui,cd,10.5,IVORY)
	_disc(ui,cd,9,RED if e.cd<=1 else Color("514838"))
	_word(ui,str(e.cd),cd,13,Color.WHITE)
	var armor: int = g.fx.armor(e)
	var next: int = armor if preview == null else (0 if after.is_empty() else preview.fx.armor(after))
	if next > 0 or armor > 0 or not g.fx.guards(e).is_empty():
		_shield(ui,p+Vector2(-18,-18),next,next<armor)
	_health(ui,p,e.hp,after.get("max_hp",e.max_hp),after.get("hp",0),false)
	if after.is_empty():
		for sx in [-1,1]:
			var edge := Vector2(13,sx*13)
			ui.draw_line(p-edge,p+edge,IVORY,5,true)
			ui.draw_line(p-edge,p+edge,RED,3,true)
		return
	if e.kind == "q": _badge(ui,p+Vector2(23,-2),"急",Color("874f25"))
	if e.get("signal",false) and not e.get("crossed",false):
		_badge(ui,p+Vector2(23,-2),"旗",Color("884126"))
	var vulnerable: bool = after.get("vulnerable",false)
	if vulnerable: _badge(ui,p+Vector2(-20,14),"裂",Color("704462"))
	if not after.get("bleed",[]).is_empty():
		_badge(ui,p+Vector2(-21,-2 if vulnerable else 14),"血",RED)
	var state: Dictionary = g.t if preview == null else preview.t
	if e.uid in state.get("marks",[]) or e.uid in state.get("sights",[]):
		var bonus := p+Vector2(0,-21)
		_disc(ui,bonus,8,IVORY)
		_disc(ui,bonus,7,TEAL)
		for axis in [Vector2.RIGHT,Vector2.UP]:
			ui.draw_line(bonus-axis*4,bonus+axis*4,IVORY,2,true)

static func paint(ui,g,info: Dictionary):
	_grid(ui)
	var hover: Vector2i = info.get("hover",Vector2i(-1,-1))
	var targets: Array = info.get("targets",[])
	var picks: Array = info.get("picks",[])
	var preview = info.get("preview")
	var future = g if preview == null else preview
	var focus: Dictionary = g.at(hover)
	var selected: bool = info.get("selected",false)
	var moving: bool = info.get("moving",true)
	var show: bool = info.get("show_threats",false)
	var pulse := 0.5 + sin(float(info.get("clock",0.0))*4.0)*0.5
	var pieces := {}
	var next := {}
	var sources := {}
	for e in g.enemies: pieces[e.uid] = e
	for e in future.enemies: next[e.uid] = e
	# A warm dot identifies danger on the present board. Move previews also
	# compare the destination against the resolved, possibly altered, board.
	for y in 10:
		for x in 9:
			var cell := Vector2i(x,y)
			var p := point(cell)
			var target := targets.has(cell)
			var occupied: bool = not g.at(cell).is_empty()
			if cell == hover: _corners(ui,p,27,7,TEAL if target else GRID,2.2)
			if cell in picks: _ring(ui,p,26,GOLD,3)
			if occupied:
				if target:
					_ring(ui,p,26.5,IVORY,4)
					_ring(ui,p,26.5,RED,2.4)
					_corners(ui,p,27,8,RED,2.6)
				continue
			if cell == g.player: continue
			var danger := (show or target) and R.threatened(cell,g.enemies)
			if not focus.is_empty() and R.attacks(focus,cell,g.enemies): danger=true
			if preview != null and cell == future.player: danger=R.threatened(cell,future.enemies)
			if target and moving:
				var tint := RED if danger else TEAL
				_disc(ui,p,18,Color(IVORY,0.85))
				_disc(ui,p,16,Color(tint,0.2))
				_ring(ui,p,17,tint,3.2 if cell==hover else 2.1)
				_disc(ui,p,5,tint)
			elif target:
				_corners(ui,p,17,9,TEAL,3)
				_disc(ui,p,5,TEAL)
			elif danger:
				_disc(ui,p,10,Color(RED,0.16))
				_ring(ui,p,10,Color(RED,0.9),1.45)
	for cell in g.army.spawns():
		var pos := point(cell)
		_corners(ui,pos,24,9,GOLD,2.2)
		if g.at(cell).is_empty() and cell!=g.player:
			_disc(ui,pos,10,GRID)
			_word(ui,"援",pos,14,IVORY)
	var forecast: Dictionary = info.get("forecast",{})
	for e in g.enemies:
		if e.kind=="stake": continue
		if not selected and forecast.has(e.uid) and (e.pos == hover or (focus.is_empty() and e.cd<=1)):
			var dest: Vector2i = forecast[e.uid]
			if R.inside(dest) and dest!=e.pos:
				_arrow(ui,point(e.pos),point(dest),Color(RED,0.76 if e.pos==hover else 0.5),7,true)
		var after: Dictionary = next.get(e.uid,{})
		if not after.is_empty() and after.pos!=e.pos:
			_arrow(ui,point(e.pos),point(after.pos),RED,5,false)
		# Highlight the pieces guarding the inspected square. For simulated
		# actions show every severed link, even on a different file.
		if e.pos != hover and preview == null: continue
		var before: Array = g.fx.guards(e)
		var remaining: Array = [] if after.is_empty() else future.fx.guards(after)
		for uid in before:
			if not pieces.has(uid): continue
			var lost := not remaining.has(uid)
			if lost or e.pos==hover:
				_connection(ui,point(pieces[uid].pos),point(e.pos),lost)
				if not lost: sources[uid]=true
		if preview != null and not after.is_empty():
			for uid in remaining:
				if not before.has(uid) and next.has(uid):
					_connection(ui,point(next[uid].pos),point(after.pos),false)
					sources[uid]=true
	if future.player!=g.player:
		var via := point(g.player)
		if moving:
			for pick in picks:
				if pick is Vector2i and g.at(pick).is_empty() and pick!=future.player:
					_arrow(ui,via,point(pick),TEAL,15,false)
					via=point(pick)
		_arrow(ui,via,point(future.player),TEAL,15,false)
		_ring(ui,point(future.player),21,RED if R.threatened(future.player,future.enemies) else TEAL,2.5)
	for e in g.enemies:
		_enemy(ui,g,e,next.get(e.uid,{}),preview,sources.has(e.uid))
	if preview != null:
		for e in future.enemies:
			if e.kind == "stake" and not pieces.has(e.uid):
				_enemy(ui,future,e,e,null,false)
	var self_pos := point(g.player)
	var danger := R.threatened(g.player,g.enemies)
	if danger: _ring(ui,self_pos,26.5,Color(RED,0.68+pulse*0.32),3.0)
	_plate(ui,self_pos, "帅" if g.role=="将" else (g.mode if g.role=="炮车" else "马"),true,false)
	_health(ui,self_pos,g.lives,g.max_lives,future.lives,true)
	if g.shields>0: _shield(ui,self_pos+Vector2(-18,-18),g.shields,false)
