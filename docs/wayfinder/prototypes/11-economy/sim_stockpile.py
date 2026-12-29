#!/usr/bin/env python3
"""Economy sim for the stockpile construction model (slice g, task 7.2).

Same personas, plans, costs and Hall costs as sim.py (data.json), but with the
new rules from .kiro/specs/stockpile-construction/design.md:
  R1  placing is free; at most maxOpenScaffolds open at once (Hall upgrade counts)
  R3  earned resources go to open scaffolds first, by workers (+ base weight), capped by need;
      the rest goes to the stockpile. Food tops up one interval of eating first.
  R6  workers pull pullPerDay[r] / 24 x curve(workers) per hour from the stockpile,
      never below the food reserve.
Hour steps. Daily ring progress is paid in 15 equal earn events from 06:00 to 20:00.
pullPerDay, maxOpenScaffolds and scaffoldBaseWeight are READ from game-data.json. This sim
does not tune them: it reports what they do.

  python3 sim_stockpile.py                       table over seeds
  python3 sim_stockpile.py --log PLAYER PLAN [DAYS]   day-by-day log of one run (seed 1)
"""
import json, os, random, sys
from collections import Counter
from sim import building_bonus

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.join(HERE, "../../../../SlimCityCore/Sources/SlimCityCore/Resources/game-data.json")
RES = ["food", "wood", "stone", "gold"]
EARN_HOURS = range(6, 21)


def load():
    cfg = json.load(open(os.path.join(HERE, "data.json")))
    c = json.load(open(GAME))["construction"]
    cfg["pull"] = c["pullPerDay"]
    cfg["max_open"] = c["maxOpenScaffolds"]
    cfg["base_weight"] = c["scaffoldBaseWeight"]
    cfg["reserve"] = c["reserveResources"]
    return cfg


def curve(cfg, n):
    c = cfg["worker_curve"]
    return c[min(n, len(c) - 1)]


