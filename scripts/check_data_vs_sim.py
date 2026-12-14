#!/usr/bin/env python3
"""Checks that game-data.json still carries the numbers the economy sim tuned.

The sim (docs/wayfinder/prototypes/11-economy/data.json) is where the starting
numbers were chosen. Task 7.5 tunes numbers in game-data.json only, and only
from evidence. This script says whether the two files agree, so a later tuning
pass starts from a known state:

    python3 scripts/check_data_vs_sim.py

It exits 1 and lists every difference. It does not edit anything.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sim = json.load(open(os.path.join(ROOT, "docs/wayfinder/prototypes/11-economy/data.json")))
game = json.load(open(os.path.join(ROOT, "SlimCityCore/Sources/SlimCityCore/Resources/game-data.json")))
bld = {b["id"]: b for b in game["buildings"]}
problems = []


def same(label, a, b):
    if a != b:
        problems.append(f"{label}: sim {a!r}, game {b!r}")


def cost(d):
    return {k: float(v) for k, v in d.items() if v}


for res, row in sim["sources"].items():
    same(f"resources.{res}.base", float(row["base"]), float(game["resources"][res]["base"]))
same("earning.cap", float(sim["cap"]), float(game["earning"]["cap"]))
same("earning.overflow.rate", float(sim["overflow"]["rate"]), float(game["earning"]["overflow"]["rate"]))
same("earning.overflow.maxRaw", float(sim["overflow"]["max_raw"]), float(game["earning"]["overflow"]["maxRaw"]))
same("construction.assemble", float(sim["assemble"]), float(game["construction"]["assemble"]))
same("construction.workerCurve", [float(x) for x in sim["worker_curve"]], [float(x) for x in game["construction"]["workerCurve"]])
same("construction.maxWorkersPerScaffold", sim["max_workers_per_scaffold"], game["construction"]["maxWorkersPerScaffold"])
same("people.foodPerPersonDay", float(sim["food_per_person_day"]), float(game["people"]["foodPerPersonDay"]))

for bid, row in sim["buildings"].items():
    b = bld[bid]
    same(f"{bid}.baseCost", cost(row["cost"]), cost(b["baseCost"]))
    if bid != "hall":
        same(f"{bid}.unlockLevel", row["lv"], b["unlockLevel"])
    same(f"{bid}.workerCapacity", row.get("capacity", 0), b["workerCapacity"])

for lvl, c in sim["hall"]["cost"].items():
    node = next(n for n in bld["hall"]["upgrades"] if n["id"] == f"hall.{lvl}")
    same(f"hall.{lvl}.cost", cost(c), cost(node["cost"]))
for lvl, need in sim["hall"]["requires"].items():
    node = next(n for n in bld["hall"]["upgrades"] if n["id"] == f"hall.{int(lvl) + 1}")
    same(f"hall.{int(lvl) + 1}.requiredBuildings", need, node["requiredBuildings"])

for bid, row in sim["upgrades"].items():
    node = bld[bid]["upgrades"][0]
    same(f"{bid}.1.cost", cost(row["cost"]), cost(node["cost"]))

print("sim and game-data.json agree" if not problems else "\n".join(problems))
sys.exit(1 if problems else 0)
