extends SceneTree

const Sim := preload("res://scripts/sim.gd")

func _initialize() -> void:
	var s := Sim.new()
	var initial := s.material
	var ok := s.start_wave() and s.material == initial
	print("First launch: +", s.material - initial)
	s.step(1.0 / 60.0)
	var overlap := s.early_start_bonus()
	for tick in range(1800):
		if not s.waves_in_flight():
			break
		s.step(1.0 / 60.0)
	print("Overlap: ", overlap, ", cleared: ", s.early_start_bonus(), ", income without kills: ", s.material - initial)
	ok = ok and overlap > 0 and overlap < Sim.TYPES["seeds"]["cost"]
	ok = ok and not s.waves_in_flight() and s.early_start_bonus() == 0 and s.material > initial
	var bank := s.material
	ok = ok and s.start_wave() and s.material == bank
	quit(0 if ok else 1)
