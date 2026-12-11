extends Node
## Минимальная смоук-сцена: проверяет, что автолоады грузятся и доступны.
## Запуск: tools/godot.sh --headless --path game res://tests/Smoke.tscn

func _ready() -> void:
	print("Smoke: DataRegistry loaded =", DataRegistry._loaded)
	print("Smoke: turret defs =", DataRegistry.turret_defs().size())
	print("Smoke: buildable =", DataRegistry.buildable_turrets())
	print("Smoke: maps =", DataRegistry.map_list().size())
	print("Smoke: save settings keys =", SaveGame.data.get("settings", {}).keys())
	print("Smoke: clock tick rate =", GameClock.TICK_RATE)
	print("Smoke: audio channels =", Audio._players.size())
	get_tree().quit(0)
