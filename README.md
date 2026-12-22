# Dark Iron Dan's Grand Map

A World of Warcraft **3.3.5a** addon for AzerothCore servers. Search for any item and see where it
comes from, with pins on a zone map. Type `/grandmap` (or `/dg`, or the older `/muta`, when the old addon isn't installed) in game.

## Features

- Search box over about 39,000 items; hover a result for its sources.
- Click an item to open a map with the sources nearest to **you** first.
- Category filters, each with its own icon: **Drop** (skull), **Vendor** (coin), **Chest** (box),
  **Node** (mining pick for ore, herb for plants, rod for fishing schools), **Dungeon** (key, at the dungeon entrance) and **Quest** (!).
- Tick **Default** under a category to open the map on it next time.
- Drop chances to two decimals, highest first; quest-only drops are marked.
- Vendor stock and prices, such as "x5 for 1s 25c", including honor and token costs and limited stock.
- Event-only spawns (for example the Darkmoon Faire) are labelled "(event)" and listed last.
- Outland and Northrend are left out, apart from the Blood Elf and Draenei starting zones.

## Install

1. Download the zip from the **Releases** page.
2. Put the `DarkIronDansGrandMap` folder in `World of Warcraft/Interface/AddOns/`.
3. Restart the game.

## Troubleshooting

- **Not in the AddOns list?** The folder must be exactly `Interface\AddOns\DarkIronDansGrandMap`, with
  `DarkIronDansGrandMap.toc` directly inside it. Common mistakes: a double folder after "Extract All"
  (`AddOns\DarkIronDansGrandMap-v4.0\DarkIronDansGrandMap`), a name with a suffix such as `-main`, or copying
  the zip or a single file instead of the folder. Use the zip from the Releases page, not **Code → Download ZIP**.
- **Restart the game completely.** `/reload` does not find newly added addons.
- **Greyed out?** Tick **Load out of date addons** on the character select AddOns screen.
- **Still nothing?** Log in and type `/script print(GetAddOnInfo("DarkIronDansGrandMap"))`. A reason such as
  `MISSING`, `DISABLED` or `INTERFACE_VERSION` points at the cause.
- **Loaded but no window?** You should see a "loaded" message in chat at login. Type `/grandmap status`;
  to see errors type `/console scriptErrors 1` and log in again.
- **`/grandmap` does nothing but `/muta` works?** You probably still have the old `MoreUsefulThanAtlas` folder.
  Delete it from `Interface\AddOns` and restart. This version warns about it in chat at login.
- Built for the 3.3.5a client (build 12340).

## Use it with your own server's data

The bundled `Data.lua` comes from the standard AzerothCore database. If your server changes loot,
vendors or items, build your own:

```
pip install pymysql
python tools/get_client_data.py --out client-data
python tools/export_data.py --data client-data --host 127.0.0.1 --user acore --db acore_world
```

The script asks for the database password and writes `DarkIronDansGrandMap/Data.lua`.
`get_client_data.py` fetches only the few client files needed (zone map bounds, area data, extended
costs, locks and dungeon entrances). Without `--data` the addon still works but has no map pins.

## Known limits

- Drop chances are base rates. Your server's drop-rate settings and reputation discounts are not applied.
- Hard-mode loot rows are skipped; only normal-mode loot is counted.
- Dungeon sources are pinned at the entrance. There are no maps of dungeon interiors yet.
- Zone maps show the plain parchment, without the explored-area artwork.
- Crafting, fishing loot, skinning, pickpocketing and disenchanting are not covered.

## Credits and legal

Data comes from the [AzerothCore](https://github.com/azerothcore/azerothcore-wotlk) world database and
World of Warcraft client data (via [wowgaming/client-data](https://github.com/wowgaming/client-data)).
World of Warcraft is a trademark of Blizzard Entertainment. This project is not affiliated with
Blizzard Entertainment or AzerothCore. Code is MIT licensed (see `LICENSE`).
