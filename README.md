# NewGame

A casual merge-and-cook game for Android, built in Godot 4. Customers come into the shop and ask for food; the player buys ingredients from shops, merges them up their chains, cooks dishes at stations and serves them. A farm comes later.

- Design plan: https://claude.ai/artifact/Hhmriimkt1Fvsjg5hvo27a
- Economy sheet: https://claude.ai/artifact/H3WUa9hdMVo8xKhg65UVpb
- Execution plan: https://claude.ai/artifact/DKPmi2WW3H5gLdYQMtaM7r

## Folders

| Folder | What is in it |
|---|---|
| `project.godot` | Godot 4 project (portrait, 1080×2400 base) |
| `assets/source_sheets/` | The original AI sheets, untouched, each with a `.json` manifest saying where every cell goes |
| `assets/items/<chain>/` | Food items, one PNG per item, named `t<tier>_<name>.png` |
| `assets/dishes/` | Finished dishes |
| `assets/shops/`, `assets/stations/` | Shop and station buildings |
| `assets/ui/` | UI kit (icons, buttons, panels) |
| `assets/farm/` | Farm art for later (crop growth stages) |
| `assets/unused/` | Cut sprites from early sheets that don't fit the current design, kept in case |
| `data/` | Game data: items, chains, shops, stations, dishes, settings |
| `tools/` | Scripts that cut sheets and report missing art |
| `docs/` | How to add art, and the generated asset status |

## Working with art

See [docs/ASSETS.md](docs/ASSETS.md). In short: drop a sheet in `assets/source_sheets/`, write its manifest, run `python tools/cut_sheet.py`, then `python tools/asset_status.py`.

All sprites are 512×512 PNG with a transparent background, the item centred and filling 86% of the longest side.
