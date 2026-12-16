extends RefCounted

const MIN_ATTACKERS := 12
const EXPOSURE := 4.0
const RIFT_WINDOW := 8.0
const SILENCE := 5.0
const LINK_EXPOSURE := 6.0
const GRACE := 3.0
const SLIP := 0.36
const TITHE_WINDOW := 5
const HALF_SECOND := 0.5
const QUIET := 5.0
const COOLDOWN := 22.0
const BASE := 6
const STEP := 2
var state := {"wide":0.0,"links":0.0,"rest":0.0,"lock":0.0,"gold":[],"tithe":false,"collecting":false}
var rift_age := 5.0
var pulse := 0.0
var message := ""
var event_id := ""
var affected := {}
var seals := []
var rapid_launches := []
var practice := {"wave":1}

func snapshot(s) -> Dictionary:
	var data := state.duplicate(true)
	data.responses=s.memory.responses.duplicate()
	data.cells = []
	for c in affected:
		if s.towers.get(c,{}).has("discord"):
			data.cells.append([c.x,c.y,s.towers[c].discord])
	data.pulse = pulse
	return data

func restore(s,data) -> void:
	if not data is Dictionary: return
	if data.get("responses") is Dictionary:
		for id in ["chains","tithe","rift","discord","rush","shell"]:
			var value = data.responses.get(id)
			if value is int or value is float: s.memory.responses[id]=maxi(0,int(value))
	for k in ["wide","links","rest","lock"]:
		if data.get(k) is float or data.get(k) is int: state[k]=clampf(data[k],0,60)
	if data.get("school") in ["tentacles","turret","rocket"]: state.school=data.school
	state.tithe = data.get("tithe")==true
	state.collecting = state.tithe and data.get("collecting",state.tithe)==true and "gold" in s.memory.known
	if data.get("gold") is Array:
		for v in data.gold.slice(-TITHE_WINDOW): state.gold.append(v==true)
	if data.get("cells") is Array:
		for row in data.cells:
			if not row is Array or row.size()!=3 or not s._is_num(row[0]) or not s._is_num(row[1]) or typeof(row[2]) not in [TYPE_FLOAT,TYPE_INT]: continue
			var c := Vector2i(int(row[0]),int(row[1]))
			if not s.towers.has(c): continue
			s.towers[c].discord=clampf(row[2],0,SILENCE)
			affected[c]=true
	if data.get("pulse") is float: pulse=clampf(data.pulse,0,0.5)

func event(s,id: String,title: String) -> void:
	s.memory.responses[id]=s.memory.responses.get(id,0)+1
	message=title
	event_id=id
	state.lock=QUIET

func launch(s,w) -> void:
	if s.shaman_due>0 and w.wave>=s.shaman_due:
		w.shaman=true
		s.shaman_due=-1
	# Only launches adding a third or further substantial wave count.
	if s.active_waves.size()<2:
		rapid_launches.clear()
		return
	var loads := {}
	for old in s.active_waves:
		loads[old.wave]=float(old.total-old.spawned)/maxi(1,old.total)
	for e in s.enemies:
		for old in s.active_waves:
			if e.get("wave",-1)==old.wave:
				loads[old.wave]+=maxf(0,e.hp)/maxf(1,old.total*old.cfg.hp)
				break
	var substantial := 0
	for load_value in loads.values():
		if load_value>=0.25: substantial+=1
	if substantial<2: return
	rapid_launches.append(RIFT_WINDOW)
	if rapid_launches.size()<3: return
	if s.active_waves.any(func(old): return old.has("mass") or old.has("shaman") or old.has("hunt") or guardian(s,old.wave)): return
	if state.lock<=0 and not w.has("shaman") and not w.has("hunt") and not s.memory.announcing and not guardian(s,w.wave):
		rift_age=0.0
		w.mass=12+4*maxi(0,substantial-4)
		rapid_launches.clear()
		event(s,"rift","Нестабильность разлома · Они услышали зов.")

