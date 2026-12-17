"""Summarize controlled probes and seeded campaign runs without accepting partial logs."""
import csv
import json
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
out = Path(sys.argv[2])
out.mkdir(exist_ok=True, parents=True)


def read_rows(filename, prefix):
    lines = (root / filename).read_text().splitlines()
    if any("ERROR:" in line or "FAIL:" in line for line in lines):
        raise ValueError(filename)
    return [json.loads(line[len(prefix):]) for line in lines if line.startswith(prefix)]


def save(name, header, rows):
    with (out / name).open("w", newline="") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(header.split())
        writer.writerows(rows)


towers = read_rows("tower-final.log", "ROW ")
baseline = {row[1]: row for row in towers if not row[0]}
for count in (1,12):
    if len({row[0] for row in towers if row[1]==count and row[0] and not row[3]}) != 18:
        raise ValueError("incomplete roster")
previous = {}
for row in towers:
    name, count, stat, tier, cost, linked, damage, excess, ticks, leaks, income = row
    base = baseline[count]
    last = previous.get((name,count,stat), previous.get((name,count,""),base))
    spend = cost-last[4]
    row.extend([round((damage-base[6])/cost,3) if cost else "",
                round((damage-last[6])/spend,3) if spend else "",
                ticks-base[8], income-base[10]])
    previous[name,count,stat] = row
save("towers.csv","tower targets stat upgrades cost linked net_damage direct_overkill ticks leaks income damage_per_material marginal_damage_per_material extra_ticks extra_income",towers)

combos = read_rows("combo.log","BENCH ")
if len({row[0] for row in combos}) != 30:
    raise ValueError("incomplete combos")
save("combos.csv","recipe cost disabled enabled casts extra_per_material",
     [[code,cost,a,b,casts.get(code,0),round((b-a)/cost,3)] for code,cost,a,b,casts in combos])

runs = []
for strategy in ("mass","control","direct","upgrade","combo","mixed"):
    for route in ("serpentine","fork","labyrinth","root_bend"):
        text = (root/"balance"/f"{strategy}-{route}.log").read_text()
        win = re.search(r"cleared 50, HP (\d+) towers (\d+) combos (.+) remaining (\d+)",text)
        loss = re.search(r"stopped on wave (\d+) integrity 0",text)
        if "ERROR:" in text or not (win or loss):
            raise ValueError(text)
        result = ["win",50,*win.groups()] if win else ["loss",loss[1],0,"","",""]
        runs.append([strategy,route,*result])
save("campaign.csv","strategy route outcome wave hp towers combos cash",runs)
for route in {row[1] for row in runs}:
    winners = [row[0] for row in runs if row[1]==route and row[2]=="win"]
    if len(winners)<2 or "mass" in winners:
        raise SystemExit(f"{route} failed strategy acceptance: {winners}")
