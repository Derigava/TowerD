extends RefCounted
const Sheet := preload("res://assets/animation/spells.png")
const Combos := preload("res://scripts/m2/combos.gd")
const MARK := {"share":4,"hex":5,"execute":14,"bind":6,"pull":4,"rewind":9,"storm":2,"haste":9,"shatter":1,"venom":8,"sprout":7,"harvest":15,"gold":12,"flash":3,"blast":10,"fire":0,"gas":8,"stun":2,"rays":3,"beam":12,"void":13,"wave":14,"prism":3,"mine":10,"trap":6,"cluster":11}
const ELEMENT := {"B":10,"R":11,"G":3,"Y":2,"T":4,"C":5,"F":0,"I":1,"D":6,"S":7,"P":8,"a":9,"h":12,"p":13,"x":4,"m":15,"t":8,"e":14}
static var _frames := {}
static var _sheet: Image

static func texture(i: int) -> Texture2D:
	if not _frames.has(i):
		if not _sheet:
			_sheet = Sheet.get_image()
		var w := _sheet.get_width()/4.0
		var img := _sheet.get_region(Rect2i(roundi((i%4)*w),roundi(floori(i/4.0)*w),floori(w),floori(w)))
		# Feather the edges between neighbouring cells of the transparent atlas.
		for y in img.get_height():
			for x in img.get_width():
				var d := Vector2(x,y).distance_to(Vector2.ONE*w*0.5)/w
				if d>0.41:
					var c := img.get_pixel(x,y)
					c.a *= 1.0-smoothstep(0.41,0.496,d)
					img.set_pixel(x,y,c)
		img.generate_mipmaps()
		_frames[i] = ImageTexture.create_from_image(img)
	return _frames[i]

static func stamp(c: CanvasItem,i: int,p: Vector2,r: float,rotation: float,alpha: float,aspect := 1.0) -> void:
	if r<1 or alpha<=0:
		return
	var pose := Transform2D(rotation,p)
	pose.x.y *= aspect
	pose.y.y *= aspect
	c.draw_set_transform_matrix(pose)
	c.draw_texture_rect(texture(i),Rect2(-Vector2.ONE*r,Vector2.ONE*r*2),false,Color(1,1,1,alpha))
	c.draw_set_transform(Vector2.ZERO)

