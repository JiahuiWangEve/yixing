extends SceneTree
## Verify the board that previews and actual battles share. No campaign RNG
## or user saves are read. --stress increases random layout coverage.
const F = preload("res://nine_formation.gd")
const R = preload("res://rules.gd")
const PLAYER = Vector2i(4,9)
const MID = {
	"宫廷卫队":[1,1,6], "双士护驾":[2,1,3], "双象镇守":[1,2,3], "御林军":[2,2,3],
	"重甲亲卫":[1,1,3], "禁军":[2,1,3], "象阵":[1,2,3]
}
const LATE = {
	"车炮协同":"rc", "双炮压阵":"ccpp", "双车并进":"rr", "车马夹击":"rhh",
	"车马炮":"rhc", "重炮营":"cc", "重装战车":"rqq"
}
const EARLY = {"前锋营":"hpp", "游骑":"hh", "驿马":"h", "升骑":"q", "五卒连营":"ppppp",
	"骑兵":"hh", "增援":"pp", "急行营":"qqq", "铁骑":"h", "抢渡":""}
var checks = 0
var failures = 0
var count = 0

func expect(ok: bool, label: String):
	checks += 1
	if ok: return
	failures += 1
	if failures <= 12: push_error("nine-formation "+label)

func has_units(pieces: Array, source: String, kinds: String) -> bool:
	var found = []
	for p in pieces:
		if p.source == source: found.append(p.kind)
	for kind in kinds:
		if kind not in found: return false
		found.erase(kind)
	return found.is_empty()

func layout(edicts: Array, stage: int) -> Array:
	var pieces = F.new().build(stage,edicts)
	count += 1
	if pieces.is_empty():
		expect(false, "布阵失败 "+str(edicts))
		return pieces
	var occupied = {}
	var valid = true
	var rooks = 0
	var escorts = 0
	for p in pieces:
		if (p.source != "基础" and p.source not in edicts) or p.pos in occupied or not R.inside(p.pos) or p.pos.y > 4:
			valid = false
		occupied[p.pos] = true
		if p.kind in ["p","q"] and "抢渡" in edicts and p.pos.y != 4: valid = false
		if p.source == "战车护卫":
			if not pieces.any(func(r): return r.kind == "r" and r.pos.distance_squared_to(p.pos) == 1): valid = false
			escorts += 1
		if p.kind == "r":
			rooks += 1
			if p.pos.x == 4: valid = false
			if "战车护卫" in edicts and not pieces.any(func(s): return s.source == "战车护卫" and s.pos.distance_squared_to(p.pos) == 1):
				valid = false
		if p.kind == "c":
			if not pieces.any(func(s): return s.kind in ["p","q"] and s.pos.x == p.pos.x and s.pos.y > p.pos.y): valid = false
			if p.source in ["双炮压阵","炮营"] and not pieces.any(func(s): return s.source == p.source and s.kind == "p" and R.blockers(p.pos,s.pos,pieces)==0): valid = false
	if "战车护卫" in edicts and escorts != rooks: valid = false
	expect(valid and not R.threatened(PLAYER,pieces), "来源、占位、护卫、炮架或开局直将 "+str(edicts))
	return pieces

