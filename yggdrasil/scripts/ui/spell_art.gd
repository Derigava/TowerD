extends RefCounted
const Sigils := preload("res://assets/animation/sigils.png")
static var _index: Dictionary = {}
static var _frames := {}

static func texture(key: String) -> Texture2D:
	if _index.is_empty():
		_index = JSON.parse_string(FileAccess.get_file_as_string("res://assets/animation/sigils.json"))
	if not _index.has(key):
		return null
	if not _frames.has(key):
		var i := int(_index[key])
		var image := AtlasTexture.new()
		image.atlas = Sigils
		image.region = Rect2((i%12)*160,floori(i/12.0)*160,160,160)
		image.filter_clip = true
		_frames[key] = image
	return _frames[key]

