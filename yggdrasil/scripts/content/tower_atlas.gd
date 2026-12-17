extends RefCounted

const SHEET := preload("res://assets/sprites/assemblies.png")
const SUPPORT := preload("res://assets/sprites/artifacts.png")
const FOUNDATIONS := preload("res://assets/sprites/foundations.png")
# Transparent gutters measured on the painted sheet. The two stems at either
# edge of a foundation must not bleed into its neighbour when zoomed out.
const PLINTH := {
	"turret":Rect2i(12,35,317,218), "laser":Rect2i(333,40,318,215), "rocket":Rect2i(654,40,317,211),
	"tentacles":Rect2i(976,40,312,211), "curse":Rect2i(1293,40,326,215), "link":Rect2i(1621,40,318,212),
	"fire":Rect2i(7,295,323,215), "cold":Rect2i(333,295,318,219), "electric":Rect2i(652,295,322,215),
	"slow":Rect2i(975,295,316,214), "haste":Rect2i(1295,295,319,214), "portal":Rect2i(1618,295,322,216),
	"roots":Rect2i(8,556,323,215), "seeds":Rect2i(332,557,321,213), "collector":Rect2i(654,557,319,216),
	"poison":Rect2i(974,557,315,215), "transmute":Rect2i(1293,557,324,215), "expander":Rect2i(1620,557,317,220)
}
const FOOT := ["_brass","_veil","_ice","_leaf"]
const PARTS := {
	"_brass":Rect2i(14,50,291,228), "_veil":Rect2i(327,33,290,252),
	"_ice":Rect2i(640,40,287,245), "_leaf":Rect2i(947,36,294,246),
	"turret":Rect2i(2,324,303,261), "rocket":Rect2i(320,333,287,247),
	"laser":Rect2i(637,318,290,275), "electric":Rect2i(944,369,305,177),
	"fire":Rect2i(17,624,273,295), "cold":Rect2i(327,621,271,285),
	"curse":Rect2i(616,653,333,232), "tentacles":Rect2i(953,622,283,277),
	"roots":Rect2i(8,931,291,296), "seeds":Rect2i(320,944,282,278),
	"poison":Rect2i(644,922,277,314), "slow":Rect2i(969,915,257,318)
}
const AUX := ["portal","haste","link","collector","transmute","expander"]
static var _cache := {}

# Read back each sheet once on first use. Keep only independent mip chains.
static func _load_sheet(sheet: Texture2D, regions: Dictionary, prefix := "") -> void:
	var source := sheet.get_image()
	for id: String in regions:
		var image := source.get_region(regions[id])
		image.generate_mipmaps()
		_cache[prefix + id] = ImageTexture.create_from_image(image)

static func part(id: String) -> Texture2D:
	if not _cache.has(id):
		if PARTS.has(id):
			_load_sheet(SHEET, PARTS)
		elif id in AUX:
			var regions := {}
			for i in AUX.size():
				regions[AUX[i]] = Rect2i(i % 3 * 512, floori(i / 3.0) * 512, 512, 512)
			_load_sheet(SUPPORT, regions)
	return _cache.get(id)

static func base(id: String, learned := false) -> Texture2D:
	if learned and PLINTH.has(id):
		if not _cache.has("foundation/" + id):
			_load_sheet(FOUNDATIONS, PLINTH, "foundation/")
		return _cache["foundation/" + id]
	match id:
		"tentacles","curse","link","portal": return part(FOOT[1])
		"cold","electric","laser","slow","haste": return part(FOOT[2])
		"roots","seeds","collector","poison","expander": return part(FOOT[3])
		_: return part(FOOT[0])
