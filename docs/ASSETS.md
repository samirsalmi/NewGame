# Adding art

Every picture in the game comes from an AI-generated sheet. Sheets are never edited by hand: a script cuts them into separate sprites, so any sheet can be re-cut at any time.

## Steps

1. Put the sheet in `assets/source_sheets/`, for example `fruit_veg_1.png`. PNG, JPG or WEBP.
2. Next to it, write `fruit_veg_1.json` listing where each cell goes, left to right, top to bottom:

   ```json
   {
     "grid": [4, 4],
     "items": [
       {"dest": "items/fruit/t1_watermelon.png"},
       {"dest": "items/fruit/t2_lemon.png"},
       null
     ]
   }
   ```

   `null` skips a cell. Add `"group": "<name>"` to items that must keep their size relative to each other (one shared scale), and `"align": "bottom"` to stand them on one baseline (crop growth stages).
3. Run `python tools/cut_sheet.py` (or pass one manifest path to cut just that sheet).
4. Run `python tools/asset_status.py` to update `docs/ASSET_STATUS.md`.

Install the tools once with `pip install -r requirements-tools.txt`.

## Where sprites go

The sprite path for every item, dish, shop and station is already set in `data/*.json`. Use exactly that path as `dest`, and the game picks it up.

| Kind | Path |
|---|---|
| Food item | `items/<chain>/t<tier>_<name>.png`, e.g. `items/vegetables/t6_bell_pepper.png` |
| Dish | `dishes/<dish>.png`, e.g. `dishes/carrot_and_apple_salad.png` |
| Shop | `shops/<shop>.png`, e.g. `shops/greengrocer.png` |
| Station | `stations/<station>.png`, e.g. `stations/juicer.png` |
| UI | `ui/<name>.png`, e.g. `ui/icon_coin.png`, `ui/button_primary.png` |

## Rules for new sheets

- Same light from the top left, same soft outline and gloss as the existing sprites.
- Plain white or transparent background, one item per cell, centred, with space between items. Nothing touching the cell edges, no text.
- A plain background is removed automatically from the sheet's edges inwards, so white highlights inside an item stay.
- Items in a chain grow a little in size and richness with each tier.
