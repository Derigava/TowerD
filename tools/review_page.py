"""Produce an offline gallery of paired captures and dry audio samples."""
from pathlib import Path
import base64

root = Path(__file__).resolve().parents[1] / "dist/review"


def embed(path):
    data = (root/path).read_bytes()
    kind = {".wav": "audio/wav", ".ogg": "audio/ogg", ".png": "image/png"}[Path(path).suffix]
    return "data:"+kind+";base64,"+base64.b64encode(data).decode()


page = """<!doctype html><html lang="ru"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Иггдрасиль · Сравнение сборок</title>
<style>
body{max-width:1152px;margin:auto;background:#0e1c21;color:#fbefd8;font:17px/1.5 system-ui;padding:4vw}
h1,h2{font-family:Georgia,serif;font-weight:400;color:#f5d39a}
h1{font-size:clamp(32px,6vw,62px);line-height:1.05}
p{color:#b5cec9;max-width:74ch}img{width:100%;display:block;margin:12px 0 32px;border-radius:5px}
button{font:inherit;cursor:pointer;padding:7px 22px;background:#16343b;color:inherit;border:1px solid #396064}
button[aria-pressed=true]{background:#e9c78c;color:#152225}audio{display:block;width:min(100%,480px);margin:8px 0 16px}
nav{position:sticky;top:0;padding:12px 0;background:#0e1c21;z-index:2}
</style>
<h1>Иггдрасиль</h1><p>На кадрах боя сравните эмблемы фракций, яркость залпа и полосы здоровья. Фазы атаки заданы сценарием. Окружение анимируется независимо.</p>
<nav><button aria-pressed="false" onclick="show(0)">До</button><button aria-pressed="true" onclick="show(1)">После</button></nav>
"""
baseline = all((root / "before" / name).is_file() for name in
               ["volley_normal.png", "volley_reduced.png", "attack_phase_90.png", "cues.wav"])
if not baseline:
    page += "<style>nav{display:none}</style><p>Показана текущая сборка. Исходные кадры отсутствуют.</p>"
for label, filename in [("Плотный залп","volley_normal"),("Уменьшенные эффекты","volley_reduced"),
                        ("Попадание турели","attack_phase_90")]:
    page += f"<h2>{label}</h2>"
    for folder in (("before", "after") if baseline else ("after",)):
        page += f'<img class="{folder}" alt="{label}" src="{embed(folder+"/"+filename+".png")}">'
for key, title in [("evo1","Первые ростки"), ("evo2","Пробуждение"),
                   ("evo3","Расцвет"), ("brood","Бестиарий")]:
    capture = root / "after" / (key + ".png")
    if capture.exists():
        page += f'<h2>{title}</h2><img loading="lazy" alt="{title}" src="{embed(capture)}">'
page += """<h2>Звуки</h2><p>Щелчок, ошибка, выстрел, попадание, гибель, взрыв, улучшение, завершение волны, победа и поражение. Это исходные сигналы без игрового микшера.</p>"""
for label,folder in [("До","before"),("После","after")]:
    if folder == "before" and not baseline:
        continue
    page += f'<label>{label}<audio controls preload="none" src="{embed(folder+"/cues.wav")}"></audio></label>'
page += "<h2>Игровой микшер</h2><p>Синтетический залп со сменой эпохи с огня на мороз. Запись с главной шины Godot.</p>"
for speed in [1, 2]:
    mix = root / "after" / f"mix{speed}.wav"
    if mix.exists():
        page += f'<label>Скорость ×{speed}<audio controls preload="none" src="{embed(mix)}"></audio></label>'
page += "<h2>Атмосфера эпох</h2><p>Отдельные дорожки. В игре они звучат вместе с лесом и плавно сменяют друг друга.</p>"
for name, label in [("fire","Пепельный век"), ("roots","Пробуждение терновника"),
                    ("frost","Вечная мерзлота"), ("charge","Ионизация"),
                    ("gold","Золотая лихорадка"), ("venom","Споровый век"),
                    ("loop","Разрыв времени"), ("beam","Преломление")]:
    track = root.parents[1] / "yggdrasil/assets/audio/epochs" / (name + ".ogg")
    page += f'<label>{label}<audio controls preload="none" src="{embed(track)}"></audio></label>'
page += "<h2>Меню, карты и обучение</h2>"
for frame in ("title","fork","intro","settings","warden"):
    for lang in ("ru","en"):
        page += f'<img loading="lazy" alt="{frame} · {lang}" src="{embed(lang+"/"+frame+".png")}">'
page += """<script>
function show(index){
document.querySelectorAll('button').forEach((b,i)=>b.setAttribute('aria-pressed',i===index));
document.querySelectorAll('.before,.after').forEach(img=>img.style.display=img.classList.contains(index?'after':'before')?'block':'none');
}
show(1);
</script></html>"""
(root/"comparison.html").write_text(page)