func corps_checks():
	var base = layout([],1)
	expect(has_units(base,"基础","ghhppp") and base.size()==6, "一将两马三卒")
	for i in 9: expect(F.new().build(i+1,[])==base, "基础阵无自动增援")
	expect(F.eligible(2,[],"精骑") and not F.eligible(2,[],"重装"),"基础兵种")
	var mixed = layout(["宫卫","重甲亲卫"],4)
	expect(has_units(mixed,"宫卫","a") and has_units(mixed,"重甲亲卫","ae"),"兼容旧士象卡不吞兵")
	expect(not F.eligible(4,["宫卫"],"双士护驾"),"九宫已满时不能承诺多一士")
	for early in EARLY:
		var pieces = layout([early],2)
		expect(has_units(pieces, early, EARLY[early]), "先锋兵种 "+early)
		if early in ["游骑","升骑","急行营"]:
			expect(pieces.all(func(e): return e.source!=early or e.pos.y==4), "河岸入场 "+early)
	for corps in MID:
		var pieces = layout([corps],4)
		var data = MID[corps]
		expect(has_units(pieces,corps,"a".repeat(data[0])+"e".repeat(data[1])), "士象数 "+corps)
		expect(F.opening_hp(4,[corps],pieces)==data[2], "将血 "+corps)
		expect(F.opening_hp(5,[corps,"铜墙铁壁"],pieces)==data[2]+2, "开局护甲加血 "+corps)
		for p in pieces:
			if p.source=="重甲亲卫": expect(p.base==(3 if p.kind=="a" else 5), "重甲亲卫单独增血")
		for arm in LATE:
			var group = [corps,arm]
			var board = layout(group,7)
			expect(has_units(board,arm,LATE[arm]),"主力兵种 "+arm)
			var king = board.filter(func(p): return p.kind=="g")[0]
			var guards = board.filter(func(p): return R.attacks(p,king.pos,board))
			expect(guards.size()>=2 and guards.any(func(e): return e.kind=="a"), "合法多重守卫 "+str(group))
			var horses = board.filter(func(p): return p.source=="基础" and p.kind=="h")
			expect(R.attacks(horses[0],horses[1].pos,board) and R.attacks(horses[1],horses[0].pos,board), "马腿受阻 "+str(group))
			if arm=="重炮营": expect(board.all(func(p): return p.kind!="c" or p.base==3), "重炮生命")
			if arm=="重装战车": expect(board.all(func(p): return p.kind!="r" or p.base==5), "重装战车生命")
			expect(F.eligible(8,group,"重装"),"车炮强化 "+arm)
			expect(F.eligible(8,group,"战车护卫")==("r" in LATE[arm]),"车护卫条件 "+arm)
			expect(F.eligible(8,group,"炮火掩护")==("c" in LATE[arm]),"炮强化条件 "+arm)
			if "r" in LATE[arm]: layout(group+["战车护卫"],8)
	var bonuses = ["宫廷卫队","忠烈","坚城","百战之师","铜墙铁壁","拱卫王城"]
	expect(F.opening_hp(9,bonuses,layout(bonuses,9))==20, "预告将血叠加")
	expect(not F.eligible(6,["五卒连营","游骑"],"抢渡"),"河岸马不能被覆盖")
	expect(not F.eligible(6,["抢渡","五卒连营"],"重装战车"),"河岸急行卒溢出")
	expect(not F.eligible(8,["抢渡","五卒连营","双车并进"],"战车护卫"),"河岸护卫卒溢出")
	for corps in MID:
		var line = ["五卒连营","抢渡",corps,"车炮协同"]
		expect(F.eligible(8,line,"战车护卫"),"河岸第九格可以放单车护卫")
		var pieces = layout(line+["战车护卫"],8)
		expect(pieces.filter(func(p): return p.kind=="p" and p.pos.y==4).size()==9,"开局九卒同岸")
		expect(not F.eligible(9,line+["战车护卫"],"重车"),"后续增车也要考虑护卫的河岸空间")

func mandatory_checks():
	# Every legal pair of early deployments must leave three or more distinct
	# choices at both mandatory recruitment milestones, even with a full bank.
	for first in EARLY:
		for second in EARLY:
			if first==second or not F.eligible(3,[first],second): continue
			var edicts = [first,second]
			var corps = MID.keys().filter(func(n): return F.eligible(4,edicts,n))
			expect(corps.size()>=3,"士象编制不足 "+str(edicts))
			for formation in corps:
				var chosen = edicts + [formation]
				var arms = LATE.keys().filter(func(n): return F.eligible(7,chosen,n))
				expect(arms.size()>=3,"主力编制不足 "+str(chosen))

func random_checks():
	var rng = RandomNumberGenerator.new()
	rng.seed = 840610
	var stress = "--stress" in OS.get_cmdline_user_args()
	var limits = {"增援":3, "宫卫":2, "象兵":2, "巡边车":2, "隔岸炮":2, "铁骑":2, "骑兵":2, "炮营":2, "重车":2}
	for i in (50000 if stress else 2000):
		var stage = rng.randi_range(1,9)
		var edicts = []
		for draw in 8:
			var name = F.ADD_UNITS[rng.randi_range(0,F.ADD_UNITS.size()-1)]
			if edicts.count(name)<limits.get(name,1) and F.eligible(stage,edicts,name): edicts.append(name)
		var pieces = layout(edicts,stage)
		expect(has_units(pieces,"基础","ghhppp"),"底阵不能被增兵覆盖")
		if F.guards(edicts).x>0 and pieces:
			expect(pieces.filter(func(p): return R.attacks(p,pieces[0].pos,pieces)).size()>=2, "守卫被阻断 "+str(edicts))

func _initialize():
	corps_checks()
	mandatory_checks()
	random_checks()
	print("Nine formation: ",count," positions, ",checks," checks, ",failures," failures")
	quit(int(failures > 0))
