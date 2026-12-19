# NewGame

A casual merge-and-cook game for Android, built in Godot 4. Customers come into the shop and ask for food; the player buys ingredients from shops, merges them up their chains, cooks dishes at stations and serves them. A farm comes later.

- Design plan: https://claude.ai/artifact/Hhmriimkt1Fvsjg5hvo27a
- Economy sheet: https://claude.ai/artifact/H3WUa9hdMVo8xKhg65UVpb
- Execution plan: https://claude.ai/artifact/DKPmi2WW3H5gLdYQMtaM7r

## Play the first version

1. Install [Godot 4.3 or later](https://godotengine.org/download) (the standard build, no .NET needed).
2. Open Godot, choose **Import**, and pick this folder's `project.godot`. The first open takes a moment while Godot imports the pictures.
3. Press **F5** (or the play button). The game opens in a phone-shaped window; the mouse stands in for your finger.

To try it on an Android phone, use **Project > Export** with an Android preset. In the preset's **Resources** tab, add `data/*.json` to "Filters to export non-resource files", or the game won't find its data.

## What's in v1

The first playable version covers levels 1 to 9 of the execution plan, with the art that's already done: the fruit and vegetable stalls with their chains, the cutting board and its four salads.

- **Board:** 7 × 9 cells, 49 open at the start. Drag an item onto an empty cell to move it, onto an identical item to merge them into the next tier, or onto a different item to swap. Top-tier items and dishes don't merge. Tap an item to select it: gold brackets go round it and the ribbon under the board shows what it merges into in pictures (item + item = next; for a dish, ingredients > cutting board > dish). The full card adds the whole chain. Tap it again (or the ribbon) for its full card.
- **Fruit stall and Vegetable stall:** tap the Fruit stall for a random fruit, or the Vegetable stall for a random vegetable (3 coins and 1 energy; one free tap every 4 hours, shared by both stalls). The dock shows one stall at a time: swipe it up or down to switch (dots beside it show which one is showing). They use the same market stall picture for now, with a watermelon or onion badge to tell them apart. The price pill shows a coin and energy with their numbers, or a tap finger when the tap is free. The item lands in the empty cell nearest the shop. Long press for the chain and drop chances. Saves from before the split turn the Greengrocer into both stalls.
- **Cutting board:** one board in the dock that you drag ingredients straight onto, one per chain. What's on it lies on its picture. When the ingredients match an unlocked recipe the dish appears on the board at once; combinations that aren't a recipe are refused with a short message. Tap the board to open it: each ingredient shows in its own slot with a small put-back arrow (tap it to put it back on the board), an empty slot shows a faded picture of what goes there, and the recipe book button lists every recipe as pictures (ingredients = dish, ticked when you have them, price or lock and level). A red badge counts the recipes you could make now.
- **Customers:** 6 orders at a time, in a row you drag sideways to see them all. Each asks for one item from tier 2 up, or a dish, more often dishes as you level. Drag what they want onto them to get paid (150% of an item's value, or the dish's price) and earn XP. Their price sits on a small cream pill with the coin in its round end. Tap X to send one away; someone new arrives 3 to 5 seconds later. At least one order can always be filled from the board or with one more merge. A green tick marks items a customer wants.
- **Dock:** below the board, from left to right: one stall, one station (the cutting board; more stations will swipe up or down the same way, `scripts/dock_carousel.gd`), then the compost bin.
- **Compost bin:** last in the dock below the board. Drag items you don't need onto it; nothing on the board is ever sold. Each item fills the bar (higher tiers more, dishes 40), a full bar makes a bag of compost, and tapping the bin sells the bags for 20 coins each until the farm is built. The numbers are in `data/rules.json` (`compost_*`).
- **Organize:** the basket beside the info ribbon lines items up in reading order, matching items side by side (each chain together, highest tier first, dishes last). Nothing is merged or lost.
- **Levels:** XP from orders. Each level gives 20 energy and some coins; new recipes at 3, 5 and 8, extra board cells for sale from level 5.
- **Energy:** up to 100, +1 every 2 minutes, also while the game is closed. Packs of 20 in the store cost 50 coins, doubling with each pack bought the same day.
- **Top bar:** the level shield sits on the left end of the XP bar, then the coins and energy pills (each icon centred in the pill's round end, a green plus opens the store) and the honey-wood menu button (`scripts/menu_button.gd`).
- **Panels:** every panel that opens (item cards, the cutting board, recipes, store, menu, level up) uses the honey-wood frame with gold corners round a cream card (red clips on its sides when the panel is tall enough), the title on a red ribbon across its top edge and the round red X on its top-right corner. Rows sit on soft cream cards. Tap the X or outside the panel to close it. There are no tooltips, since on a phone they stay on screen after a drop.
- **First-sale guide:** a new game starts with a short guided first sale (`scripts/guide.gd`). The screen dims except the one place to use next, a speech card on a red ribbon says what to do in a short sentence, and a bouncing arrow or a sliding ghost of the item shows where: meet the guide's customer (an extra 7th one at the front of the row, who wants a carrot and apple salad; the 6 waiting customers keep their orders), tap the Fruit stall twice for two lemons, merge them into an apple, swipe to the Vegetable stall and tap it for a carrot, see what the cutting board does, drop both on it and serve the salad. The guide's stall taps cost the usual coins and energy and its sale pays as usual. A player with too few coins or energy for its 3 taps gets a practice round instead: the guide pays for the taps, the sale earns no coins or XP, and skipping it takes back what the guide paid for. The stalls drop only the guide's items while it runs, its customer can't be sent away and leaves the row when served or skipped, and only the lit places take taps and drops, so nobody gets stuck. Skip guide ends it at any step; Menu > Play the guide plays it again (it needs 2 free board cells, and puts anything on the cutting board back on the board first). Saves from before the guide that already have progress don't get it by themselves.
- **Picture hints:** the game explains itself with pictures instead of sentences, so players who can't read can play (`scripts/picto.gd`). Item and dish cards, the info ribbon, recipes, stall info, the store and level-up news are rows of pictures and symbols: +, =, arrows, a red X, a tap finger, a clock, coin and energy with numbers, the level shield with a number. Words stay in panel titles (item names), the menu buttons and the new game warning, the first-sale guide (one short sentence a step), the pop-up messages (short text), the short hints under the cutting board and compost bin, and the bin's message when you tap it with no bags. Serving a customer pops a green thumbs-up out of their order box while the coins fly to the counter.
- **Saving:** progress saves after every change and when the app goes to the background. Menu > Start a new game wipes it and plays the guide again.

### Not in v1 yet

Sound and vibration, a guide past the first sale (merging up long chains, the compost bin, the store), the juicer and stove, the herb stall, shop upgrades, the farm, and animated customer characters.

Items on the board are never sold. Items the player doesn't need go into the compost bin in the dock below the board; a full bin gives a bag of compost, which sells for coins until the farm is built and is used on the farm after that. Selling items happens only on the farm, from the warehouse. The design and execution plans linked above describe this.

### The look

Generated art for the "juicy" pass lives in `assets/ui/juice/` (trimmed and resized from the originals in `assets/source_sheets/juice_batch1..3/`): the coin, energy and gem icons, the gold level shield, the cream currency pills (also used for order prices), the wooden order frame (also the frame of every panel), the red ribbon (panel titles), ready tick, close button, stone, wood and grass tiles, gold selection brackets, the teal info ribbon, the compost bin (empty and full), the market stall, generator badge, recipe book, Organize basket, red notification badge and sparkle. The fourth batch (`juice_batch4`, cut by `tools/cut_batch4.py`) adds the honey-wood menu button, the empty cutting board shown in the dock, and the panel frame with its red side clip. The Daily Deal gift, Harvest Festival badge and Lucky Spin wheel are kept only as originals in `juice_batch1`, since the game has no events. `scripts/juice.gd` loads it and holds the effects: the glossy shine shader on fruit, vegetables and dishes (`shaders/shine.gdshader`, more colour, a highlight and a glint that sweeps across now and then), sparkle bursts, and the bouncing red badges. The bow on top of the order cards is saved but no longer used. The patience heart is saved but not used, since customers don't run out of patience in v1; the gem isn't shown because the game has no gems.

A sunny harbour market street behind the game (`assets/ui/backdrop_village.jpg`), customers standing big beside their orders on wide white cards, a light blue board with plain tiles and gold padlocks on locked cells, and glossy green, blue and red buttons. The buttons, panels, tiles and icons are drawn by `tools/make_ui_art.py` into `assets/ui/` (run it again after changing colours or shapes; it also writes `scripts/ui_art.gd`). 24 customer portraits are cut from a sheet (`assets/source_sheets/customers_24.jpg`, 6 × 4) by `tools/cut_portraits.py` into `assets/customers/guest_<n>.png` (round) and `guest_<n>_full.png` (the whole figure, used on the order cards); add more by cutting a new sheet. The palette, fonts and button styles live in `scripts/ui_kit.gd`, the background in `scripts/backdrop.gd`, and small icons in `scripts/glyph.gd`. The font is Nunito (SIL Open Font License, see `assets/fonts/OFL.txt`).

To save a picture of the screen (needs a display, or `xvfb-run` on Linux):

```
godot --path . --rendering-driver opengl3 res://tests/screenshot.tscn -- --test-save --out=/tmp/shot.png
```

Add `--guide=N` (0 to 9) for a new game with the first-sale guide at step N.

### Where the numbers live

Everything comes from `data/`. Two files are new in v1 and hold starting values to tune in playtests: `data/rules.json` (starting coins and energy, seats, board size, cell and energy pack prices, how often customers ask for dishes) and `data/levels.json` (XP per level, aimed at level 10 in about an hour).

### Code

| File | What it does |
|---|---|
| `scripts/game_data.gd` | Autoload `GameData`: reads `data/*.json`, answers questions about items, chains, shops, dishes |
| `scripts/game_state.gd` | Autoload `GameState`: the player's progress and every rule that changes it, plus saving |
| `scripts/main.gd` | The game screen and its panels, built in code from the data |
| `scripts/cell.gd`, `customer_card.gd`, `shop_tile.gd`, `station_panel.gd` | The board cell, customer, shop and station pieces |
| `scripts/picto.gd` | Picture hints: turns a list of tokens (item ids, +, =, >, coin:39, level:5, stall:..., station:...) into a row of pictures |
| `scripts/guide.gd` | The first-sale guide: dims the screen except the next place to use, and walks through one sale |
| `scripts/ui_kit.gd`, `ui_art.gd`, `backdrop.gd`, `glyph.gd` | The look: palette and buttons, art margins, the market background, icons |
| `tests/test_runner.gd` | Headless checks of merging, the four salads, customers, the shop, saving and real mouse drags on the screen |

### Tests

From this folder, with Godot on your path:

```
godot --headless --path . res://tests/test_runner.tscn -- --test-save
```

It prints `... checks, 0 failed` and exits with code 0 when everything passes. The `--test-save` flag makes it use its own save file, so your game's save is left alone.

## Folders

| Folder | What is in it |
|---|---|
| `project.godot` | Godot 4 project (portrait, 1080×2400 base) |
| `assets/source_sheets/` | The original AI sheets, untouched, each with a `.json` manifest saying where every cell goes. Godot skips this folder (`.gdignore`), so the sheets stay out of the game |
| `assets/items/<chain>/` | Food items, one PNG per item, named `t<tier>_<name>.png` |
| `assets/dishes/` | Finished dishes |
| `assets/shops/`, `assets/stations/` | Shop and station buildings |
| `assets/ui/` | UI kit art: buttons, panels, tiles, icons (made by `tools/make_ui_art.py`) and the background picture |
| `assets/fonts/` | Nunito, the game's font, with its licence |
| `assets/customers/` | Round customer portraits, cut from `assets/source_sheets/customers.png` |
| `assets/farm/` | Farm art for later (crop growth stages) |
| `assets/unused/` | Cut sprites from early sheets that don't fit the current design, kept in case |
| `data/` | Game data: items, chains, shops, stations, dishes, settings, v1 rules, levels |
| `scripts/`, `scenes/` | The game code and its one scene |
| `tools/` | Scripts that cut sheets, cut portraits, draw the UI kit and report missing art |
| `docs/` | How to add art, and the generated asset status |

## Working with art

See [docs/ASSETS.md](docs/ASSETS.md). In short: drop a sheet in `assets/source_sheets/`, write its manifest, run `python tools/cut_sheet.py`, then `python tools/asset_status.py`.

All sprites are 512×512 PNG with a transparent background, the item centred and filling 86% of the longest side.
