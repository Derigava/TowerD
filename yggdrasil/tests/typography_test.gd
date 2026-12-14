extends SceneTree

const Kit := preload("res://scripts/ui/ui_kit.gd")

func _initialize() -> void:
	var missing := 0
	for face in [Kit.font_head(),Kit.font_body(),Kit.font_mono()]:
		var chars := "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯABCDEFGHIJKLMNOPQRSTUVWXYZ"
		chars += chars.to_lower() + "0123456789№₽€$%×÷±−↔→←↑↓∞·…—–«»⠿✓✕🙂😄😟😐§Δ≈≥─…«»"
		for code in range(33,127):
			chars += String.chr(code)
		for symbol in chars:
			if not face.has_char(symbol.unicode_at(0)):
				printerr("Missing ",symbol," in ",face.get_font_name())
				missing += 1
	print("Typography missing: ",missing)
	quit(int(missing > 0))
