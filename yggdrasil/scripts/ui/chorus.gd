extends RefCounted

# The score is indexed by participant, not by tower type. Repeated launchers
# have their own entrances. Each string lists beats (0..4) for the helpers in
# recipe order. Transfer shape and the answering gesture belong to the group.
const Art := preload("res://scripts/ui/bond_art.gd")
const Fx := preload("res://scripts/ui/painted_fx.gd")
const Magic := preload("res://scripts/ui/invocation.gd")
const IMPACT := 0.32
enum {JOIN, ECHO, FORK, CLIMB, SINK, RELAY, CROSS, SURGE}
const SCORE := {
	"GIh":["20",FORK,Magic.SHARD],"GF":["1",SURGE,Magic.FLAME],
	"GC":["3",SINK,Magic.FEATHER],"Gp":["0",ECHO,Magic.SHARD],
	"YFI":["20",CROSS,Magic.BOLT],"YI":["2",FORK,Magic.ICE],"Yh":["0",SURGE,Magic.SPARK],
	"TCx":["30",RELAY,Magic.CLAW],"TDD":["01",CROSS,Magic.BRIAR],
	"TC":["2",SINK,Magic.CLAW],"TP":["3",CLIMB,Magic.ACID],
	"Ta":["0",SINK,Magic.GRIP],"TT":["1",CROSS,Magic.GRIP],
	"CTP":["03",RELAY,Magic.FEATHER],"CYx":["20",RELAY,Magic.BOLT],
	"CT":["0",ECHO,Magic.CLAW],"CP":["3",CLIMB,Magic.SMOKE],
	"Cx":["1",ECHO,Magic.FEATHER],"Cp":["2",ECHO,Magic.CLAW],
	"FIY":["03",RELAY,Magic.BOLT],"FPR":["02",CLIMB,Magic.ACID],
	"FI":["1",CROSS,Magic.EMBER],"FY":["2",SURGE,Magic.BOLT],
	"FD":["0",SINK,Magic.FLAME],"Fh":["1",ECHO,Magic.FLAME],
	"IFY":["30",CROSS,Magic.ICE],"IDa":["20",SINK,Magic.BRIAR],
	"IF":["3",FORK,Magic.SHARD],"IY":["1",JOIN,Magic.ICE],
	"IP":["0",CLIMB,Magic.ICE],"Ia":["2",SINK,Magic.ICE],
	"DSm":["30",CLIMB,Magic.GOLD],"DTI":["03",SINK,Magic.BRIAR],
	"DS":["2",SINK,Magic.LEAF],"DF":["1",SINK,Magic.EMBER],
	"DT":["3",CROSS,Magic.ROOT],"Dm":["0",CLIMB,Magic.LEAF],
	"SDP":["03",CLIMB,Magic.LEAF],"SYI":["31",FORK,Magic.ICE],
	"SD":["1",CLIMB,Magic.ROOT],"SF":["0",FORK,Magic.FLAME],
	"Sm":["3",ECHO,Magic.GOLD],"Sp":["1",ECHO,Magic.LEAF],
	"Pte":["20",RELAY,Magic.GOLD],"PFC":["02",CROSS,Magic.SMOKE],
	"PF":["1",SURGE,Magic.EMBER],"PI":["3",JOIN,Magic.SHARD],
	"Pe":["0",FORK,Magic.SMOKE],"Pt":["2",SINK,Magic.GOLD],
	"RBB":["00",CLIMB,Magic.SPARK],"RRYB":["024",SURGE,Magic.EMBER],
	"RBG":["31",CROSS,Magic.SMOKE],"RY":["0",CLIMB,Magic.BOLT],
	"RG":["1",FORK,Magic.SHARD],"GRRB":["220",FORK,Magic.EMBER],
	"GRB":["03",SURGE,Magic.SPARK],"YYYG":["330",SINK,Magic.CLAW],
	"YYBG":["013",ECHO,Magic.BOLT],"YRB":["30",CLIMB,Magic.BOLT],
	"BRRGB":["2204",RELAY,Magic.SHARD],"BRRB":["130",SINK,Magic.SPIKES],
	"BRRG":["022",FORK,Magic.SPARK],"BRR":["03",CLIMB,Magic.EMBER],
	"BBY":["30",CROSS,Magic.BOLT],"BRY":["03",SURGE,Magic.BOLT],
	"BRG":["20",FORK,Magic.SHARD],"BRB":["30",SINK,Magic.SPIKES],
	"BR":["0",CLIMB,Magic.EMBER],"BB":["2",SINK,Magic.SPIKES]
}

static func entry(score: Array,j: int) -> float:
	return int(score[0][j-1])*0.031

static func power(score: Array,j: int,t: float) -> float:
	if j==0:
		return smoothstep(0.06,IMPACT,t)*(1.0-smoothstep(0.43,0.99,t))
	var start := entry(score,j)
	return (0.35+0.65*smoothstep(start,start+0.08,t))*(1-smoothstep(0.20+start,0.58+start,t))

