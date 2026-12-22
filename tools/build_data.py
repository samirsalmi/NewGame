"""Writes the game's food data (data/chains.json, items.json, shops.json,
machines.json, prep.json, dishes.json) from the design plan's lists.

    python tools/build_data.py

The chains, shops and machines are listed below; the prep items and dishes are
read from tools/food/recipes.txt, a copy of the design plan's tables (Prep item
list and Dishes by machine). Numbers are the economy sheet's starting values.
Ids are the names in lower case with underscores ("Parmesan wedge" ->
parmesan_wedge). Sprites point at where tools/cut_sheet.py puts each picture.
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
GROWTH = 2.1

# chain id, name, shop, tier-1 value, items cheapest first
CHAINS = [
    ("fruit", "Fruit", "fruit_stall", 2, ["Watermelon", "Lemon", "Apple", "Banana", "Orange", "Strawberry", "Mango", "Raspberries"]),
    ("nuts", "Nuts", "fruit_stall", 3, ["Peanuts", "Almonds", "Walnuts", "Pistachios"]),
    ("vegetables", "Vegetables", "vegetable_stall", 2, ["Onion", "Potato", "Carrot", "Tomato", "Cabbage", "Pumpkin", "Bell pepper", "Asparagus"]),
    ("herbs", "Herbs", "vegetable_stall", 3, ["Parsley", "Mint", "Basil", "Rosemary"]),
    ("milk_and_cheese", "Milk and cheese", "dairy", 3, ["Milk", "Yogurt", "Cream", "Butter", "Cheddar", "Mozzarella", "Parmesan wedge"]),
    ("fresh_cheese", "Fresh cheese", "dairy", 4, ["Cream cheese", "Feta", "Ricotta", "Goat cheese", "Brie"]),
    ("pantry", "Pantry", "grocer", 3, ["Salt", "Flour", "Sugar", "Rice", "Pasta", "Olive oil", "Honey"]),
    ("spices", "Spices", "grocer", 5, ["Garlic", "Black pepper", "Cinnamon", "Vanilla", "Saffron"]),
    ("coffee", "Coffee and cocoa", "cafe", 10, ["Coffee beans", "Cocoa powder", "Bag of beans", "Ground coffee", "Coffee tin"]),
    ("tea", "Tea", "cafe", 10, ["Tea leaves", "Green tea", "Black tea", "Matcha"]),
    ("red_meat", "Red meat", "butcher", 15, ["Beef mince", "Beef strips", "Lamb shoulder", "Beef ribs", "Leg of lamb", "Sirloin steak", "Rack of lamb"]),
    ("poultry", "Eggs and poultry", "butcher", 4, ["Egg", "Drumstick", "Chicken breast", "Whole chicken", "Turkey", "Duck"]),
    ("fish", "Fish", "fishmonger", 20, ["Sardine", "Mackerel", "Cod", "Sea bass", "Salmon", "Tuna steak"]),
    ("seafood", "Seafood", "fishmonger", 18, ["Mussels", "Squid", "Shrimp", "Scallops", "Lobster"]),
]

# Pictures that were drawn before the new food list, kept where they are.
OLD_SPRITES = {
    "watermelon": "items/fruit/t1_watermelon.png", "lemon": "items/fruit/t2_lemon.png",
    "apple": "items/fruit/t3_apple.png", "banana": "items/fruit/t4_banana.png",
    "orange": "items/fruit/t5_orange.png", "strawberry": "items/fruit/t6_strawberry.png",
    "mango": "items/fruit/t7_mango.png", "raspberries": "items/fruit/t8_raspberries.png",
    "onion": "items/vegetables/t1_onion.png", "carrot": "items/vegetables/t2_carrot.png",
    "cabbage": "items/vegetables/t3_cabbage.png", "pumpkin": "items/vegetables/t4_pumpkin.png",
    "tomato": "items/vegetables/t5_tomato.png", "bell_pepper": "items/vegetables/t6_bell_pepper.png",
    "asparagus": "items/vegetables/t8_asparagus.png", "potato": "items/vegetables/potato.png",
    "milk": "items/milk/t1_milk.png", "cream": "items/milk/t3_cream.png", "butter": "items/milk/t4_butter.png",
    "egg": "items/poultry/t1_egg.png", "honey": "items/spices_and_pantry/t6_honey.png",
    "flour": "items/pantry/flour.png",
    # dishes and prep items
    "carrot_and_apple_salad": "dishes/carrot_and_apple_salad.png",
    "lemon_slaw": "dishes/cabbage_and_lemon_slaw.png",
    "tomato_salsa": "dishes/fresh_tomato_salsa.png",
    "yogurt_fruit_bowl": "dishes/yogurt_fruit_bowl.png",
    "vegetable_soup": "dishes/vegetable_soup.png",
    "bread_loaf": "dishes/bread_loaf.png",
    "chocolate_cake": "dishes/chocolate_cake.png",
    "strawberry_tart": "dishes/strawberry_tart.png",
    "strawberry_cream_cake": "dishes/strawberry_cream_cake.png",
    "bread_dough": "prep/bread_dough.png",
    "soup_vegetables": "prep/soup_vegetables.png",
}

# shop id, name, short name, player level, main chain, side chain
SHOPS = [
    ("fruit_stall", "Fruit stall", "Fruit", 1, "fruit", "nuts"),
    ("vegetable_stall", "Vegetable stall", "Vegetables", 1, "vegetables", "herbs"),
    ("butcher", "Butcher", "Butcher", 6, "red_meat", "poultry"),
    ("dairy", "Dairy", "Dairy", 13, "milk_and_cheese", "fresh_cheese"),
    ("grocer", "Grocer", "Grocer", 22, "pantry", "spices"),
    ("fishmonger", "Fishmonger", "Fish", 42, "fish", "seafood"),
    ("cafe", "Café supplier", "Café", 51, "coffee", "tea"),
]

# machine id, name, first copy coins, pace, shortest time (s), first part,
# second part, second part bolts. A station opens at the player level of its
# first recipe; the level before and that level each give 2 first parts.
MACHINES = [
    ("cutting_board", "Cutting board", 100, 1.0, 0, "Wood round", "Rough board", 2),
    ("salad_bowl", "Salad bowl", 100, 1.0, 10, "Wood block", "Bowl blank", 2),
    ("stove", "Stove", 400, 1.2, 20, "Iron plate", "Burner ring", 3),
    ("grill", "Grill", 800, 1.2, 60, "Iron bars", "Grill grate", 4),
    ("mixing_bowl", "Mixing bowl", 1000, 1.0, 0, "Clay lump", "Glazed bowl", 4),
    ("fryer", "Fryer", 1500, 0.8, 15, "Wire basket", "Fryer tank", 5),
    ("oven", "Oven", 2000, 2.0, 120, "Bricks", "Brick dome", 6),
    ("coffee_machine", "Coffee machine", 2500, 0.6, 5, "Steel sheet", "Boiler", 7),
    ("juicer", "Juicer", 2500, 0.8, 5, "Gears", "Motor base", 7),
    ("ice_cream_maker", "Ice cream maker", 6000, 1.5, 60, "Ice cubes", "Churn tub", 10),
    ("wok", "Wok", 8000, 1.0, 10, "Wok blank", "Gas ring", 11),
    ("pasta_maker", "Pasta maker", 10000, 1.2, 30, "Steel rollers", "Hand crank", 12),
    ("smoker", "Smoker", 14000, 2.0, 300, "Smoker barrel", "Smoker chimney", 13),
    ("steamer", "Steamer", 18000, 1.0, 30, "Bamboo ring", "Bamboo lid", 14),
]

# Bolt prices for station parts and ready stations, times the list above
# (raised in the Dec 22 balance pass: bolts were too cheap).
BOLT_SCALE = 3

# Dishes a customer can add to a main dish in a double order.
DRINKS = {"watermelon_mint_juice", "apple_juice", "apple_and_carrot_juice", "orange_juice", "banana_milkshake",
          "lemonade", "strawberry_smoothie", "mango_lassi", "raspberry_and_mango_smoothie", "strawberry_milkshake",
          "espresso", "cup_of_tea", "cappuccino", "mint_tea", "hot_chocolate", "matcha_latte", "vanilla_latte",
          "iced_coffee", "iced_tea"}
DESSERTS = {"fruit_salad", "yogurt_fruit_bowl", "pancakes", "sugar_doughnuts", "apple_fritters", "butter_cookies",
            "cinnamon_rolls", "apple_pie", "cheesecake", "strawberry_tart", "strawberry_cream_cake", "chocolate_cake",
            "vanilla_ice_cream", "strawberry_ice_cream", "mango_sorbet", "chocolate_ice_cream", "pistachio_ice_cream",
            "banana_split", "rice_pudding", "creme_caramel", "chocolate_mousse", "baklava", "tiramisu",
            "mango_sticky_rice"}
STALL_SPRITES = {"fruit_stall": "ui/juice/shop_stall.png", "vegetable_stall": "shops/vegetable_stall.png"}
MACHINE_SPRITES = {"cutting_board": "stations/cutting_board.png", "oven": "stations/oven.png",
                   "stove": "machines/stove.png", "mixing_bowl": "machines/mixing_bowl.png"}


def slug(name):
    return re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")


def seconds(text):
    total = 0
    for amount, unit in re.findall(r"(\d+)\s*(h|min|s)\b", text):
        total += int(amount) * {"h": 3600, "min": 60, "s": 1}[unit]
    return total


def main():
    chains, items = [], []
    for cid, name, shop, value, names in CHAINS:
        chains.append({"id": cid, "name": name, "shop": shop, "tier1_value": value, "tiers": len(names)})
        for t, item_name in enumerate(names, 1):
            iid = slug(item_name)
            items.append({"id": iid, "name": item_name, "chain": cid, "tier": t,
                          "value": round(value * GROWTH ** (t - 1), 2),
                          "sprite": OLD_SPRITES.get(iid, f"items/{cid}/{iid}.png")})
    value_of = {i["id"]: i["value"] for i in items}

    shops = [{"id": s, "name": n, "short_name": sn, "unlock_level": lv, "chains": [main, side],
              "main_chain": main, "side_chain": side, "sprite": STALL_SPRITES.get(s, f"shops/{s}.png")}
             for s, n, sn, lv, main, side in SHOPS]

    machines = []
    for mid, name, price, pace, shortest, p1, p2, bolts in MACHINES:
        lv = 1
        machines.append({
            "id": mid, "name": name, "unlock_level": lv, "price": price, "pace": pace, "shortest": shortest,
            "parts": [
                {"id": slug(p1), "name": p1, "coins": price // 4, "sprite": f"parts/{slug(p1)}.png"},
                {"id": slug(p2), "name": p2, "bolts": bolts * BOLT_SCALE, "sprite": f"parts/{slug(p2)}.png"},
            ],
            "ready_bolts": bolts * 2 * BOLT_SCALE,
            "sprite": MACHINE_SPRITES.get(mid, f"machines/{mid}.png"),
        })
    machine_id = {m["name"]: m["id"] for m in machines}

    prep, dishes = [], []
    section = None
    machine = None
    for line in (ROOT / "tools" / "food" / "recipes.txt").read_text().splitlines():
        line = line.strip()
        if line.startswith("Prep item list"):
            section = "prep"
            continue
        if line.startswith("Dishes ("):
            section = "dishes"
            continue
        if section == "dishes" and line in machine_id:
            machine = machine_id[line]
            continue
        cols = [c.strip() for c in line.split("|")]
        if len(cols) < 6 or cols[0] in ("Prep item", "Dish"):
            continue
        if section == "prep":
            name, mach, ings, ml, pl, time = cols[:6]
            pid = slug(name)
            ingredients = [slug(x) for x in ings.split(",")]
            prep.append({"id": pid, "name": name, "machine": machine_id[mach], "ingredients": ingredients,
                         "machine_level": int(ml), "unlock_level": int(pl), "seconds": seconds(time),
                         "sprite": OLD_SPRITES.get(pid, f"prep/{pid}.png")})
        else:
            name, ings, ml, pl, time, price = cols[:6]
            did = slug(name)
            ingredients = [slug(x) for x in ings.split("+")]
            dishes.append({"id": did, "name": name, "machine": machine, "ingredients": ingredients,
                           "machine_level": int(ml), "unlock_level": int(pl), "seconds": seconds(time),
                           "price": int(price.replace(",", "")),
                           "course": "drink" if did in DRINKS else ("dessert" if did in DESSERTS else "main"),
                           "sprite": OLD_SPRITES.get(did, f"dishes/{did}.png")})
    for m in machines:
        levels = [r["unlock_level"] for r in prep + dishes if r["machine"] == m["id"]]
        m["unlock_level"] = min(levels) if levels else 1
    machines.sort(key=lambda m: (m["unlock_level"], m["price"]))
    for p in prep:
        p["value"] = round(sum(value_of[i] for i in p["ingredients"]), 2)
        value_of[p["id"]] = p["value"]

    known = set(value_of) | {d["id"] for d in dishes}
    for d in prep + dishes:
        for i in d["ingredients"]:
            assert i in value_of, f"{d['name']}: unknown ingredient {i}"
    ids = [x["id"] for x in items + prep + dishes]
    assert len(ids) == len(set(ids)), "an id is used twice"
    assert len(known) == len(ids)

    for name, data in [("chains", chains), ("items", items), ("shops", shops), ("machines", machines),
                       ("prep", prep), ("dishes", dishes)]:
        (DATA / f"{name}.json").write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    print(f"{len(chains)} chains, {len(items)} items, {len(shops)} shops, {len(machines)} machines, "
          f"{len(prep)} prep items, {len(dishes)} dishes")


if __name__ == "__main__":
    main()