# Only repeated direct attacks feed the shell. Spells, other schools and
# secondary hits remain effective. Re-evaluate the defence on each launch.
func shell(s,w) -> void:
	if w.wave<21 or guardian(s,w.wave) or w.has("shaman") or w.has("mass") or w.has("hunt"): return
	var counts := {}
	var total := 0
	for t in s.towers.values():
		if t.has("bound") or t.id not in s.ATTACKERS: continue
		total+=1
		if t.id in ["tentacles","turret","rocket"]:
			counts[t.id]=counts.get(t.id,0)+1
	for id in counts:
		if counts[id]<10 or counts[id]*2<=total: continue
		w.shell=id
		if state.get("school","")!=id:
			state.school=id
			event(s,"shell","Хаос запомнил ритм ударов.")
		return
	state.erase("school")

func prepare_tithe(s,w) -> void:
	if not state.tithe or state.collecting or state.lock>0 or s.shaman_due!=0: return
	if guardian(s,w.wave) or s.memory.announcing or w.has("hunt"): return
	state.collecting=true
	if "gold" not in s.memory.known:
		s.memory.known.append("gold")
		s.memory.next_allowed=maxi(s.memory.next_allowed,w.wave+s.memory.INTERVAL)
		s.memory.world.begin(s,"gold")
		if s.memory.pending=="gold": s.memory.pending=""
	event(s,"tithe","Десятина · Хаос узнал цену материи.")

func guardian(s,n) -> bool:
	return s.mode==s.MODE_CAMPAIGN and s.Wardens.NAMES.has(n)

func finish(s,w) -> void:
	state.gold.append(w.get("production",0)>=cap(w.wave)*0.75)
	if state.gold.size()>TITHE_WINDOW: state.gold.pop_front()
	state.tithe=state.gold.count(true)>=3
	if not state.tithe: state.collecting=false

static func cap(n: int) -> int:
	return BASE+STEP*mini(12,floori((n-1)/5.0))

func pay(s,amount: int,wave := -1,arm := 0,progress := 0.0,launch_bonus := false) -> int:
	if amount<=0: return 0
	# Isolated ability previews run in preparation without a spawner.
	var entries: Array=s.active_waves
	if entries.is_empty():
		if s.phase!="prep": return 0
		entries=[practice]
	for w in entries:
		if wave>=0 and w.wave!=wave: continue
		var used: int=w.get("extra",0)
		var give := mini(amount,cap(w.wave)-used)
		if give<=0: continue
		w.extra=used+give
		if launch_bonus:
			s.material+=give
			return give
		w.production=w.get("production",0)+give
		if state.collecting:
			for e in s.enemies:
				if e.hp>0 and e.has("thief"):
					var stolen := ceili(w.extra/3.0)-ceili(used/3.0)
					if stolen>0:
						e.loot=e.get("loot",0)+stolen
						s.volley.flash("gold",s.enemy_pos(progress),s._e_pos(e),0.45)
						give-=stolen
					break
			s.material+=give
		else: s.memory.world.currents.income(s,arm,progress,give)
		return w.extra-used
	return 0

func tick(s,dt: float) -> void:
	rift_age+=dt
	state.rest=maxf(0,state.rest-dt)
	state.lock=maxf(0,state.lock-dt)
	var depth: int=s.active_waves.size()
	for i in range(rapid_launches.size()-1,-1,-1):
		rapid_launches[i]-=dt
		if rapid_launches[i]<=0: rapid_launches.remove_at(i)
	if not affected.is_empty():
		for c in affected.keys():
			var t: Dictionary=s.towers.get(c,{})
			if not t.has("discord"):
				affected.erase(c)
				continue
			t.discord-=dt
			if t.discord<=0:
				t.erase("discord")
				affected.erase(c)
				s.revision+=1
	if depth==0: return
	pulse+=dt
	if pulse<HALF_SECOND: return
	pulse-=HALF_SECOND
	observe(s)