static func gesture(c: CanvasItem,letter: String,p: Vector2,u: float,v: float,clock: float) -> void:
	if v<0.03:
		return
	var at := p-Vector2(0,u*0.105)
	var flutter := sin(clock*10+p.x*0.03)
	var h := u*(0.21+0.17*v)
	match letter:
		"I","G","e":
			for side in [-1,1]:
				var a := Vector2(side*0.1,-0.055)*u*v
				Magic.paint(c,Magic.ICE if letter=="I" else Magic.SHARD,at+a,h,v*0.86,side*0.48,side<0)
		"F","P","t":
			Magic.paint(c,Magic.ELEMENT[letter],at-Vector2(0,h*0.3),h*(1.25+0.2*flutter),v,0.15*flutter)
		"Y","B","h":
			for i in 3:
				var a := Vector2.from_angle(-2.55+i*0.98+0.12*flutter)
				c.draw_line(at+a*h*0.64,at+a*h*lerpf(0.67,0.18,v),Color(Art.PALE,0.9*v),1.4,true)
		"T","C","x":
			for side in [-1,1]:
				Magic.paint(c,Magic.ELEMENT[letter],at+Vector2(side*u*0.16*(1-v),0),h,v*0.85,side*(1-v),side<0)
		_:
			for i in 2:
				var rise := fposmod(clock*1.48+i*0.5,1)
				Magic.paint(c,Magic.ELEMENT[letter],at+Vector2(0.09*flutter*(2*i-1),-rise*0.29)*u,h*0.71,v*sin(PI*rise),flutter*0.39,i==1)

static func draw(c,ev: Dictionary,board: Dictionary,clock: float,reduced: bool,quiet: bool) -> void:
	var t: float = ev.age
	var score: Array = SCORE[ev.code]
	var style: int = score[1]
	var u: float = c._cell
	var lead: Vector2i = ev.members[0]
	if not is_same(board.get(lead),ev.refs[lead]):
		return
	var b: Vector2 = c._cell_center(lead)+Fx.pivot(board[lead].id)*u
	var hue := Art.ink(board[lead].id)
	var fade := (1-smoothstep(0.46,0.95 if quiet else 1.26,t))*(0.62 if quiet else 0.88)
	for j in range(1,ev.members.size()):
		var cell: Vector2i = ev.members[j]
		if not is_same(board.get(cell),ev.refs[cell]):
			continue
		var id: String = board[cell].id
		var a: Vector2 = c._cell_center(cell)+Fx.pivot(id)*u
		var start := entry(score,j)
		var v := power(score,j,t)
		var prog := smoothstep(start,IMPACT,t)
		var ink := Art.ink(id)
		if reduced:
			Art.thread(c,a,b,id,u,fade*0.72,-1,0,false,1,hue)
			continue
		gesture(c,ev.code[j],a,u,v,clock)
		var last := b
		var route := prog
		if style==RELAY and int(score[0][j-1])==0:
			# A first voice passes its charge to the last voice. FIY: frost to
			# the coil, then the coil drives the already burning hearth.
			var k := 1
			for m in range(1,ev.members.size()):
				if entry(score,m)>entry(score,k):
					k = m
			if k!=j:
				var relay: Vector2i = ev.members[k]
				if is_same(board.get(relay),ev.refs[relay]):
					last = c._cell_center(relay)+Fx.pivot(board[relay].id)*u
					route = smoothstep(0,entry(score,k)+0.06,t)
		var reach := smoothstep(start-0.045,start+0.11,t)
		if ev.code=="FIY" and j==2:
			# The capacitor pulls from the frozen branch, then arcs to the fire.
			var draw := smoothstep(start,IMPACT,t)
			var arc := sin(draw*PI)
			if arc>0.01:
				Magic._bolt(c,a,a.lerp(b,draw),ink,t,arc*0.87)
		Art.thread(c,a,last,id,u,fade,route,clock,not quiet,reach,hue)
		if t<IMPACT and route>0 and route<1:
			var normal := (last-a).normalized().orthogonal()
			var bend := Vector2.UP*0.36 if style==CLIMB else Vector2.DOWN*0.15 if style==SINK else normal*0.08
			if style==CROSS or style==FORK:
				bend = normal*0.22
			var mid := a.lerp(last,route)
			for i in (2 if style in [CROSS,FORK] else 1):
				var p := mid+bend*u*sin(route*PI)*(1-i*2)
				Magic.paint(c,Magic.ELEMENT[ev.code[j]],p,u*0.23,sin(PI*route)*fade,a.angle_to_point(last)+PI*0.5,i==1)
			if style==SURGE:
				Magic._bolt(c,a,mid,ink,t,0.68)
		if t>IMPACT and t<0.94 and not quiet:
			var reply := smoothstep(IMPACT,0.89,t)
			var strength := sin(reply*PI)
			if style in [ECHO,FORK,SURGE]:
				var point := b.lerp(a,reply)
				Art.light(c,point,0.12*u,ink,strength)
				if style==ECHO:
					Magic.paint(c,score[2],point,0.21*u,strength)
			else:
				Art.light(c,a,u*0.25,ink,strength*0.55)
	if reduced:
		return
	var total := power(score,0,t)
	gesture(c,ev.code[0],b,u,total,clock)
	Art.light(c,b,u*0.33,hue,total*0.63)
	var release := smoothstep(IMPACT,0.8,t)
	var amount := sin(PI*release)
	if amount>0.01:
		var dir := b.direction_to(c._w2s(ev.to))
		var shift := (Vector2.UP if style==CLIMB else dir)*u*release*0.43
		Magic.paint(c,score[2],b+shift,u*(0.26+0.21*release),amount*0.83,dir.angle()+PI*0.5)
