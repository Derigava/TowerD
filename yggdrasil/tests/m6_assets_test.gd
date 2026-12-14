extends SceneTree
## M6 asset integration test (sprint Phase B). Verifies that the art copied from
## Yggdrasil_Art/Raw into assets/sprites/ is loadable as Godot resources and that
## the AssetGallery's SPRITES manifest is complete and correct.

const Gallery := preload("res://scripts/ui/asset_gallery.gd")

var _pass: int = 0
var _fail: int = 0

func _initialize() -> void:
	call_deferred("_run")


func ok(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("  FAIL: ", msg)


func _run() -> void:
	(root as Window).size = Vector2i(1152, 648)
	test_manifest_complete()
	await test_gallery_builds()
	print("m6_assets_test: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


## The manifest lists every sprite and every path is a real imported resource.
func test_manifest_complete() -> void:
	var paths: Dictionary = Gallery.SPRITES
	ok(paths.size() == 47, "manifest lists 47 sprites (got %d)" % paths.size())
	var g := Gallery.new()
	ok(g.load_count() == 47, "all 47 sprites load (%d missing)" % (47 - g.load_count()))
	var missing: Array = g.missing_ids()
	ok(missing.is_empty(), "no missing sprites: %s" % str(missing))
	g.queue_free()


## The gallery scene builds its grid without crashing.
func test_gallery_builds() -> void:
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	root.add_child(holder)
	var g := Gallery.new()
	holder.add_child(g)
	await process_frame
	ok(g.get_child_count() >= 2, "gallery built its children (bg + scroll)")
	ok(g.load_count() == 47, "gallery resolves every sprite")
	g.queue_free()
	holder.queue_free()
