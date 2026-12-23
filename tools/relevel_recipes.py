"""Spreads the recipes over levels 1 to 100 (then stretched by 1.5 to level 150, by hand, Dec 21) and adds the new recipes.

Reads tools/food/recipes.txt, adds NEW_PREP and NEW_DISHES, gives every recipe
a player level (no earlier than its station, its stalls and its prep items
allow, about one new dish a level), and writes the file back. Run
tools/build_data.py afterwards.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import build_data as bd  # noqa: E402

# The level each station opens at (its first recipe's level).
STATIONS = {"Cutting board": 1, "Salad bowl": 1, "Stove": 3, "Grill": 7, "Juicer": 12, "Mixing bowl": 16,
            "Fryer": 20, "Oven": 26, "Coffee machine": 34, "Ice cream maker": 44, "Wok": 56,
            "Pasta maker": 66, "Smoker": 78, "Steamer": 90}
FIXED = {"Carrot and apple salad": 1, "Lemon slaw": 2}   # the guide's dishes stay put

NEW_PREP = [  # name, machine, ingredients, time
    ("Tomato sauce", "Stove", "Tomato, Garlic, Olive oil", "1 min"),
    ("Burger bun", "Oven", "Bread dough, Egg", "2 min"),
    ("Tortilla", "Stove", "Flour, Olive oil, Salt", "30 s"),
    ("Custard", "Stove", "Milk, Egg, Sugar", "1 min"),
    ("Caramel", "Stove", "Sugar, Butter", "45 s"),
    ("Pesto", "Mixing bowl", "Basil, Olive oil, Parmesan wedge", "30 s"),
    ("Steamed rice", "Stove", "Rice, Salt", "1 min"),
    ("Fresh pasta", "Pasta maker", "Flour, Egg", "1 min"),
    ("Noodles", "Pasta maker", "Flour, Salt", "1 min"),
    ("Dumpling wrapper", "Pasta maker", "Flour, Egg, Salt", "1 min"),
    ("Smoked mackerel", "Smoker", "Mackerel, Salt", "10 min"),
]
# Where each new dish sits (its level, or later if what it needs opens later).
NEW_AT = {"Watermelon mint juice": 13, "Shakshuka": 9, "Rice pudding": 17, "Meatballs in tomato sauce": 19,
          "Spaghetti bolognese": 22, "Beef burrito": 24, "Chicken tacos": 21, "Chicken burger": 30,
          "Fish tacos": 33, "Creme caramel": 31, "Strawberry milkshake": 18, "Iced coffee": 41, "Iced tea": 40,
          "Chocolate mousse": 39, "Baklava": 47, "Tiramisu": 52, "Egg fried rice": 56, "Vegetable stir fry": 58,
          "Beef stir fry": 61, "Sweet and sour chicken": 63, "Honey glazed duck": 69, "Shrimp noodles": 73,
          "Pesto pasta": 66, "Pasta alfredo": 67, "Ricotta ravioli": 71, "Seafood linguine": 75,
          "Smoked drumsticks": 78, "Smoked salmon": 80, "Smoked lamb shoulder": 83, "Smoked mackerel salad": 85,
          "BBQ beef burger": 87, "Vegetable dumplings": 90, "Shrimp dumplings": 91, "Chicken bao buns": 93,
          "Steamed sea bass": 94, "Mango sticky rice": 96, "Lobster dumplings": 98, "Royal seafood platter": 100}
# Where each station opened before, to stretch its old dishes over the new levels.
OLD_OPEN = {"Salad bowl": 1, "Stove": 3, "Grill": 6, "Mixing bowl": 9, "Fryer": 13, "Oven": 17,
            "Coffee machine": 21, "Juicer": 25, "Ice cream maker": 32}
STRETCH = 1.4

NEW_DISHES = [  # name, machine, ingredients
    ("Watermelon mint juice", "Juicer", "Watermelon + Mint"),
    ("Shakshuka", "Stove", "Egg + Tomato + Bell pepper + Onion"),
    ("Rice pudding", "Stove", "Rice + Milk + Sugar + Cinnamon"),
    ("Meatballs in tomato sauce", "Stove", "Burger mix + Tomato sauce"),
    ("Spaghetti bolognese", "Stove", "Pasta + Beef mince + Tomato sauce"),
    ("Beef burrito", "Stove", "Tortilla + Beef mince + Steamed rice + Cheddar"),
    ("Chicken tacos", "Grill", "Tortilla + Chicken breast + Salsa mix"),
    ("Chicken burger", "Grill", "Burger bun + Chicken breast + Burger toppings"),
    ("Fish tacos", "Fryer", "Tortilla + Cod + Frying batter + Cabbage"),
    ("Creme caramel", "Oven", "Custard + Caramel"),
    ("Strawberry milkshake", "Juicer", "Strawberry + Milk + Vanilla"),
    ("Iced coffee", "Coffee machine", "Ground coffee + Milk + Sugar"),
    ("Iced tea", "Coffee machine", "Black tea + Lemon + Mint"),
    ("Chocolate mousse", "Mixing bowl", "Cream + Cocoa powder + Egg"),
    ("Baklava", "Oven", "Cookie dough + Walnuts + Pistachios + Honey"),
    ("Tiramisu", "Mixing bowl", "Ground coffee + Cream cheese + Cocoa powder + Whipped cream"),
    ("Egg fried rice", "Wok", "Steamed rice + Egg + Onion"),
    ("Vegetable stir fry", "Wok", "Skewer vegetables + Garlic + Olive oil"),
    ("Beef stir fry", "Wok", "Beef strips + Bell pepper + Garlic"),
    ("Sweet and sour chicken", "Wok", "Chicken breast + Frying batter + Honey + Bell pepper"),
    ("Honey glazed duck", "Wok", "Duck + Honey + Steamed rice"),
    ("Shrimp noodles", "Wok", "Noodles + Shrimp + Garlic"),
    ("Pasta alfredo", "Stove", "Fresh pasta + Cream + Parmesan wedge + Butter"),
    ("Pesto pasta", "Stove", "Fresh pasta + Pesto"),
    ("Ricotta ravioli", "Stove", "Fresh pasta + Ricotta + Tomato sauce"),
    ("Seafood linguine", "Stove", "Fresh pasta + Shrimp + Mussels + Garlic"),
    ("Smoked salmon", "Smoker", "Salmon + Salt + Black pepper"),
    ("Smoked drumsticks", "Smoker", "Drumstick + Honey + Black pepper"),
    ("Smoked lamb shoulder", "Smoker", "Lamb shoulder + Rosemary + Garlic"),
    ("Smoked mackerel salad", "Salad bowl", "Smoked mackerel + Cabbage + Potato wedges + Lemon"),
    ("BBQ beef burger", "Smoker", "Burger bun + Burger mix + Honey"),
    ("Shrimp dumplings", "Steamer", "Dumpling wrapper + Shrimp + Garlic"),
    ("Vegetable dumplings", "Steamer", "Dumpling wrapper + Cabbage + Carrot"),
    ("Chicken bao buns", "Steamer", "Bread dough + Chicken breast + Honey"),
    ("Steamed sea bass", "Steamer", "Sea bass + Garlic + Lemon"),
    ("Mango sticky rice", "Steamer", "Steamed rice + Mango + Cream"),
    ("Lobster dumplings", "Steamer", "Dumpling wrapper + Lobster + Butter"),
    ("Royal seafood platter", "Steamer", "Lobster + Scallops + Shrimp + Mussels"),
]
CHANGED = {"Lamb kebabs": "Lamb cubes + Parsley"}   # the grill's first dish, before the Dairy opens


def fmt_time(sec):
    sec = int(sec)
    if sec >= 3600:
        h, m = divmod(sec // 60, 60)
        return f"{h} h" + (f" {m} min" if m else "")
    if sec >= 60:
        m, s = divmod(sec, 60)
        return f"{m} min" + (f" {s} s" if s else "")
    return f"{max(5, sec)} s"


def main():
    item_shop = {}
    shop_level = {s[0]: s[3] for s in bd.SHOPS}
    chain_shop = {c[0]: c[2] for c in bd.CHAINS}
    item_value = {}
    for cid, _name, shop, value, names in bd.CHAINS:
        for t, n in enumerate(names, 1):
            item_shop[bd.slug(n)] = shop
            item_value[bd.slug(n)] = value * bd.GROWTH ** (t - 1)

    path = ROOT / "tools" / "food" / "recipes.txt"
    lines = path.read_text().splitlines()
    prep, dishes = [], []
    section, machine, rest_at = None, None, len(lines)
    for k, raw in enumerate(lines):
        line = raw.strip()
        if line.startswith("## "):
            rest_at = k
            break
        if line.startswith("Prep item list"):
            section = "prep"; continue
        if line.startswith("Dishes ("):
            section = "dishes"; continue
        if section == "dishes" and line in STATIONS:
            machine = line; continue
        cols = [c.strip() for c in line.split("|")]
        if len(cols) < 6 or cols[0] in ("Prep item", "Dish"):
            continue
        if section == "prep":
            prep.append({"name": cols[0], "machine": cols[1], "ings": [x.strip() for x in cols[2].split(",")],
                         "ml": int(cols[3]), "time": cols[5]})
        else:
            dishes.append({"name": cols[0], "machine": machine, "ings": [x.strip() for x in cols[1].split("+")],
                           "ml": int(cols[2]), "old": int(cols[3]), "time": cols[4], "price": cols[5]})
    have = {r["name"] for r in prep + dishes}
    if any(name in have for name, *_ in NEW_DISHES):
        # The levels were already spread; running again would stretch them twice.
        print("recipes.txt is already re-levelled; nothing to do")
        return
    for name, mach, ings, time in NEW_PREP:
        if name in have:
            continue
        prep.append({"name": name, "machine": mach, "ings": [x.strip() for x in ings.split(",")], "ml": 1, "time": time})
    for name, mach, ings in NEW_DISHES:
        if name in have:
            continue
        dishes.append({"name": name, "machine": mach, "ings": [x.strip() for x in ings.split("+")], "ml": 0,
                       "old": 999, "time": "", "price": ""})
    for d in dishes:
        if d["name"] in CHANGED:
            d["ings"] = [x.strip() for x in CHANGED[d["name"]].split("+")]

    prep_level, prep_value = {}, {}

    def dep(r):
        lv = STATIONS[r["machine"]]
        for i in r["ings"]:
            s = bd.slug(i)
            lv = max(lv, shop_level[item_shop[s]] if s in item_shop else prep_level[s])
        return lv

    def value(r):
        return sum(item_value[bd.slug(i)] if bd.slug(i) in item_shop else prep_value[bd.slug(i)] for i in r["ings"])

    for _ in range(3):   # prep may use prep
        for p in prep:
            try:
                prep_level[bd.slug(p["name"])] = dep(p)
                prep_value[bd.slug(p["name"])] = value(p)
            except KeyError:
                pass
    for p in prep:
        p["level"] = prep_level[bd.slug(p["name"])]
    for d in dishes:
        d["dep"] = dep(d)
        if not d["price"]:
            d["price"] = f"{int(round(value(d) * 3.75)):,}"
            d["time"] = fmt_time(20 * (int(d['price'].replace(',', '')) / 100) ** 1.3)

    # Old dishes keep their order within their station, stretched over the
    # new levels from the station's new opening; new dishes go where NEW_AT
    # says. Never before what a dish needs is open.
    for d in dishes:
        if d["name"] in NEW_AT:
            target = NEW_AT[d["name"]]
        else:
            m = d["machine"]
            target = STATIONS[m] + (d["old"] - OLD_OPEN[m]) * STRETCH
        d["level"] = FIXED.get(d["name"], min(100, max(d["dep"], int(round(target)))))
    # Smooth: where a level has several new dishes and one of the next 3
    # levels has none, the dearest moves up to it.
    for lv in range(1, 100):
        here = [d for d in dishes if d["level"] == lv and d["name"] not in FIXED]
        while len(here) > 1:
            free = [x for x in range(lv + 1, min(100, lv + 3) + 1) if not any(d["level"] == x for d in dishes)]
            if not free:
                break
            d = max(here, key=lambda d: int(d["price"].replace(",", "")))
            d["level"] = free[0]
            here.remove(d)
    # Each station opens with a dish (or prep item) at its own level.
    for mach, lv in STATIONS.items():
        own = [r for r in dishes + prep if r["machine"] == mach]
        if own and min(r["level"] for r in own) > lv:
            fits = [d for d in dishes if d["machine"] == mach and d["dep"] <= lv]
            if fits:
                min(fits, key=lambda d: int(d["price"].replace(",", "")))["level"] = lv
    # A prep item shows up with the first dish (or prep item) that uses it.
    for _ in range(3):
        for p in prep:
            ps = bd.slug(p["name"])
            users = [r["level"] for r in dishes + prep if r is not p and ps in [bd.slug(i) for i in r["ings"]]]
            if users:
                p["level"] = max(p["level"], min(prep_level[ps], min(users)))
                p["level"] = max(prep_level[ps], min(users))
    # (a station opened by a prep item opens with it)
    for d in dishes:
        if d["ml"] == 0:
            d["ml"] = min(5, 1 + (d["level"] - STATIONS[d["machine"]]) // 15)

    out = [f"Prep item list ({len(prep)})",
           "Prep item | Machine | Ingredients | Machine level | Player level | Time at level 1"]
    for p in sorted(prep, key=lambda p: (list(STATIONS).index(p["machine"]), p["level"])):
        out.append(f"{p['name']} | {p['machine']} | {', '.join(p['ings'])} | {p['ml']} | {p['level']} | {p['time']}")
    out += ["", f"Dishes ({len(dishes)}), by machine. Prep items are in italics."]
    for mach in STATIONS:
        own = sorted([d for d in dishes if d["machine"] == mach], key=lambda d: d["level"])
        if not own:
            continue
        out += [mach, "Dish | Ingredients | Machine level | Player level | Time at level 1 | Price"]
        for d in own:
            out.append(f"{d['name']} | {' + '.join(d['ings'])} | {d['ml']} | {d['level']} | {d['time']} | {d['price']}")
        out.append("")
    path.write_text("\n".join(out + lines[rest_at:]) + "\n")
    per = {}
    for d in dishes:
        per[d["level"]] = per.get(d["level"], 0) + 1
    print(len(prep), "prep,", len(dishes), "dishes; levels with no new dish:",
          [lv for lv in range(1, 101) if lv not in per])


if __name__ == "__main__":
    main()
