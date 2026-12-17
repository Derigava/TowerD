extends RefCounted
const Magic = preload("res://scripts/ui/invocation.gd")
const Epochs = preload("res://scripts/weather/catalog.gd")
const MOTIF := {"roots":Magic.LEAF,"fire":Magic.EMBER,"venom":Magic.ACID,
	"frost":Magic.ICE,"charge":Magic.BOLT,"loop":Magic.FEATHER,
	"gold":Magic.GOLD,"beam":Magic.SHARD}
const RECORDS = {
	"shell":["Панцирь Хаоса",Magic.SHARD,"Под знакомыми ударами крепнет панцирь.","Ваши башни били в один голос. Хаос выучил этот ритм и отрастил панцирь. Знакомые удары теперь скользят по нему, лишь ускоряя шаг."],
	"chains":["Проклятие оков",Magic.GRIP,"Великий шаман сковал ваши башни.","Молодые башни росли так густо, что за их стуком проснулся Великий шаман. Он протянул над лесом цепь. Большая часть башен смолкла."],
	"rift":["Нестабильность разлома",Magic.SMOKE,"На ваш зов вышел Колосс.","Вы звали новую рать, пока прежняя ещё шла по тропе. Зов накладывался на зов. Из разлома вышел Колосс, и корни Древа дрогнули под его шагом."],
	"discord":["Разлад",Magic.BRIAR,"По нитям между башнями бежит тишина.","Вы сплели башни в тесную сеть. В самом тугом узле лопнула нить, и на несколько мгновений башни перестали слышать друг друга."],
	"tithe":["Десятина",Magic.GOLD,"Мытник берёт свою долю.","Долго и щедро звенела ваша добыча. На звон явился Мытник. Теперь часть материи оседает в его суме."],
	"rush":["Последний рывок",Magic.CLAW,"Задние ряды перешли на бег.","Передние ряды легли под вашими ударами прежде, чем последние ступили на тропу. Увидев павших, оставшиеся бросились к Древу."],
	"hunt":["Охота",Magic.SPIKES,"Охотник взял ваш след.","Каждая перемена, которую вы пробудили в лесу, оставляла след. По этим следам вышел Охотник. В его повадках вы узнаёте Стража."]
}
const SHORT = {
	"fire":"Из пепла поднимаются углеглоты.",
	"roots":"Под вашими корнями открылись ходы.",
	"venom":"За отравленными тянется облако спор.",
	"frost":"Ваш холод закалил врагов.",
	"loop":"Из петли вышли двое.",
	"beam":"Тропа научилась преломлять свет.",
	"gold":"На звон добычи сбежались Мытники.",
	"charge":"Молния нашла обратный путь."
}

static func entry(id: String) -> Array:
	if RECORDS.has(id): return RECORDS[id]
	var data: Dictionary = Epochs.EVENTS[id]
	return [data.title, MOTIF[id], SHORT[id],data.effect]

# The small status atlas blurs on a full page. Rasterize the linked rings once.
static var colossus: AtlasTexture = _portrait()

static func _portrait() -> AtlasTexture:
	var portrait := AtlasTexture.new()
	portrait.atlas=preload("res://assets/sprites/enemies/brood-colossus.png")
	portrait.region=Rect2(520,514,490,481)
	portrait.filter_clip=true
	return portrait

static var chain_icon: Texture2D
const CHAIN_SVG = """<svg xmlns="http://www.w3.org/2000/svg" width="192" height="192" viewBox="0 0 96 96">
<g transform="rotate(42 48 48)" fill="none" stroke-linecap="round">
<rect x="34" y="7" width="28" height="38" rx="14" stroke="#9f6731" stroke-width="8"/>
<rect x="34" y="51" width="28" height="38" rx="14" stroke="#9f6731" stroke-width="8"/>
<rect x="33" y="6" width="28" height="38" rx="14" stroke="#ffdc84" stroke-width="5"/>
<rect x="33" y="50" width="28" height="38" rx="14" stroke="#ffdc84" stroke-width="5"/>
<path d="M47 32V62" stroke="#381b17" stroke-width="12"/>
<path d="M47 32V62" stroke="#fff0b3" stroke-width="6"/>
<path d="M32 24Q32 7 46 6M32 68Q32 52 46 50" stroke="#fff8cf" stroke-width="2"/>
</g><path fill="#ffe4a0" d="M17 12L20 20 28 23 20 26 17 34 14 26 6 23 14 20ZM79 62L82 70 90 73 82 76 79 84 76 76 68 73 76 70Z"/></svg>"""

static func icon(id: String) -> Texture2D:
	if id=="rift": return colossus
	if id!="chains": return Magic.texture(entry(id)[1])
	if chain_icon==null:
		var img := Image.new()
		img.load_svg_from_string(CHAIN_SVG)
		img.generate_mipmaps()
		chain_icon=ImageTexture.create_from_image(img)
	return chain_icon

static func active(s) -> Array:
	var ids := []
	var r = s.memory.reactions
	if s.shaman_due!=0: ids.append("chains")
	if not r.affected.is_empty(): ids.append("discord")
	if r.state.collecting: ids.append("tithe")
	for w in s.active_waves:
		for key in ["rush","hunt","mass","shell"]:
			var id: String = "rift" if key=="mass" else key
			if w.has(key) and id not in ids: ids.append(id)
	ids.append_array(s.memory.known)
	return ids
