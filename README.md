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

## What's in the game

The replanned food list from the design plan: 7 kinds of stall (each with a main and a side chain, 81 ingredients), 10 stations, 17 prep items and 74 dishes. Every picture is drawn (the fresh cheese chain and its 4 dishes are sheet 8). Stalls and stations are built from parts and merged in the workshop, and bolts, earned by levelling up, buy the bigger parts. The numbers are the economy sheet's starting values, to tune later.

In the game, what the code calls machines are called stations.

- **Board:** 7 × 9 cells (each a little wider than tall, so the helper strip fits under the board), 49 open at the start. Drag an item onto an empty cell to move it, onto an identical item to merge them into the next tier, or onto a different item to swap. Top-tier items and dishes don't merge. Tap an item to select it: gold brackets go round it and the helper strip under the board shows, in pictures, the recipe an order needs it for (ingredients > station > what it makes, with the ones on hand ticked), or else what it merges into (item + item = next). The full card adds the whole chain. Tap it again (or the ribbon) for its full card.
- **Stalls:** tap a stall for a random ingredient (its coins and 1 energy; one free tap every 4 hours, shared by all stalls). Each stall holds 10 items; a tap takes one, and one comes back every 30 seconds (faster at higher levels), also while the game is closed. A sold-out stall shows a clock with the time to the next item. The dock shows one stall at a time: swipe it left or right for the kind of stall, up or down for your copies of that kind (dots under it and beside it show both). A stall drops tiers 1 and 2 of its main chain and tier 1 of its side chain (a quarter of the drops) at level 1; its 5 levels take turns between the next items and faster refills (`stall_levels` in `data/rules.json`). The first stall of each kind comes free when the kind unlocks (Dairy at 10, Grocer 20, Café supplier 30, Butcher 50, Fishmonger 70). Long press for the stall's level, stock, refill time and drop chances.
- **Stations and the station grid:** a quick swipe up or down anywhere on the grid turns to the next row of stations (also over a full row); press and hold a station (0.3 s) to pick it up, and rest it on the grid's top or bottom edge, or on the dots, to turn to another row and drop it there. The storage crate beside the grid takes an empty, idle station dropped on it; tap the crate to see what's stored and put a station back. stations sit in one row of 5 in the middle of the dock, and every one runs its own timer at the same time. Drag ingredients onto a station; when they make a recipe a green play button shows: tap the station to start. A ring fills with the time left; when it's done the result sits on top: tap to send it to the board. Tap a station any other time (or press and hold) for its panel: what's in it (tap one to take it back), Start or Stop, and its recipe book (prep items and dishes, with the player level or station level each needs). The cutting board and mixing bowl make prep items, one plate or bowl that another station cooks into a dish (prep items and dishes never merge). Drag a station onto another slot to move it. Extra pages of 5 slots are bought in the market; swipe up or down on an empty slot to change page. A new game has a cutting board and a salad bowl; the first salad is carrot and apple cut on the board, then the plate and a lemon in the salad bowl.
- **Workshop:** the hammer-and-saw button beside the info ribbon. Two tabs, Stalls and Stations, list what you own by kind and level, with the parts below; a Merge button joins any pair: two wood planks make a stall frame, two frames make a stall (you pick the kind), two stalls of a kind and level make the next level. Each station has two parts (a wood round, then a rough board, then the cutting board), and two stations of a kind and level make a faster one, up to level 5 (2.5×). A station with ingredients in it sends them to the board when merged; with no room, you choose the compost bin or cancel. A working station can't merge. A station built with the grid full waits there with a Place button.
- **Market:** the awning button under the stations opens the local market. Every stall in the dock stands on a spot in its kind's area there; each area opens with its stall kind and starts with 2 spots, and coins upgrade it (up to 6 spots, ground going from dirt to planks, stone, bunting and lamps; price grows for later stall kinds, `market_*` in `data/rules.json`). A stall built, bought or won with no free spot waits in storage (the workshop's Inventory tab, or Place in the market) and can still be merged; a merge or an upgrade moves waiting stalls onto free spots. Tap a stall in the market to move it to storage (the last one of a kind stays). New stalls drop onto their spot with a bounce the next time the market opens. Drawn stand-ins until the market art arrives.
- **Shop:** the Shop button in the market, or the plus on the coins, energy and bolts pills: board cells, station grid pages, wood planks and stations' first parts for coins, and energy packs, stall frames, stations' second parts and ready-built stalls and stations for bolts.
- **Bolts:** the new coin, earned at every level-up (5 plus half the new level).
- **Unlocks:** spread over levels 1 to 150; the max level is 250 (`max_level`). Stalls: Fruit and Vegetable 1, Butcher 6, Dairy 13, Grocer 22, Fishmonger 42, Café supplier 51, each with a free first stall. Stations open at their first recipe: cutting board and salad bowl 1, stove 4, grill 10, juicer 18, mixing bowl 24, fryer 30, oven 39, coffee machine 51, ice cream maker 66, wok 84, pasta maker 99, smoker 117, steamer 135. A station's 4 first pieces come one a level-up, the last on the level its first recipe opens (`station_pieces_at`), so it can be merged just as the recipe unlocks. 112 dishes and 28 prep items, many combining prep from one station cooked at another. A level that opens nothing new gives double coins and bolts and 3 planks. Stalls hold 50 items.
- **Hidden until reached:** chains, merge hints and stall odds show what the player has had, the next item as a dark shape and the rest as padlocks. Recipes always show in full on orders; the recipe book shows one once its level is reached and every ingredient has been made once.
- **Linked panels:** panels are nearly screen-wide with big tiles. An item's panel shows its chain (hidden-item rules), the stall that sells it and the known recipes it goes into; a dish or prep item's panel shows How to make: ingredient tiles, the station, the time and the result; a station's panel shows its levels and every recipe it makes (unknown ones locked). Tiles with a blue i open their own panel, and a Back button returns to the one before. The market shows big cards, three to a row.
- **Energy tasks and the wheel:** the task-board button under the stations shows a ! when something is ready. A free wheel spin every 4 hours (nothing, 10, 20, 40, 60 or 100 energy) and a small task every 2.5 hours, taking turns: the neighbour's request (hand over 2 or 3 board items for 70 energy), lucky crates (open 3 of 9, up to 30 energy each), catch the fruit (15 seconds, drag the basket) and sort the basket (20 seconds); the last two give 4 energy a point, up to 80.
- **Rewards:** level-up gifts (coins, energy, bolts, a new stall, station pieces) show in one row on the level panel, the same kinds added together, with one Claim button; unclaimed ones wait behind the gift on the level badge.
- **Pace:** each level has its own set of orders (3 at level 1, one more every 6 levels, 10 at most; `batch_orders_*` in `data/rules.json`), made only from what the player can make, with more dishes as the levels go up and any dish that opens at that level always included. The level needs the total XP of its set; an order gives about the square root of a dish's full price in XP (an ingredient its tier), so harder dishes count for more. Serving the whole set levels up. Customers beyond the set pay coins and no XP; the order card shows a blue XP badge only on the set's orders. An order's XP grows about 8% a level (`xp_growth_per_level`), and ingredient orders ask for a higher lowest tier every 20 levels. This level's orders can't be sent away (their X is hidden); customers who pay coins only can. Dishes pay half their listed price; level-ups give 5 coins per level. Stall taps cost 1 energy and a few coins (1 at the fruit and vegetable stalls, then 2, 3, 4, 5 and 6 at the Café supplier; `tap_coins`; the free tap every 4 hours costs nothing); energy refills 1 point every 45 seconds up to 240 (a full tank in 3 hours), and each level-up fills it to the top. An energy pack is 50 energy for 50 bolts, always the same price.
- **Helpful taps:** a stall tap first picks its main chain or, a quarter of the time, its side chain (herbs, nuts...), as usual. Then, 8 times in 10 at level 1 falling to 4 in 10 by level 40 (`helpful_drop_chance`), it gives an item on the way to what this level's set of orders needs from that chain; otherwise the stall's usual odds. Coins-only customers don't steer taps.
- **Stall limits send you elsewhere:** each level's set is spread so no kind of stall feeds every order (dishes give way to an ingredient order from another stall when they all lean on one), and coins-only customers mostly ask for what stalls with items left can make (`empty_stall_order_weight`), so an empty stall points the player to the others.
- **Double orders:** from level 18 a customer who wants a main dish sometimes adds a dessert or a drink (1 in 4, growing to 1 in 2 by level 75; `double_orders`). The card shows both items side by side, the price is the two together, and in this level's set the XP is both too. Hand the items over one at a time (a tick marks the one they have) or all at once.
- **Serve button:** when the board holds everything a customer waits for, a big green bell bobs over their order; tap it or anywhere on their card to sell, or drag the items as before.
- **Sound:** a relaxing market-café music loop (about 96 s of kalimba, marimba and a soft pad) and short soft effects: a wooden pop on stall taps, a chime on merges that rises with the tier, a clack when an item goes into a station, a cooking sound of its own for each of the 14 stations when it starts (chops, sizzle, whisk, steam...), the same ding from all of them when they finish, a pluck on collecting, coins on serving, one note for half a double order, a rising tune on level up, ticks and a jingle on the wheel, a flick when the stalls (sideways, or up and down) or the station rows turn, a run upwards whenever energy comes in, tinks for bolts, a coin set down when paying, a soft plop on composting that rises as the bin fills and a thump when a bag is full, a creak for crates, plips in the two timed games, a light tap when an item is set down, a ripple on Organize, two low notes when something can't be done, a light tap on buttons and a swish when a panel opens. Menu > Music and Sounds switch each on or off (kept in `user://sound.cfg`). Sounds that mean the same thing are shared; only the stations each have their own (`cook_<station id>`; one without a file falls back to `start`). Every sound is made from scratch by `tools/make_sounds.py` (numpy, plus ffmpeg for the .ogg; `--new` makes only the stations and newer effects), so no licences apply; `scripts/sfx.gd` plays them.
- **Helpful items:** every board item a customer's order could still be cooked from (raw items and prep steps, down the whole recipe) gets a light green background; dishes ready to serve keep their green tick. Once a prep item is made, the items that went into it stop being marked for that order.
- **Customers:** 6 orders at a time, in a row you drag sideways to see them all. Each asks for one item from tier 2 up, or a dish, more often dishes as you level. Drag what they want onto them to get paid (150% of an item's value, or the dish's price) and earn XP. Their price sits on a small cream pill with the coin in its round end. Tap X to send one away; someone new arrives 3 to 5 seconds later. When no waiting customer can be served from the board, a new coins-only customer sometimes asks for something the board can give (with or one merge away): 4 times in 10 at level 1, 2 in 10 from level 40 (`fillable_customer_share` times the helpful-tap chance), so it doesn't feel arranged. A green tick marks items a customer wants, and a customer whose order is on the board moves to the front of the row (the row scrolls back to show them).
- **Dock:** below the board, from left to right: one stall, the station grid, then the compost bin.
- **Compost bin:** last in the dock below the board. Drag items you don't need onto it; nothing on the board is ever sold. Each item fills the bar (higher tiers more, dishes 40), a full bar makes a bag of compost, and tapping the bin sells the bags for 20 coins each until the farm is built. The numbers are in `data/rules.json` (`compost_*`).
- **Organize:** the basket beside the info ribbon lines items up in reading order, matching items side by side (each chain together, highest tier first, dishes last). Nothing is merged or lost.
- **Level badge:** 12 badges, closer together early on: levels 1, 3, 6, 10, 16, 25, 38, 55, 80, 115, 165 and 250, where the golden crest shows with no number and the XP bar reads MAX. The XP bar starts behind the badge, and the number sits on the shield (a little smaller from level 100).
- **Levels:** XP from this level's set of orders. Each level gives 20 energy, some coins and bolts; new recipes, stalls and stations as the design plan's unlock list says, extra board cells for sale from level 5.
- **Energy:** up to 100, +1 every 2 minutes, also while the game is closed. Packs of 20 in the store cost 50 coins, doubling with each pack bought the same day.
- **Top bar:** the level shield sits on the left end of the XP bar, then the coins, energy and bolts pills (each icon centred in the pill's round end; the green plus opens the shop) and the honey-wood menu button (`scripts/menu_button.gd`).
- **Panels:** every panel that opens (item cards, stations, recipes, the market, the workshop, menu, level up) uses the honey-wood frame with gold corners round a cream card (red clips on its sides when the panel is tall enough), the title on a red ribbon across its top edge and the round red X on its top-right corner. Rows sit on soft cream cards. Tap the X or outside the panel to close it. There are no tooltips, since on a phone they stay on screen after a drop.
- **First-sale guide:** a new game starts with a short guided first sale (`scripts/guide.gd`). The screen dims except the one place to use next, a speech card on a red ribbon says what to do in a short sentence, and a bouncing arrow or a sliding ghost of the item shows where: meet the guide's customer (an extra 7th one at the front of the row, who wants a carrot and apple salad; the 6 waiting customers keep their orders), tap the Fruit stall three times for three lemons, merge two into an apple, swipe sideways to the Vegetable stall and tap it for a carrot, see what the stations do, drop the apple and carrot on the cutting board and start it, collect the plate, drop it and the lemon in the salad bowl and start it, collect the salad and serve it. The guide's stall taps cost the usual coins and energy and its sale pays as usual. A player with too few coins or energy for its 4 taps gets a practice round instead: the guide pays for the taps, the sale earns no coins or XP, and skipping it takes back what the guide paid for. Skip guide ends it at any step; Menu > Play the guide plays it again (it needs 3 free board cells, and clears the cutting board and salad bowl onto the board first).
- **Picture hints:** the game explains itself with pictures instead of sentences, so players who can't read can play (`scripts/picto.gd`). Item and dish cards, the info ribbon, recipes, stall info, the store and level-up news are rows of pictures and symbols: +, =, arrows, a red X, a tap finger, a clock, coin and energy with numbers, the level shield with a number. Words stay in panel titles (item names), the menu buttons and the new game warning, the first-sale guide (one short sentence a step), the pop-up messages (short text), the short hints under the cutting board and compost bin, and the bin's message when you tap it with no bags. Serving a customer brings a happy word (Yum!, Lovely! and so on) in a speech bubble by their face with a sparkle burst while the coins fly to the counter.
- **Saving:** progress saves after every change and when the app goes to the background. Menu > Start a new game wipes it and plays the guide again.

### Not in yet

Sound and vibration, a guide past the first sale (merging up long chains, the compost bin, the market, the workshop), the farm and warehouse, the collection book, and animated customer characters. Saves from before stalls and stations keep coins, level, XP, the board (food the new list dropped leaves it) and compost, get one stall of each unlocked kind at the old stall level, the starting stations, and the bolts their level would have earned.

Items on the board are never sold. Items the player doesn't need go into the compost bin in the dock below the board; a full bin gives a bag of compost, which sells for coins until the farm is built and is used on the farm after that. Selling items happens only on the farm, from the warehouse. The design and execution plans linked above describe this.

### The look

Generated art for the "juicy" pass lives in `assets/ui/juice/` (trimmed and resized from the originals in `assets/source_sheets/juice_batch1..3/`): the coin, energy and gem icons, the gold level shield, the cream currency pills (also used for order prices), the wooden order frame (also the frame of every panel), the red ribbon (panel titles), ready tick, close button, stone, wood and grass tiles, gold selection brackets, the teal info ribbon, the compost bin (empty and full), the market stall, generator badge, recipe book, Organize basket, red notification badge and sparkle. The fourth batch (`juice_batch4`, cut by `tools/cut_batch4.py`) adds the honey-wood menu button, the empty cutting board shown in the dock, and the panel frame with its red side clip. The bolt icon and the market and workshop buttons came with the food sheets. The Daily Deal gift, Harvest Festival badge and Lucky Spin wheel are kept only as originals in `juice_batch1`, since the game has no events. `scripts/juice.gd` loads it and holds the effects: the glossy shine shader on fruit, vegetables and dishes (`shaders/shine.gdshader`, more colour, a highlight and a glint that sweeps across now and then), sparkle bursts, and the bouncing red badges. The bow on top of the order cards is saved but no longer used. The patience heart is saved but not used, since customers don't run out of patience in v1; the gem isn't shown because the game has no gems.

A sunny harbour market street behind the game (`assets/ui/backdrop_village.jpg`), customers standing big beside their orders on wide white cards, a light blue board with plain tiles and gold padlocks on locked cells, and glossy green, blue and red buttons. The buttons, panels, tiles and icons are drawn by `tools/make_ui_art.py` into `assets/ui/` (run it again after changing colours or shapes; it also writes `scripts/ui_art.gd`). 24 customer portraits are cut from a sheet (`assets/source_sheets/customers_24.jpg`, 6 × 4) by `tools/cut_portraits.py` into `assets/customers/guest_<n>.png` (round) and `guest_<n>_full.png` (the whole figure, used on the order cards); add more by cutting a new sheet. The palette, fonts and button styles live in `scripts/ui_kit.gd`, the background in `scripts/backdrop.gd`, and small icons in `scripts/glyph.gd`. The font is Nunito (SIL Open Font License, see `assets/fonts/OFL.txt`).

To save a picture of the screen (needs a display, or `xvfb-run` on Linux):

```
godot --path . --rendering-driver opengl3 res://tests/screenshot.tscn -- --test-save --out=/tmp/shot.png
```

Add `--guide=N` (0 to 12) for a new game with the first-sale guide at step N.

### Where the numbers live

Everything comes from `data/`. The food lists (`chains`, `items`, `shops`, `machines`, `prep`, `dishes`) are written by `tools/build_data.py` from the design plan's tables (copied in `tools/food/recipes.txt`); run it again after changing them. `data/rules.json` holds starting values to tune in playtests (starting coins and energy, seats, board size, stall stock, levels and refill times, drop weights, plank, part, frame and page prices, bolts per level, machine speeds), and `data/levels.json` the XP per level.

The pictures for the new food list came as 7 sheets (`assets/source_sheets/food_*.jpg`); `tools/write_food_manifests.py` writes their cutting lists and `tools/cut_sheet.py` cuts them. `docs/ASSET_STATUS.md` (from `tools/asset_status.py`) lists every sprite.

### Code

| File | What it does |
|---|---|
| `scripts/game_data.gd` | Autoload `GameData`: reads `data/*.json`, answers questions about items, chains, stalls, machines, parts, prep items and dishes |
| `scripts/game_state.gd` | Autoload `GameState`: the player's progress and every rule that changes it, plus saving |
| `scripts/main.gd` | The game screen and its panels, built in code from the data |
| `scripts/cell.gd`, `customer_card.gd` | The board cell and customer pieces |
| `scripts/stall_dock.gd`, `shop_tile.gd` | The stall slot (sideways for kinds, up or down for copies) and one stall |
| `scripts/station_grid.gd`, `machine_tile.gd` | The station grid's pages and one machine slot |
| `scripts/picto.gd` | Picture hints: turns a list of tokens (item ids, +, =, >, coin:39, level:5, stall:..., station:...) into a row of pictures |
| `scripts/guide.gd` | The first-sale guide: dims the screen except the next place to use, and walks through one sale |
| `scripts/ui_kit.gd`, `ui_art.gd`, `backdrop.gd`, `glyph.gd` | The look: palette and buttons, art margins, the market background, icons |
| `tests/test_runner.gd` | Headless checks of the data, merging, every recipe on its machine, stalls, the workshop and market, customers, saving (and old saves), the guide and real mouse drags on the screen |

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
| `assets/items/<chain>/` | Food items, one PNG per item (older ones named `t<tier>_<name>.png`, newer ones `<id>.png`) |
| `assets/prep/`, `assets/dishes/` | Prep items and finished dishes |
| `assets/shops/`, `assets/machines/`, `assets/stations/` | Stalls and machines |
| `assets/parts/` | Workshop parts |
| `assets/ui/` | UI kit art: buttons, panels, tiles, icons (made by `tools/make_ui_art.py`) and the background picture |
| `assets/fonts/` | Nunito, the game's font, with its licence |
| `assets/customers/` | Round customer portraits, cut from `assets/source_sheets/customers.png` |
| `assets/farm/` | Farm art for later (crop growth stages) |
| `assets/unused/` | Cut sprites from early sheets that don't fit the current design, kept in case |
| `data/` | Game data: items, chains, stalls, machines, prep items, dishes, settings, rules, levels |
| `scripts/`, `scenes/` | The game code and its one scene |
| `tools/` | Scripts that cut sheets, cut portraits, draw the UI kit and report missing art |
| `docs/` | How to add art, and the generated asset status |

## Working with art

See [docs/ASSETS.md](docs/ASSETS.md). In short: drop a sheet in `assets/source_sheets/`, write its manifest, run `python tools/cut_sheet.py`, then `python tools/asset_status.py`.

All sprites are 512×512 PNG with a transparent background, the item centred and filling 86% of the longest side.
