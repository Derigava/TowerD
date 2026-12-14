extends SceneTree
class Sim extends "res://scripts/sim.gd":
	func _auto_connect(_cell: Vector2i) -> int:
		return 0
func _initialize():
	print("map;first;second;positions;cleared;phase")
	for m in ["origin","serpentine","fork","labyrinth","root_bend"]:
		for pair in [["turret","laser"],["tentacles","curse"],["fire","cold"],["roots","seeds"],["poison",""]]:
			var s = Sim.new()
			if not s.new_game(m,"campaign"): quit(1); return
			s.material = 70
			s.integrity = 1
			var points = []
			for id in pair:
				if id == "": continue
				var best = -1.0
				var pos = Vector2i.ZERO
				for y in 7:
					for x in 15:
						var p = Vector2i(x,y)
						if s.build_error(p,id) != "": continue
						var score = 0.0
						for k in s.path:
							score += maxf(0.0,3.0-Vector2(k-p).length())
						if score > best:
							best = score
							pos = p
				if not s.build(pos,id): quit(1); return
				points.append(pos)
			s.auto_waves = true
			if not s.start_wave(): quit(1); return
			for i in 36000:
				if s.phase == "loss" or s.best_wave >= 8 and s.active_waves.is_empty(): break
				if i % 30 != 0:
					s.step(1.0/60)
					continue
				for p in points:
					for stat in ["damage","rate"]:
						s.upgrade_stat(p,stat)
				s.step(1.0/60)
			print("%s;%s;%s;%s;%d;%s"%[m,pair[0],pair[1],str(points),s.best_wave - (1 if s.phase == "loss" else 0),s.phase])
	quit()
