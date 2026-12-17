extends SceneTree
const Schema = preload("res://scripts/persistence/checkpoint_schema.gd")
const Sim = preload("res://scripts/sim.gd")

func _initialize() -> void:
	var sim := Sim.new()
	sim.new_game("fork","campaign")
	var raw := JSON.stringify({"format":1,"state":sim.checkpoint()})
	var path := "user://migration-check"
	var state := Schema.decode(path,raw)
	var backup := path+".v1."+raw.sha256_text()+".bak"
	var restored := Sim.new()
	var ok := FileAccess.get_file_as_string(backup) == raw and restored.restore(Schema.decode(path,Schema.encode(state)))
	ok = ok and restored.map_id == "fork" and restored.material == sim.material
	ok = ok and Schema.decode(path,'{"format":3,"state":{"x":1}}').is_empty()
	ok = ok and Schema.decode(path,'{"format":2,"kind":"wrong","state":{"x":1}}').is_empty()
	print("Checkpoint migration ",ok)
	quit(0 if ok else 1)
