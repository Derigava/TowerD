extends RefCounted
## Raised side views have a four-pose gallop. The fifth and sixth poses are
## head-on and rear views. The Heart has a full four-pose cycle for each view.
const Motion := preload("res://scripts/ui/fauna_motion.gd")
const ASH := preload("res://assets/sprites/enemies/brood-ash.png")
const THORN := preload("res://assets/sprites/enemies/brood-thorn.png")
const FROST := preload("res://assets/sprites/enemies/brood-frost.png")
const GALE := preload("res://assets/sprites/enemies/brood-gale.png")
const HEART := preload("res://assets/sprites/enemies/brood-heart.png")
const WARDENS := preload("res://scripts/m2/wardens.gd").NAMES

# Alpha bounds x, y, width, height and local horizontal centre of mass.
# Unlike equal-size tiles, these origins keep the body over its shadow when
# the legs extend and the tail curls. Width and height references are shared
# by the whole gallop so the sprite never changes scale between footfalls.
const ROWS := {
	"Великий шаман": [preload("res://assets/sprites/enemies/brood-shaman.png"), 440, 448, [
		[28,4,448,447,222], [552,4,437,447,217], [1064,4,436,447,217],
		[43,515,434,471,218], [578,515,388,481,191], [1092,515,361,481,179],
	]],
	"colossus": [preload("res://assets/sprites/enemies/brood-colossus.png"), 490, 330, [
		[4,60,504,350,253], [515,60,504,350,252], [1027,60,505,350,252],
		[4,574,504,350,252], [520,514,490,481,245], [1034,514,490,481,245],
	]],
	"normal": [ASH, 299, 187, [
		[10,100,319,144,167], [315,110,293,154,157], [622,97,245,163,124],
		[877,77,272,187,142], [1203,31,93,281,46], [1394,31,92,275,45],
	]],
	"healer": [ASH, 306, 253, [
		[15,370,321,217,176], [341,368,263,235,148], [622,365,242,232,134],
		[881,351,256,253,141], [1179,342,148,295,75], [1380,337,128,297,62],
	]],
	"merge": [ASH, 310, 209, [
		[10,721,323,166,172], [337,716,292,191,148], [626,709,256,195,125],
		[879,698,282,209,141], [1169,667,187,294,88], [1374,665,140,290,68],
	]],
	"split": [THORN, 293, 218, [
		[7,60,294,213,126], [300,75,278,218,127], [571,92,286,196,137],
		[855,76,270,214,126], [1159,33,148,307,80], [1346,43,184,297,91],
	]],
	"parasite": [THORN, 262, 168, [
		[13,437,276,161,129], [330,445,226,156,101], [603,436,218,155,94],
		[837,426,256,168,130], [1130,404,180,226,90], [1349,414,172,200,86],
	]],
	"incubator": [THORN, 286, 216, [
		[8,732,291,191,148], [319,735,255,190,123], [591,724,254,200,120],
		[854,714,259,217,125], [1138,694,170,292,81], [1345,700,177,287,87],
	]],
	"conductor": [FROST, 308, 188, [
		[15,115,336,162,170], [330,119,272,172,143], [620,103,253,177,132],
		[885,98,267,187,138], [1204,51,118,280,58], [1387,50,111,282,56],
	]],
	"agitator": [FROST, 306, 210, [
		[11,416,357,187,185], [365,426,238,188,125], [625,402,234,199,127],
		[884,404,256,210,135], [1180,370,165,278,80], [1371,370,145,274,72],
	]],
	WARDENS[10]: [FROST, 315, 214, [
		[14,746,354,181,178], [346,746,268,192,136], [623,726,252,203,126],
		[872,717,288,214,146], [1181,683,164,305,77], [1373,691,143,299,74],
	]],
	WARDENS[20]: [GALE, 305, 270, [
		[11,41,305,270,138], [319,119,273,204,134], [611,106,245,207,127],
		[864,80,244,241,130], [1136,62,188,265,90], [1356,64,168,262,83],
	]],
	WARDENS[30]: [GALE, 285, 187, [
		[10,442,303,154,161], [327,456,272,157,141], [623,446,235,165,117],
		[864,430,254,188,132], [1161,400,142,243,68], [1371,401,131,243,64],
	]],
	WARDENS[40]: [GALE, 291, 211, [
		[12,738,315,189,160], [343,757,253,180,118], [613,738,241,193,109],
		[858,726,265,211,129], [1136,707,188,255,91], [1359,708,157,249,78],
	]],
	WARDENS[50]: [HEART, 373, 262, [
		[9,8,373,257,196], [394,8,364,261,192], [777,8,365,262,192],
		[1161,8,365,261,196], [78,289,227,324,106], [463,289,226,308,108],
		[845,290,230,299,114], [1227,290,231,313,118], [76,629,230,382,112],
		[460,629,230,381,113], [844,629,231,380,113], [1229,628,230,368,110],
	]],
}