func observe(s) -> void:
	var count := 0
	var independent := 0
	var base := 0.0
	var upgrades := 0.0
	var levels := 0.0
	var trained := 0
	var developed := 0
	var busy: bool=state.lock>0 or s.shaman_due!=0 or s.memory.hunting or s.memory.announcing
	for w in s.active_waves:
		if guardian(s,w.wave) or w.has("mass"): busy=true
	for c in s._sorted_cells():
		var t: Dictionary=s.towers[c]
		if t.has("bound"): continue
		if not s.ATTACKERS.has(t.id): continue
		count+=1
		if t.host.x<0: independent+=1
		var price: int=s.TYPES[t.id].cost
		base+=price
		upgrades+=maxi(0,s._invest.get(c,price)-price)
		var steps := 0
		for v in t.track.values(): steps+=int(v)-1
		levels+=steps
		if steps>=2: trained+=1
		if t.track.get("damage",1)>1 or t.track.get("rate",1)>1: developed+=1
	var n: int=s._last_started
	# Several deep investments should matter even while adding cheap new towers.
	var development := (levels+2.0*trained)/maxi(1,count)
	var wide := (independent>=MIN_ATTACKERS or count>=16) and developed*3<count and development<minf(3,1.2+n/25.0) and upgrades<base*minf(1.55,0.85+n/60.0)
	state.wide=clampf(state.wide+(0.5 if wide else -1.0),0,EXPOSURE)
	if wide and state.wide>=EXPOSURE and not busy and n>=s.truce and (s.mode!=s.MODE_CAMPAIGN or n+2<=s.CAMPAIGN_WAVES):
		bind_majority(s,s.memory.responses.get("chains",0))
		s.shaman_due=n+2
		if guardian(s,n+2): s.shaman_due=n+1 if n+2==s.CAMPAIGN_WAVES else n+3
		state.wide=0.0
		s.revision+=1
		event(s,"chains","Проклятие оков · Хаос сосчитал ваши башни.")
		busy=true
	observe_links(s,busy)

# Keep the same share as new towers are built while the shaman is alive.
func bind_majority(s,previous: int) -> void:
	var cells: Array = s._sorted_cells()
	var count := cells.size()
	var quota := floori(count*mini(12,10+previous)/15.0)
	if seals.size()>=quota: return
	var rng := RandomNumberGenerator.new()
	rng.seed=s._last_started*7919+count
	var copies := {}
	var candidates := []
	for c in cells:
		if s.towers[c].has("bound"): continue
		candidates.append(c)
		var id: String = s.towers[c].id
		copies[id]=copies.get(id,0)+1
	for i in range(seals.size(),quota):
		var largest: int = copies.values().max()
		var pool = candidates if 2*i<count else candidates.filter(func(c): return copies[s.towers[c].id]==largest)
		var c = pool[rng.randi_range(0,pool.size()-1)]
		candidates.erase(c)
		copies[s.towers[c].id]-=1
		s.towers[c].bound_age=0.0
		s.towers[c].bound=true
		seals.append(c)
		s.memory.world.currents.remove_tower(c)
	s.revision+=1

func observe_links(s,busy: bool) -> void:
	# Only actual attachment edges. Count an isolated pair once, at its host.
	var pairs := []
	var target := Vector2i(-1,-1)
	var peak := 7
	for c in s._sorted_cells():
		var t: Dictionary=s.towers[c]
		if not s.connected_tower(c): continue
		var mods: Array=t.mods.filter(func(m): return s.connected_tower(m))
		if mods.size()>peak:
			peak=mods.size()
			target=c
		if mods.size()==1 and t.host.x<0 and s.towers[mods[0]].mods.is_empty():
			pairs.append(c)
	if target.x<0 and pairs.size()>=6 and pairs.size()*8>=s.towers.size()*3:
		target=pairs[0]
	if target.x<0 or s.shaman_due!=0:
		state.links=0.0
		return
	state.links=minf(LINK_EXPOSURE,state.links+HALF_SECOND)
	if state.links<LINK_EXPOSURE or busy or state.rest>0: return
	# A web of isolated pairs has no central node. Silence alternating hosts.
	var disrupted := [target]
	if peak==7:
		for i in range(2,pairs.size(),2): disrupted.append(pairs[i])
	for c in disrupted:
		s.towers[c].discord=SILENCE
		affected[c]=true
		s.memory.world.currents.remove_tower(c)
	state.links=0.0
	state.rest=COOLDOWN
	s.revision+=1
	event(s,"discord","Разлад · Хаос нарушил связи башен.")

## Heavy losses before the reserve arrives provoke a faster final detachment.
func on_phase(s,w,idx: int) -> void:
	if w.wave<21 or idx!=w.cfg.phases.size()-1 or state.lock>0: return
	if s.shaman_due!=0 or s.memory.hunting or s.memory.announcing or state.collecting: return
	for active in s.active_waves:
		if active.has("mass") or active.has("shaman") or guardian(s,active.wave): return
	if 2*w.get("kills",0)<w.cfg.phases[idx].first: return
	w.rush=1.2
	event(s,"rush","Последний рывок · Авангард теряет бойцов. Резерв ускоряется на 20%.")
