extends RefCounted
const Magic = preload("res://scripts/ui/invocation.gd")
const Epochs = preload("res://scripts/weather/catalog.gd")
const MOTIF := {"roots":Magic.LEAF,"fire":Magic.EMBER,"venom":Magic.ACID,
	"frost":Magic.ICE,"charge":Magic.BOLT,"loop":Magic.FEATHER,
	"gold":Magic.GOLD,"beam":Magic.SHARD}
const RECORDS = {
	"shell":["Панцирь Хаоса",Magic.SHARD,"Панцирь гасит повторные удары.","Хаос изучил удары турелей, ракетниц и щупалец. С третьего удара панцирь гасит урон и ускоряет врага. Смените тип башен или разбейте панцирь комбо."],
	"chains":["Проклятие оков",Magic.GRIP,"Великий шаман сковал ваши башни.","Грохот множества слабых башен пробудил Великого шамана. Он сковал большинство ваших построек. Победите шамана, чтобы снять оковы."],
	"rift":["Нестабильность разлома",Magic.SMOKE,"Ваш зов привлёк Колосса.","Вы раз за разом призывали волны поверх двух ещё боеспособных отрядов. Из разлома вышел Колосс. Если он доберётся до Древа, оно потеряет 10 единиц целостности."],
	"discord":["Разлад",Magic.BRIAR,"Хаос нарушил связи башен.","Вы связали почти все башни парами или собрали слишком много связей у одной башни. На пять секунд замолчали связи половины пар или перегруженного узла."],
	"tithe":["Десятина",Magic.GOLD,"Мытник забирает часть добычи.","Вы добыли столько материи, что началась Золотая лихорадка. Мытник забирает часть добычи. Уничтожьте его, чтобы вернуть материю."],
	"rush":["Последний рывок",Magic.CLAW,"Резерв ускорился после потерь.","Вы разбили половину передового отряда. Уцелевшие позвали на помощь, и резерв спешит к Древу на 20% быстрее."],
	"hunt":["Охота",Magic.SPIKES,"На тропу вышел охотник.","Хаос запомнил ваши приёмы. По следам перемен на тропу вышел охотник со способностями Стража."]
}
const SHORT = {
	"fire":"Хаос напитался вашим огнём и адаптировался.",
	"roots":"Враги обходят оборону по корням.",
	"venom":"Враги сбрасывают яд и оставляют споры.",
	"frost":"Частый холод закаляет врагов.",
	"loop":"Двойники проходят сквозь порталы.",
	"beam":"Призмы сбрасывают разогрев луча.",
	"gold":"Ваша добыча привлекла Мытников.",
	"charge":"Разряды возвращаются по цепи ваших башен."
}

const HINT = {
	"shell":"Разбейте панцирь комбо. Щупальца + яд",
	"chains":"Убейте шамана. Развивайте башни",
	"rift":"Вызывайте волны парами",
	"discord":"Уберите лишние связи, сохраните соседство",
	"rush":"Выжгите норы перед резервом",
	"hunt":"Добейте охотника до следующей волны",
	"fire":"Огонь + холод снимают защиту",
	"frost":"«Термошок» пробивает закалку",
	"venom":"Подожгите облако спор",
	"roots":"Выжгите нору или заминируйте выход",
	"gold":"Комбо с молнией возвращает груз",
	"tithe":"Комбо с молнией возвращает груз",
	"loop":"Комбо с холодом отменяет эхо",
	"beam":"Меняйте цель до отражения",
	"charge":"Разнесите электрические башни"
}

const ANSWER = {
	"shell":"Панцирь появляется с 21-й волны, если 10 и более башен одного типа составляют большинство атакующих. Откройте таланты соседних щупалец и яда для «Ядовитой хватки».",
	"rift":"Колосс проламывает лёд. Ведите бой парами волн и оставьте ловушки за ледяным участком.",
	"chains":"Шаман разращивает корни. Поставьте у выхода из зарослей пару башен с открытыми талантами.",
	"discord":"Ауры и совместные удары безопасны. Уберите лишние подключения, сохранив соседство башен.",
	"rush":"Быстрый резерв ныряет в ближайшую нору. Выжгите вход или встречайте отряд у выхода.",
	"fire":"Соберите «Термошок» из огня и холода. При Вечной мерзлоте он оставляет трещину, где пропадает защита от огня и льда.",
	"frost":"Откройте таланты соседних башен огня и холода. Во время Пепельного века «Термошок» открывает трещину для следующих ударов.",
	"charge":"Огонь превращается в плазму. Лёд проводит ток к четвёртой башне, корни заряжают соседние заросли. Разнесите источники разряда.",
	"roots":"Вор с грузом уходит в первую нору. Выжгите вход огнём или поставьте мины у выхода.",
	"gold":"Добыча отражает лучи и защищает горящих воров. Совместный удар с электричеством или сборщиком возвращает груз.",
	"tithe":"Перехватите вора комбо с электричеством. Корни дают ему короткий путь к Древу.",
	"loop":"Ударьте комбо с холодом или порталом до появления двойника. Яд переходит от оригинала к тропе под эхом.",
	"venom":"Споры растапливают лёд и проходят по норам. Подожгите облако или поразите носителя совместным ударом.",
	"beam":"Смените цель до отражения или чередуйте лазеры с другими башнями. Отражение ускоряет появление двойника.",
	"hunt":"Охотник наследует способности Стража. Используйте комбо против защиты, оставшейся от предыдущих эпох."
}

static func entry(id: String) -> Array:
	if RECORDS.has(id): return RECORDS[id]
	var data: Dictionary = Epochs.EVENTS[id]
	return [data.title, MOTIF[id], SHORT[id], SHORT[id]+" "+data.effect]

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