# Where neighbouring silhouettes interlock, sample the upper and lower
# portions independently. Each entry is [split Y, upper X limits, lower X limits].
# A third band isolates the hound’s curved tusk from the following tail.
# The keys are source X coordinates, grouped by sheet and row.
const CUTS := {
	"normal": {10:[178,9,312,9,330],315:[178,314,609,333,609]},
	"merge": {337:[805,336,630,336,623],626:[803,631,883,625,876],879:[800,884,1162,878,1162]},
	"split": {7:[190,6,297,6,302],300:[190,299,568,303,579],571:[190,570,852,581,858],855:[190,854,1126,859,1126]},
	"conductor": {15:[209,14,327,14,352],330:[209,329,603,354,603]},
	"agitator": {11:[534,10,362,10,369],365:[534,364,604,371,604]},
	WARDENS[10]: {14:[848,13,343,13,355,890,13,369],346:[848,345,615,357,615,890,371,615],623:[885,622,876,622,869],872:[885,878,1161,871,1161]}
}

static var _portraits := {}

static func portrait(kind: String) -> Texture2D:
	if not ROWS.has(kind):
		return null
	if not _portraits.has(kind):
		var row: Array = ROWS[kind]
		var pose: Array = row[3][4]
		var icon := AtlasTexture.new()
		icon.atlas = row[0]
		icon.region = Rect2(pose[0],pose[1],pose[2],pose[3]).grow(2)
		icon.filter_clip = true
		_portraits[kind] = icon
	return _portraits[kind]


static func draw(c: CanvasItem,key: String,body: Rect2,dir: String,time: float,tint: Color,
		actor := {},hit := 1.0,death := -1.0,reduced := false) -> bool:
	if not ROWS.has(key) or not body.has_area():
		return false
	var row: Array = ROWS[key]
	var sheet: Texture2D = row[0]
	var poses: Array = row[3]
	var gait: Vector3 = Motion.GAIT[key]
	var face: Vector2 = Motion.FACING.get(dir,Vector2.RIGHT)
	var phase := fposmod(time*gait.x/0.6,1.0)
	var h := body.size.y
	var movement := Vector3.ZERO
	var act_name := String(actor.get("act", ""))
	if not reduced and death < 0.0 and hit >= 0.18 and act_name == "" and not actor.has("warden") and dir != "n" and dir != "s" and time != 0.0:
		var side := -1.0 if dir == "w" else 1.0
		var walk := phase * TAU
		movement = Vector3(0.0, -gait.y * maxf(0.0, cos(walk - PI * 0.25)),
			0.022 * gait.z * sin(walk - PI * 0.25) * side)
	elif not reduced and (time!=0 or not actor.is_empty()) or death>=0:
		movement = Motion.pose(face,phase*TAU,gait,actor,hit,death)
	var step := floori(phase*4.0)
	var vertical := dir=="n" or dir=="s"
	var flip := dir=="w"
	var origin := Vector2(body.get_center().x,body.end.y)
	var scale := minf(body.size.x/float(row[1]),body.size.y/float(row[2]))
	if vertical:
		if poses.size()==12:
			var rear := dir=="n"
			step += 8 if rear else 4
			scale = body.size.y/(382.0 if rear else 324.0)
		else:
			step = 5 if dir=="n" else 4
			scale = body.size.y/float(poses[step][3])
			# Alternate the planted paw as the weight crosses centre.
			flip = phase>=0.5
	elif time==0:
		step = 1
	elif actor.get("act","")=="leap" and not reduced:
		step = 0 if Motion.gesture(actor)<0.71 else 1
	origin += Vector2(movement.x,movement.y)*h
	var pose: Array = poses[step]
	var frame := Rect2(pose[0],pose[1],pose[2],pose[3])
	var pivot := Vector2(frame.position.x+float(pose[4]),frame.end.y)
	var cut: Array = CUTS[key].get(pose[0],[]) if CUTS.has(key) else []
	var sink := h*0.87*smoothstep(0.10,0.45,death) if not reduced and death>=0 else 0.0
	# The visible region is clipped before the sprite is lowered, without
	# distorting the image or sampling adjacent silhouettes.
	var ground := pivot.y+1.0-sink/scale
	c.draw_set_transform(origin+Vector2(0,sink),movement.z,Vector2(-scale if flip else scale,scale))
	if cut.is_empty():
		frame = frame.grow(1)
		_stamp(c,sheet,frame,pivot,ground,tint)
	else:
		var top := Rect2(cut[1],frame.position.y-1,cut[2]-cut[1],cut[0]-frame.position.y+1)
		_stamp(c,sheet,top,pivot,ground,tint)
		var foot := Rect2(cut[3],cut[0],cut[4]-cut[3],frame.end.y-cut[0]+1)
		if cut.size()==8:
			var mid := Rect2(cut[3],cut[0],cut[4]-cut[3],cut[5]-cut[0])
			_stamp(c,sheet,mid,pivot,ground,tint)
			foot = Rect2(cut[6],cut[5],cut[7]-cut[6],frame.end.y-cut[5]+1)
		_stamp(c,sheet,foot,pivot,ground,tint)
	c.draw_set_transform(Vector2.ZERO)
	if actor.has("warden"):
		Motion.regalia(c,actor,origin,face,h,reduced)
	if not reduced and (hit<0.135 or death>=0 or actor.has("act")):
		Motion.traces(c,key,origin,face,h,actor,hit,death)
	return true


