extends Control
## AssetGallery — a preview of every integrated sprite (Phase B). Shows that the
## art copied from Yggdrasil_Art/Raw into assets/sprites/ actually loads as Godot
## Texture2D resources. Read-only; never part of gameplay.

const Kit := preload("res://scripts/ui/ui_kit.gd")

## id -> res:// path of every integrated static sprite. This is the single source
## of truth used by both the gallery and (later) gameplay rendering. Now covers the
## full 18-tower roster, 8 rift assets, 3 enemy static forms + 3 motion atlases.
const SPRITES: Dictionary = {
	"tower.turret": "res://assets/sprites/towers/legion/legion.turret.png",
	"tower.laser": "res://assets/sprites/towers/legion/legion.laser.png",
	"tower.rocket": "res://assets/sprites/towers/legion/legion.rocket.png",
	"tower.tentacles": "res://assets/sprites/towers/cult/cult.tentacles.png",
	"tower.link": "res://assets/sprites/towers/cult/cult.link.png",
	"tower.curse": "res://assets/sprites/towers/cult/cult.curse.png",
	"tower.fire": "res://assets/sprites/towers/elemental/elemental.fire.png",
	"tower.cold": "res://assets/sprites/towers/elemental/elemental.cold.png",
	"tower.electric": "res://assets/sprites/towers/elemental/elemental.electric.png",
	"tower.slow": "res://assets/sprites/towers/chrono/chrono.slow.png",
	"tower.portal": "res://assets/sprites/towers/chrono/chrono.portal.png",
	"tower.haste": "res://assets/sprites/towers/chrono/chrono.haste.png",
	"tower.roots": "res://assets/sprites/towers/nature/nature.roots.png",
	"tower.seeds": "res://assets/sprites/towers/nature/nature.seeds.png",
	"tower.collector": "res://assets/sprites/towers/nature/nature.collector.png",
	"tower.poison": "res://assets/sprites/towers/alchemy/alchemy.poison.png",
	"tower.expander": "res://assets/sprites/towers/alchemy/alchemy.expander.png",
	"tower.transmute": "res://assets/sprites/towers/alchemy/alchemy.transmute.png",
	"enemy.small": "res://assets/sprites/enemies/chaos_basic_small.png",
	"enemy.medium": "res://assets/sprites/enemies/chaos_basic_medium.png",
	"enemy.large": "res://assets/sprites/enemies/chaos_basic_large.png",
	"enemy.small_motion": "res://assets/sprites/enemies/chaos_basic_small_motion.png",
	"enemy.medium_motion": "res://assets/sprites/enemies/chaos_basic_medium_motion.png",
	"enemy.large_motion": "res://assets/sprites/enemies/chaos_basic_large_motion.png",
	"road.horizontal": "res://assets/sprites/road/road_horizontal.png",
	"road.vertical": "res://assets/sprites/road/road_vertical.png",
	"road.turn_ne": "res://assets/sprites/road/road_turn_NE.png",
	"road.turn_nw": "res://assets/sprites/road/road_turn_NW.png",
	"road.turn_se": "res://assets/sprites/road/road_turn_SE.png",
	"road.turn_sw": "res://assets/sprites/road/road_turn_SW.png",
	"road.cross": "res://assets/sprites/road/road_cross_4.png",
	"environment.ground": "res://assets/sprites/environment/twilight_forest_ground.png",
	"yggdrasil.base": "res://assets/sprites/yggdrasil/yggdrasil_base.png",
	"rift.chaos": "res://assets/sprites/rifts/chaos_rift.png",
	"rift.entry": "res://assets/sprites/rifts/chrono_entry.png",
	"rift.exit": "res://assets/sprites/rifts/chrono_exit.png",
	"rift.device": "res://assets/sprites/rifts/chrono_device.png",
	"rift.teleport_out": "res://assets/sprites/rifts/teleport_out.png",
	"rift.teleport_in": "res://assets/sprites/rifts/teleport_in.png",
	"rift.mark_used": "res://assets/sprites/rifts/temporal_mark_used.png",
	"rift.invalid": "res://assets/sprites/rifts/invalid_marker.png",
	"vfx.muzzle": "res://assets/sprites/vfx/muzzle_flash.png",
	"vfx.tracer": "res://assets/sprites/vfx/tracer.png",
	"vfx.impact": "res://assets/sprites/vfx/impact_sparks.png",
	"vfx.smoke": "res://assets/sprites/vfx/smoke.png",
	"vfx.poison": "res://assets/sprites/vfx/poison_overlay.png",
	"vfx.frost": "res://assets/sprites/vfx/frostbite.png",
}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()


## Count how many sprites actually load (diagnostic for tests/integration).
func load_count() -> int:
	var n := 0
	for id in SPRITES:
		if ResourceLoader.exists(String(SPRITES[id])):
			n += 1
	return n


## Which sprites are missing (empty when everything is integrated).
func missing_ids() -> Array:
	var out: Array = []
	for id in SPRITES:
		if not ResourceLoader.exists(String(SPRITES[id])):
			out.append(id)
	return out


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Kit.C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	for id in SPRITES:
		var cell := VBoxContainer.new()
		cell.custom_minimum_size = Vector2(150, 170)
		var tex_rect := TextureRect.new()
		tex_rect.custom_minimum_size = Vector2(140, 120)
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var path := String(SPRITES[id])
		if ResourceLoader.exists(path):
			tex_rect.texture = load(path)
		else:
			tex_rect.modulate = Kit.C_ENEMY
		cell.add_child(tex_rect)
		var lbl := Kit.label(String(id), Kit.font_body(), 11, Kit.C_MUTED, false)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(lbl)
		grid.add_child(cell)