def run(cfg, persona, steps, seed, log=None):
    rnd = random.Random(seed)
    wallet = dict(cfg["start"]["wallet"])
    people = cfg["start"]["people"]
    blds, tasks, done = [], [], set()
    hall_lv = 0
    mil = {}
    st = Counter()
    starved = Counter()          # hours a worked scaffold waited on an empty stock, by resource
    noworker_h = idle_h = hungry = rescue_days = cap_days = 0
    open_sum = 0
    resc = cfg["food_rescue"]
    fpd = cfg["food_per_person_day"]
    prev_hungry = False

    def say(*a):
        if log is not None:
            log.append(" ".join(str(x) for x in a))

    def cw_cap():
        return cfg["hall"]["construction_workers"] + sum(
            cfg["buildings"][b["type"]].get("construction_workers", 0) for b in blds)

    def open_tasks():
        return [t for t in tasks if not t["ready"]]

    def have_open(t):
        return any(b["type"] == t for b in blds)

    def count(t):
        return sum(b["type"] == t for b in blds) + sum(x["kind"] == "build" and x["type"] == t for x in tasks)

    def place(kind, typ, cost, label):
        tasks.append({"kind": kind, "type": typ, "label": label, "cost": dict(cost),
                      "need": {r: float(n) for r, n in cost.items() if n > 0}, "w": 0, "ready": False})
        say("   + place", label, "(free)")

    def food_need_hour():
        return people * fpd / 24

    def avail(r):
        reserve = food_need_hour() if (r == "food" and "food" in cfg["reserve"]) else 0
        return max(0.0, wallet[r] - reserve)

    for day in range(1, cfg["days"] + 1):
        say("== day %d" % day)
        for t in [t for t in tasks if t["ready"]]:
            tasks.remove(t)
            if t["kind"] == "build":
                if t["type"] == "hall":
                    hall_lv = 1
                    people += cfg["hall"]["people_per_level"]
                    mil["hall1"] = day
                else:
                    blds.append({"type": t["type"], "w": 0, "pw": cfg["buildings"][t["type"]].get("per_worker", 1.0)})
                    people += cfg["buildings"][t["type"]].get("people", 0)
            elif t["kind"] == "hall":
                hall_lv += 1
                people += cfg["hall"]["people_per_level"]
                mil["hall%d" % hall_lv] = day
            else:
                up = cfg["upgrades"][t["type"]]
                next(b for b in blds if b["type"] == t["type"])["pw"] += up.get("per_worker_add", 0)
                people += up.get("people", 0)
            say("   * opened", t["label"], "| people now", people)

        rescue = resc["enabled"] and hall_lv >= 1 and (wallet["food"] < resc["trigger_days"] * people * fpd or prev_hungry)
        if rescue:
            rescue_days += 1
            if count("farm") < resc["max_auto_farms"] and len(open_tasks()) < cfg["max_open"]:
                place("build", "farm", cfg["buildings"]["farm"]["cost"], "build farm (rescue)")
        else:
            for i, s in enumerate(steps):
                if i in done:
                    continue
                kind, _, typ = s.partition(":")
                if kind == "hall":
                    if hall_lv >= cfg["hall"]["max_level"]:
                        done.add(i); continue
                    if any(t["kind"] == "hall" for t in tasks):
                        st["hall-busy"] += 1; continue
                    if hall_lv < 1:
                        st["hall-not-open"] += 1; continue
                    miss = [n for n in cfg["hall"]["requires"].get(str(hall_lv), []) if not have_open(n)]
                    if miss:
                        st["prereq:" + ",".join(miss)] += 1; continue
                    if len(open_tasks()) >= cfg["max_open"]:
                        st["cap"] += 1; continue
                    place("hall", "hall", cfg["hall"]["cost"][str(hall_lv + 1)], "hall -> level %d" % (hall_lv + 1)); done.add(i)
                elif len(tasks) >= cw_cap() and cfg["limit_scaffolds_to_workers"]:
                    st["no-builder"] += 1; continue
                elif len(open_tasks()) >= cfg["max_open"]:
                    st["cap"] += 1; continue
                elif kind == "build":
                    d = cfg["buildings"][typ]
                    if typ != "hall" and hall_lv < max(d["lv"], 1):
                        st["locked"] += 1; continue
                    place("build", typ, d["cost"], "build " + typ); done.add(i)
                else:
                    if not have_open(typ) or any(t["kind"] == "upgrade" and t["type"] == typ for t in tasks):
                        st["upgrade-n/a"] += 1; continue
                    place("upgrade", typ, cfg["upgrades"][typ]["cost"], "upgrade " + typ); done.add(i)
        if len(open_tasks()) >= cfg["max_open"]:
            cap_days += 1
        open_sum += len(open_tasks())

        # workers
        pool = people
        for b in blds:
            b["w"] = 0
        if rescue:
            for b in [b for b in blds if b["type"] == "farm"]:
                n = min(cfg["buildings"]["farm"]["capacity"], pool); b["w"] = n; pool -= n
        cw = min(cw_cap(), pool); pool -= cw; left = cw
        order = sorted(tasks, key=lambda t: t["kind"] != "hall")
        for t in tasks:
            t["w"] = 0
        for _ in range(cfg["max_workers_per_scaffold"]):
            for t in order:
                if left and not t["ready"] and t["w"] < cfg["max_workers_per_scaffold"]:
                    t["w"] += 1; left -= 1
        for b in blds:
            if b["type"] == "farm" and rescue:
                continue
            n = min(cfg["buildings"][b["type"]]["capacity"], pool); b["w"] += n; pool -= n

        # the day's income, paid in equal earn events
        raws = {}
        inc = {}
        for r in RES:
            raw = persona["mean"] if persona["sd"] == 0 else min(2.0, max(0.0, rnd.gauss(persona["mean"], persona["sd"])))
            raws[r] = raw
            p = min(raw, cfg["cap"])
            base = cfg["sources"][r]["base"]
            add, mult = building_bonus(cfg, blds, r)       # terrain adds and connection, see sim.py
            inc[r] = (base + add) * p * mult
        went_hungry = False
        to_scaffold = Counter(); to_stock = Counter(); pulled = Counter()
        for hour in range(24):
            if hour in EARN_HOURS:
                for r in RES:
                    amount = inc[r] / len(EARN_HOURS)
                    if r == "food" and "food" in cfg["reserve"]:
                        top = min(amount, max(0.0, food_need_hour() - wallet["food"]))
                        wallet["food"] += top; amount -= top; to_stock[r] += top
                    # water-filling by weight, capped by need
                    cand = [t for t in open_tasks() if t["need"].get(r, 0) > 1e-12]
                    share = {id(t): 0.0 for t in cand}
                    active = [t for t in cand if t["w"] + cfg["base_weight"] > 0]
                    rem = amount
                    while active and rem > 1e-12:
                        tw = sum(t["w"] + cfg["base_weight"] for t in active)
                        capped = [t for t in active if rem * (t["w"] + cfg["base_weight"]) / tw >= t["need"][r] - share[id(t)]]
                        if not capped:
                            for t in active:
                                share[id(t)] += rem * (t["w"] + cfg["base_weight"]) / tw
                            rem = 0
                            break
                        for t in capped:
                            give = t["need"][r] - share[id(t)]
                            share[id(t)] += give; rem -= give
                        active = [t for t in active if t not in capped]
                    for t in cand:
                        t["need"][r] -= share[id(t)]; to_scaffold[r] += share[id(t)]
                    wallet[r] += rem; to_stock[r] += rem
            # pull
            for r in RES:
                want = []
                for t in open_tasks():
                    if t["w"] > 0 and t["need"].get(r, 0) > 1e-12:
                        rate = cfg["pull"][r] / 24 * curve(cfg, t["w"])
                        want.append((t, min(t["need"][r], rate)))
                if want and avail(r) <= 1e-9:
                    starved[r] += len(want)
                total = sum(a for _, a in want)
                scale = min(1.0, avail(r) / total) if total > 0 else 0
                for t, a in want:
                    take = a * scale
                    t["need"][r] -= take; wallet[r] -= take; pulled[r] += take
            for t in open_tasks():
                if t["w"] == 0:
                    noworker_h += 1
                if all(v <= 1e-9 for v in t["need"].values()):
                    t["ready"] = True
                    say("   ! %s ready at %02d:00" % (t["label"], hour))
            idle_h += max(0, cw_cap() - len(open_tasks())) if hall_lv >= 1 else 0
            wallet["food"] -= food_need_hour()
            if wallet["food"] < 0:
                wallet["food"] = 0.0; went_hungry = True
        prev_hungry = went_hungry
        hungry += went_hungry
        say("   earned %s | to scaffolds %s | to stock %s | pulled %s" % (
            fmt(inc), fmt(to_scaffold), fmt(to_stock), fmt(pulled)))
        say("   stock %s%s | open %d" % (fmt(wallet), " (HUNGRY)" if went_hungry else "", len(open_tasks())))
    return {"mil": mil, "wallet": wallet, "people": people, "hungry": hungry, "rescue": rescue_days,
            "cap_days": cap_days, "open_avg": open_sum / cfg["days"], "starved": starved, "noworker_h": noworker_h,
            "idle_h": idle_h, "blocked": st, "hall": hall_lv}