static func _stamp(c: CanvasItem,sheet: Texture2D,region: Rect2,pivot: Vector2,ground: float,tint: Color) -> void:
	region.size.y = minf(region.size.y,ground-region.position.y)
	if region.size.y>0:
		c.draw_texture_rect_region(sheet,Rect2(region.position-pivot,region.size),region,tint)

static func _batch_group(batches: Dictionary, sheet: Texture2D) -> Dictionary:
	var g: Variant = batches.get(sheet)
	if g == null:
		g = {"pts": PackedVector2Array(), "cols": PackedColorArray(),
			"uvs": PackedVector2Array(), "idx": PackedInt32Array(), "sheet": sheet}
		batches[sheet] = g
	return g

static func _append_region(batches: Dictionary, sheet: Texture2D, region: Rect2,
		pivot: Vector2, ground: float, tint: Color, base_origin: Vector2, rot: float,
		sx: float, sy: float) -> void:
	var size_y := minf(region.size.y, ground - region.position.y)
	if size_y <= 0.0:
		return
	var g := _batch_group(batches, sheet)
	var pts: PackedVector2Array = g["pts"]
	var cols: PackedColorArray = g["cols"]
	var uvs: PackedVector2Array = g["uvs"]
	var idx: PackedInt32Array = g["idx"]
	var lx0 := region.position.x - pivot.x
	var ly0 := region.position.y - pivot.y
	var lx1 := lx0 + region.size.x
	var ly1 := ly0 + size_y
	var c := cos(rot)
	var s := sin(rot)
	var base := pts.size()
	var xs := [lx0, lx1, lx1, lx0]
	var ys := [ly0, ly0, ly1, ly1]
	for i in 4:
		var lx: float = xs[i] * sx
		var ly: float = ys[i] * sy
		pts.append(base_origin + Vector2(c * lx - s * ly, s * lx + c * ly))
		cols.append(tint)
	var sz := sheet.get_size()
	uvs.append(region.position / sz)
	uvs.append(Vector2(region.end.x, region.position.y) / sz)
	uvs.append(region.end / sz)
	uvs.append(Vector2(region.position.x, region.end.y) / sz)
	idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	g["pts"] = pts
	g["cols"] = cols
	g["uvs"] = uvs
	g["idx"] = idx

