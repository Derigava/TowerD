extends RefCounted

static func enemy_text(h, e: Dictionary) -> String:
	var lines: Array[String] = []
	if e.has("warden"):
		lines.append(String(e.warden))
		lines.append("Победа +%d к целостности · Прорыв −4" % h.sim.warden_recovery())
	elif e.has("adaptation"):
		var weather: Dictionary = h.sim.memory.EVENTS["gold" if e.has("loot") else e.adaptation]
		lines.append(weather.name+" · "+weather.title)
		lines.append(weather.effect)
		if e.has("loot"): lines.append("Несёт материи · %d" % e.loot)
	else:
		lines.append(h._chaos_name(String(e.get("kind", "normal"))))
	if e.get("merge_count",1)>1:
		lines.append("В одном теле — %d. Здоровье и награда сложены." % e.merge_count)
		if e.get("merge_waves",[]).size()>1:
			var nums := PackedStringArray()
			for num in e.merge_waves:
				nums.append(str(num))
			lines.append("Волны " + ", ".join(nums))
	var hp: float = float(e.get("hp", 0.0))
	var mhp: float = maxf(1.0, float(e.get("max_hp", 1.0)))
	lines.append("Здоровье: %d / %d" % [int(round(hp)), int(round(mhp))])
	var st: Array[String] = []
	if float(e.get("poison", 0.0)) > 0.0:
		st.append("отравление %.1f с" % float(e.get("poison", 0.0)))
	if float(e.get("slow", 0.0)) > 0.0:
		st.append("замедление %d%%" % int(round(float(e.get("slow", 0.0)) * 100.0)))
	if h._ok() and h.sim.has_method("enemy_position"):
		for tag in h._enemy_marks(e):
			if tag not in ["poison","slow","crown"]:
				st.append(h._statuses.NAMES[h._statuses.KINDS.find(tag)].to_lower())
	elif float(e.get("speed_mult", 1.0)) > 1.001:
		st.append("ускорение")
	lines.append("Статусы: " + ("нет" if st.is_empty() else ", ".join(st)))
	return "\n".join(lines)