def fmt(d):
    return " ".join("%s%.0f" % (r[0], d.get(r, 0)) for r in RES)


def avg(xs):
    return sum(xs) / len(xs) if xs else None


def main():
    cfg = load()
    if "--placement" in sys.argv:
        a = sys.argv[sys.argv.index("--placement") + 1:]
        cfg["placement"] = {"mode": a[0], "cover": float(a[1]), "connected": float(a[2])}
    if "--log" in sys.argv:
        a = sys.argv[sys.argv.index("--log") + 1:]
        lines = []
        run(cfg, cfg["players"][a[0]], cfg["templates"][a[1]], 1, lines)
        n = int(a[2]) if len(a) > 2 else 5
        out, d = [], 0
        for l in lines:
            if l.startswith("== day"):
                d += 1
            if d > n:
                break
            out.append(l)
        print("\n".join(out))
        return
    N = cfg["seeds"]
    print("days %d, seeds %d | pullPerDay %s, maxOpenScaffolds %d, base weight %s, reserve %s\n" % (
        cfg["days"], N, cfg["pull"], cfg["max_open"], cfg["base_weight"], cfg["reserve"]))
    h = "%-8s %-8s %-9s %-9s %-9s %-6s %-6s %-5s %-6s %-6s %-18s %s"
    print(h % ("player", "plan", "hall2 day", "hall3 day", "hall4 day", "hungry", "rescue", "open", "atCap", "noWkrH",
               "starved h f/w/s/g", "end stock f/w/s/g"))

    def d(rs, k):
        v = [r["mil"][k] for r in rs if k in r["mil"]]
        return "%4.1f(%d)" % (avg(v), len(v)) if v else "-"

    for pl, persona in cfg["players"].items():
        for tp, steps in cfg["templates"].items():
            rs = [run(cfg, persona, steps, s) for s in range(1, (1 if persona["sd"] == 0 else N) + 1)]
            w = {r: avg([x["wallet"][r] for x in rs]) for r in RES}
            sv = {r: avg([x["starved"][r] for x in rs]) for r in RES}
            print(h % (pl, tp, d(rs, "hall2"), d(rs, "hall3"), d(rs, "hall4"),
                       "%.0f" % avg([x["hungry"] for x in rs]), "%.0f" % avg([x["rescue"] for x in rs]),
                       "%.1f" % avg([x["open_avg"] for x in rs]), "%.0f" % avg([x["cap_days"] for x in rs]),
                       "%.0f" % avg([x["noworker_h"] for x in rs]),
                       "%d/%d/%d/%d" % (sv["food"], sv["wood"], sv["stone"], sv["gold"]),
                       "%d/%d/%d/%d" % (w["food"], w["wood"], w["stone"], w["gold"])))
    print("\n(n) = seeds that reached it. hungry/rescue/atCap in days per run; starved and noWkrH in scaffold-hours per run.")


main()