## Append the creature's painted quads to per-sheet batches for one draw per sheet.
## Returns false when key/body unsupported (caller uses the legacy fallback).
static func batch_stamps(batches: Dictionary, extras: Array, key: String, body: Rect2,
		dir: String, time: float, tint: Color, actor: Dictionary, hit: float,
		death: float, reduced: bool) -> bool:
	if not ROWS.has(key) or not body.has_area():
		return false
	var row: Array = ROWS[key]
	var sheet: Texture2D = row[0]
	var poses: Array = row[3]
	var gait: Vector3 = Motion.GAIT[key]
	var face: Vector2 = Motion.FACING.get(dir, Vector2.RIGHT)
	var phase := fposmod(time * gait.x / 0.6, 1.0)
	var h := body.size.y
	var movement := Vector3.ZERO
	if not reduced and (time != 0 or not actor.is_empty() or death >= 0):
		movement = Motion.pose(face, phase * TAU, gait, actor, hit, death)
	var step := floori(phase * 4.0)
	var vertical := dir == "n" or dir == "s"
	var flip := dir == "w"
	var origin := Vector2(body.get_center().x, body.end.y)
	var scale := minf(body.size.x / float(row[1]), body.size.y / float(row[2]))
	if vertical:
		if poses.size() == 12:
			var rear := dir == "n"
			step += 8 if rear else 4
			scale = body.size.y / (382.0 if rear else 324.0)
		else:
			step = 5 if dir == "n" else 4
			scale = body.size.y / float(poses[step][3])
			flip = phase >= 0.5
	elif time == 0:
		step = 1
	elif actor.get("act", "") == "leap" and not reduced:
		step = 0 if Motion.gesture(actor) < 0.71 else 1
	var pose: Array = poses[step]
	var frame := Rect2(pose[0], pose[1], pose[2], pose[3])
	var pivot := Vector2(frame.position.x + float(pose[4]), frame.end.y)
	var cut: Array = CUTS[key].get(pose[0], []) if CUTS.has(key) else []
	var sink := h * 0.87 * smoothstep(0.10, 0.45, death) if not reduced and death >= 0 else 0.0
	var ground := pivot.y + 1.0 - sink / scale
	var base_origin := origin + Vector2(movement.x, movement.y) * h + Vector2(0, sink)
	var sx := -scale if flip else scale
	if cut.is_empty():
		frame = frame.grow(1)
		_append_region(batches, sheet, frame, pivot, ground, tint, base_origin, movement.z, sx, scale)
	else:
		var top := Rect2(cut[1], frame.position.y - 1, cut[2] - cut[1], cut[0] - frame.position.y + 1)
		_append_region(batches, sheet, top, pivot, ground, tint, base_origin, movement.z, sx, scale)
		var foot := Rect2(cut[3], cut[0], cut[4] - cut[3], frame.end.y - cut[0] + 1)
		if cut.size() == 8:
			var mid := Rect2(cut[3], cut[0], cut[4] - cut[3], cut[5] - cut[0])
			_append_region(batches, sheet, mid, pivot, ground, tint, base_origin, movement.z, sx, scale)
			foot = Rect2(cut[6], cut[5], cut[7] - cut[6], frame.end.y - cut[5] + 1)
		_append_region(batches, sheet, foot, pivot, ground, tint, base_origin, movement.z, sx, scale)
	if actor.has("warden") or (not reduced and (hit < 0.135 or death >= 0 or actor.has("act"))):
		extras.append([key, base_origin, face, h, actor, hit, death, reduced])
	return true

static func draw_extras(c: CanvasItem, key: String, origin: Vector2, face: Vector2,
		h: float, actor: Dictionary, hit: float, death: float, reduced: bool) -> void:
	if actor.has("warden"):
		Motion.regalia(c, actor, origin, face, h, reduced)
	if not reduced and (hit < 0.135 or death >= 0 or actor.has("act")):
		Motion.traces(c, key, origin, face, h, actor, hit, death)

static func flush_batches(c: CanvasItem, batches: Dictionary) -> void:
	var ci := c.get_canvas_item()
	for sheet in batches:
		var g: Dictionary = batches[sheet]
		var idx: PackedInt32Array = g["idx"]
		if idx.is_empty():
			continue
		RenderingServer.canvas_item_add_triangle_array(ci, idx, g["pts"], g["cols"], g["uvs"],
			PackedInt32Array(), PackedFloat32Array(), (sheet as Texture2D).get_rid())
