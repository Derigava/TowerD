extends RefCounted

const SHEET := preload("res://assets/interface/factions.png")
const GROUPS := preload("res://scripts/m2/tower_catalog.gd").FACTIONS

static func apply(button: Button, tower: String, width: int) -> void:
	# Expedition rosters can omit factions and individual towers.
	var slot := 0
	for group in GROUPS.values():
		if tower in group:
			var badge := AtlasTexture.new()
			badge.atlas = SHEET
			badge.region = Rect2((slot%3)*512, floori(slot/3.0)*512,512,512)
			badge.filter_clip = true
			button.icon = badge
			button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			button.add_theme_constant_override("icon_max_width",width)
			return
		slot += 1
