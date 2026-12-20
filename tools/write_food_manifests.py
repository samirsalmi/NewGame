"""Writes the cutting manifests for the 7 food picture sheets (6 x 4 each) in
assets/source_sheets/food_*.json, from the cell order in the sheet prompts and
the sprite paths in data/. Then run tools/cut_sheet.py on them.

    python tools/write_food_manifests.py
    python tools/cut_sheet.py assets/source_sheets/food_*.json
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SHEETS = ROOT / "assets" / "source_sheets"
UI = {"icon_bolt": "ui/juice/icon_bolt.png", "button_market": "ui/juice/button_market.png",
      "button_workshop": "ui/juice/button_workshop.png"}

CELLS = {
    "food_1_nuts_herbs_dairy_pantry": """peanuts almonds walnuts pistachios parsley mint
        basil rosemary yogurt cheddar mozzarella parmesan_wedge
        egg_box egg_crate salt sugar rice pasta
        olive_oil garlic black_pepper cinnamon vanilla saffron""",
    "food_2_cafe_meat_icons": """coffee_beans cocoa_powder bag_of_beans ground_coffee coffee_tin tea_leaves
        green_tea black_tea matcha beef_mince beef_strips lamb_shoulder
        beef_ribs leg_of_lamb sirloin_steak rack_of_lamb drumstick chicken_breast
        whole_chicken turkey duck icon_bolt button_market button_workshop""",
    "food_3_fish_seafood_prep": """sardine mackerel cod sea_bass salmon tuna_steak
        mussels squid shrimp scallops lobster carrot_and_apple_sticks
        slaw_mix fruit_chunks potato_wedges salsa_mix skewer_vegetables burger_toppings
        lamb_cubes pancake_batter whipped_cream cookie_dough cake_batter frying_batter""",
    "food_4_prep_juices_stove": """burger_mix ice_cream_base fruit_salad caprese_salad apple_juice apple_and_carrot_juice
        orange_juice banana_milkshake lemonade strawberry_smoothie mango_lassi raspberry_and_mango_smoothie
        omelette pumpkin_soup mashed_potatoes pancakes pasta_pomodoro mac_and_cheese
        saffron_risotto chicken_soup beef_stew scallops_in_garlic_cream seafood_paella espresso""",
    "food_5_drinks_oven_fryer": """cup_of_tea cappuccino mint_tea hot_chocolate matcha_latte vanilla_latte
        roast_potatoes butter_cookies margherita_pizza apple_pie cinnamon_rolls roast_chicken
        lasagne roast_turkey roast_leg_of_lamb baked_salmon french_fries onion_rings
        sugar_doughnuts apple_fritters fried_chicken fried_calamari fish_and_chips grilled_vegetables""",
    "food_6_grill_icecream_machines": """cheeseburger chicken_skewers lamb_kebabs herb_steak bbq_beef_ribs grilled_rack_of_lamb
        grilled_sardines grilled_sea_bass grilled_lobster vanilla_ice_cream strawberry_ice_cream mango_sorbet
        chocolate_ice_cream pistachio_ice_cream banana_split salad_bowl juicer coffee_machine
        fryer grill ice_cream_maker dairy grocer cafe""",
    "food_7_stalls_parts": """butcher fishmonger planks stall_frame wood_round rough_board
        wood_block bowl_blank gears motor_base iron_plate burner_ring
        clay_lump glazed_bowl bricks brick_dome steel_sheet boiler
        wire_basket fryer_tank iron_bars grill_grate ice_cubes churn_tub""",
}


def sprites():
    out = dict(UI)
    data = ROOT / "data"
    for name in ("items", "prep", "dishes", "shops", "machines"):
        for entry in json.loads((data / f"{name}.json").read_text()):
            out[entry["id"]] = entry["sprite"]
            for part in entry.get("parts", []):
                out[part["id"]] = part["sprite"]
    out["planks"] = "parts/planks.png"
    out["stall_frame"] = "parts/stall_frame.png"
    return out


def main():
    paths = sprites()
    for sheet, cells in CELLS.items():
        ids = cells.split()
        assert len(ids) == 24, sheet
        items = [{"dest": paths[i]} for i in ids]
        (SHEETS / f"{sheet}.json").write_text(json.dumps({"grid": [6, 4], "items": items}, indent=1) + "\n")
    print("wrote", len(CELLS), "manifests")


if __name__ == "__main__":
    main()
