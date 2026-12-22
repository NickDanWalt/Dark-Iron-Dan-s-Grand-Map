#!/usr/bin/env python3
"""Build Data.lua from an AzerothCore world database.  pip install pymysql"""
import argparse, collections, getpass, os, struct
import pymysql

MAPS = dict((int(k), v) for k, v in (p.split(":") for p in (
 "0:Eastern Kingdoms|1:Kalimdor|530:Outland|571:Northrend|33:Shadowfang Keep|34:Stockade|36:Deadmines|"
 "43:Wailing Caverns|47:Razorfen Kraul|48:Blackfathom Deeps|70:Uldaman|90:Gnomeregan|109:Sunken Temple|"
 "129:Razorfen Downs|189:Scarlet Monastery|209:Zul'Farrak|229:Blackrock Spire|230:Blackrock Depths|"
 "249:Onyxia's Lair|269:Black Morass|289:Scholomance|309:Zul'Gurub|329:Stratholme|349:Maraudon|"
 "389:Ragefire Chasm|409:Molten Core|429:Dire Maul|469:Blackwing Lair|509:Ruins of Ahn'Qiraj|"
 "531:Temple of Ahn'Qiraj|532:Karazhan|533:Naxxramas|534:Hyjal Summit|540:Shattered Halls|"
 "542:Blood Furnace|543:Hellfire Ramparts|544:Magtheridon's Lair|545:Steamvault|546:Underbog|"
 "547:Slave Pens|548:Serpentshrine Cavern|550:The Eye|552:Arcatraz|553:Botanica|554:Mechanar|"
 "555:Shadow Labyrinth|556:Sethekk Halls|557:Mana-Tombs|558:Auchenai Crypts|560:Old Hillsbrad|"
 "564:Black Temple|565:Gruul's Lair|568:Zul'Aman|574:Utgarde Keep|575:Utgarde Pinnacle|576:Nexus|"
 "578:Oculus|580:Sunwell Plateau|585:Magisters' Terrace|595:Culling of Stratholme|599:Halls of Stone|"
 "600:Drak'Tharon Keep|601:Azjol-Nerub|602:Halls of Lightning|603:Ulduar|604:Gundrak|"
 "608:Violet Hold|615:Obsidian Sanctum|616:Eye of Eternity|619:Ahn'kahet|624:Vault of Archavon|"
 "631:Icecrown Citadel|632:Forge of Souls|649:Trial of the Crusader|650:Trial of the Champion|"
 "658:Pit of Saron|668:Halls of Reflection|724:Ruby Sanctum").split("|")))
RAIDS = {249,309,409,469,509,531,532,533,534,544,548,550,564,565,568,580,603,615,616,624,631,649,724}


ap = argparse.ArgumentParser()
ap.add_argument("--host", default="127.0.0.1")
ap.add_argument("--port", type=int, default=3306)
ap.add_argument("--user", default="acore")
ap.add_argument("--db", default="acore_world")
ap.add_argument("--password", default=None)
ap.add_argument("--min-quality", type=int, default=1)
ap.add_argument("--out", default="DarkIronDansGrandMap/Data.lua")
ap.add_argument("--data", help="server data folder with dbc/ and maps/, for map pins")
a = ap.parse_args()
db = pymysql.connect(host=a.host, port=a.port, user=a.user, database=a.db,
                     password=a.password if a.password is not None else getpass.getpass("DB password: "),
                     charset="utf8mb4")

def q(sql):
    with db.cursor() as c:
        c.execute(sql)
        return c.fetchall()

def loot(table):
    out = collections.defaultdict(list)
    for e, item, ref, chance, quest, group, count in q(
            f"SELECT Entry,Item,Reference,Chance,QuestRequired,GroupId,MaxCount FROM {table} "
            "WHERE LootMode & 1 ORDER BY Entry,Item"):      # normal mode only, not hard-mode rows
        out[e].append((item, ref, abs(float(chance)), group, max(count, 1), quest))
    return out

refs = loot("reference_loot_template")
cache = {}

def resolve(rows, only=0, seen=(), nq=False):
    """item -> chance that one pass over this loot table gives it, as AzerothCore's LootTemplate::Process does.
    only: process just that group (how a reference row picks a group). nq: ignore quest-only rows."""
    total = {}
    def merge(item, p):
        total[item] = 1 - (1 - total.get(item, 0)) * (1 - min(p, 1))
    plain, grouped = [], collections.defaultdict(list)
    for r in rows:
        if nq and r[5]:
            continue
        (grouped[r[3]] if r[3] and not r[1] else plain).append(r)
    if not only:
        for item, ref, chance, group, count, quest in plain:
            roll = min(chance, 100) / 100
            if not ref:
                merge(item, roll)
                continue
            key = (abs(ref), group, nq)
            if key not in cache and abs(ref) not in seen:
                cache[key] = resolve(refs.get(abs(ref), []), group, seen + (abs(ref),), nq)
            for i, p in cache.get(key, {}).items():
                merge(i, roll * (1 - (1 - p) ** count))      # a reference row repeats MaxCount times
    for g, members in grouped.items():
        if only and g != only:
            continue
        got, left = collections.defaultdict(float), 1.0
        for r in (m for m in members if m[2] > 0):           # explicit chances use up the roll first
            p = min(r[2] / 100, left)
            left -= p
            got[r[0]] += p
        equal = [m for m in members if m[2] == 0]
        for r in equal:                                       # the rest is shared equally
            got[r[0]] += left / len(equal)
        for i, p in got.items():
            merge(i, p)
    return total

def spawn_maps(table, col):
    counts = collections.defaultdict(collections.Counter)
    for entry, m in q(f"SELECT {col},map FROM {table}"):
        counts[entry][m] += 1
    return {e: c.most_common(1)[0][0] for e, c in counts.items()}

def place(m):
    return "unknown location" if m is None else MAPS.get(m, f"map {m}")

# Only Azeroth: of map 530, just the Blood Elf and Draenei zones are kept
STARTERS = {"EversongWoods", "Ghostlands", "SilvermoonCity", "AzuremystIsle", "BloodmystIsle", "TheExodar"}
BANNED = {540,542,543,544,545,546,547,548,550,552,553,554,555,556,557,558,564,565}   # Outland
def banned(m):
    return m in BANNED or m >= 574        # 574 and up: Quel'Danas, Northrend, Death Knight start, transports

SEP = "\x01"          # every NPC, chest and quest is its own source: "name" SEP "<kind><id>"
def lua(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ").replace("\r", "") + '"'

def dbc(name):
    d = open(os.path.join(a.data, "dbc", name), "rb").read()
    _, n, nf, size, strs = struct.unpack_from("<4s4I", d)
    return [struct.unpack_from(f"<{nf}I", d, 20 + i * size) for i in range(n)], d[20 + n * size:]

cols = {r[0] for r in q("SHOW COLUMNS FROM creature")}
idc = "id1" if "id1" in cols else "id"
event = {("c", g) for (g,) in q("SELECT guid FROM game_event_creature")} | \
        {("g", g) for (g,) in q("SELECT guid FROM game_event_gameobject")}
points = collections.defaultdict(list)       # (kind, entry) -> [(map, x, y, only_during_event)]
for e, g, m, x, y in q(f"SELECT {idc},guid,map,position_x,position_y FROM creature"):
    points["c", e].append((m, x, y, ("c", g) in event))
if "id2" in cols:
    for e2, e3, g, m, x, y in q("SELECT id2,id3,guid,map,position_x,position_y FROM creature WHERE id2>0 OR id3>0"):
        for e in filter(None, (e2, e3)):
            points["c", e].append((m, x, y, ("c", g) in event))
for e, g, m, x, y in q("SELECT id,guid,map,position_x,position_y FROM gameobject"):
    points["g", e].append((m, x, y, ("g", g) in event))

where = {}                                   # source -> [icon, points]
found = collections.defaultdict(dict)        # item -> {source: chance, -1 vendor, -2 quest}
qonly = set()                               # (item, source) that only drops for a quest
vinfo = {}                                   # (item, source) -> (extended cost, max stock, restock seconds)
def add(item, key, pct):
    found[item][key] = max(pct, found[item].get(key, -99))
def mark(key, icon, kind, entry):
    where[key] = [icon, set(points.get((kind, entry), ()))]

cmaps = spawn_maps("creature", idc)
creatures = {r[0]: r[1:] for r in q(
    "SELECT entry,name,lootid,difficulty_entry_1,difficulty_entry_2,difficulty_entry_3 FROM creature_template")}
variant = {d: (e, n) for e, r in creatures.items() for n, d in enumerate(r[2:], 1) if d}
def base(entry):
    return variant.get(entry, (entry, 0))[0]
def label(entry):
    b, n = variant.get(entry, (entry, 0))
    name, m = creatures[b][0], cmaps.get(b)
    if m in RAIDS:
        mode = ["10", "25", "10 Heroic", "25 Heroic"][n] if creatures[b][2] else ""
    else:
        mode = "Heroic" if n else ""
    return f"{name} - {place(m)}" + (f" [{mode}]" if mode else "")

cloot = loot("creature_loot_template")
for entry, r in creatures.items():
    if r[1] in cloot:
        key = f"{label(entry)}{SEP}c{entry}"
        mark(key, "d", "c", base(entry))
        pass_all = resolve(cloot[r[1]])
        pass_nq = resolve(cloot[r[1]], nq=True)
        for item, p in pass_all.items():
            add(item, key, p * 100)
            if pass_nq.get(item, 0) < 1e-12:
                qonly.add((item, key))

gmaps = spawn_maps("gameobject", "id")
gloot = loot("gameobject_loot_template")
nodelock = {}                    # lock id -> 2 herbalism, 3 mining
if a.data and os.path.exists(os.path.join(a.data, "dbc", "Lock.dbc")):
    for r in dbc("Lock.dbc")[0]:
        for i in range(8):
            if r[1 + i] == 2 and r[9 + i] in (2, 3):
                nodelock[r[0]] = r[9 + i]
for entry, name, lootid, typ, lock in q("SELECT entry,name,Data1,type,Data0 FROM gameobject_template WHERE type IN (3,25)"):
    if lootid in gloot:
        key = f"{name} - {place(gmaps.get(entry))}{SEP}g{entry}"
        kind = "c"
        if typ == 25:
            kind = "f"                                   # fishing school
        elif typ == 3 and lock in nodelock:
            kind = "h" if nodelock[lock] == 2 else "n"   # herb node, ore vein
        mark(key, kind, "g", entry)
        pass_all, pass_nq = resolve(gloot[lootid]), resolve(gloot[lootid], nq=True)
        for item, p in pass_all.items():
            add(item, key, p * 100)
            if pass_nq.get(item, 0) < 1e-12:
                qonly.add((item, key))

vendors = collections.defaultdict(list)
for entry, item, maxc, incr, ext in q("SELECT entry,item,maxcount,incrtime,ExtendedCost FROM npc_vendor"):
    vendors[entry].append((item, maxc, incr, ext))
def stock(entry, seen=()):
    for row in vendors.get(entry, []):
        if row[0] > 0:
            yield row
        elif -row[0] not in seen:
            yield from stock(-row[0], seen + (-row[0],))
for entry in list(vendors):
    if entry in creatures:
        key = f"Vendor: {label(entry)}{SEP}v{entry}"
        mark(key, "v", "c", base(entry))
        for item, maxc, incr, ext in stock(entry):
            add(item, key, -1)
            vinfo.setdefault((item, key), (ext, maxc, incr))

fields = [f"RewardItem{i}" for i in range(1, 5)] + [f"RewardChoiceItemID{i}" for i in range(1, 7)]
starters = collections.defaultdict(list)
for kind, table in (("c", "creature_queststarter"), ("g", "gameobject_queststarter")):
    for e, quest in q(f"SELECT id,quest FROM {table}"):
        starters[quest].append((kind, e))
later = set()     # unplaced creatures and quests that belong to a later expansion
exp = dict(q("SELECT entry,exp FROM creature_template"))
for e in creatures:
    if exp.get(base(e), 0) > 0 and not points.get(("c", base(e))):
        later.update((f"{label(e)}{SEP}c{e}", f"Vendor: {label(e)}{SEP}v{e}"))
for row in q("SELECT ID,LogTitle,QuestLevel," + ",".join(fields) + " FROM quest_template"):
    qid, title, level = row[:3]
    key = f"Quest: {title}{SEP}q{qid}"
    for kind, e in starters[qid]:
        where.setdefault(key, ["q", set()])[1].update(points.get((kind, e), ()))
    if level > 63 and not where.get(key, (None, ()))[1]:
        later.add(key)
    for item in row[3:]:
        if item:
            add(item, key, -2)

zones, parent, grids = {}, {}, {}
if a.data:
    rows, block = dbc("WorldMapArea.dbc")
    num = lambda v: struct.unpack("<f", struct.pack("<I", v))[0]
    for r in rows:
        name = block[r[3]:].split(b"\0")[0].decode()
        if r[2] and (r[1] in (0, 1) or (r[1] == 530 and name in STARTERS)):
            display = r[8] if r[8] < 1000 else r[1]
            zones[r[2]] = (r[1], name, *map(num, r[4:8]), display)
    parent = {r[0]: r[2] for r in dbc("AreaTable.dbc")[0]}

def area_at(m, x, y):
    cx, cy = 32 - x / 533.33333, 32 - y / 533.33333
    fn = "%03d%02d%02d.map" % (m, int(cx), int(cy))
    if fn not in grids:
        grids[fn] = None
        path = os.path.join(a.data, "maps", fn)
        if os.path.exists(path):
            d = open(path, "rb").read()
            off = struct.unpack_from("<I", d, 12)[0]
            flags, one = struct.unpack_from("<HH", d, off + 4)
            grids[fn] = [one] * 256 if flags & 1 else struct.unpack_from("<256H", d, off + 8)
    g = grids[fn]
    return g[(int(16 * cx) & 15) * 16 + (int(16 * cy) & 15)] if g else 0

WORLD = (0, 1, 530, 571)
trig, tele = {}, collections.defaultdict(list)
if a.data and os.path.exists(os.path.join(a.data, "dbc", "AreaTrigger.dbc")):
    fl = lambda v: struct.unpack("<f", struct.pack("<I", v))[0]
    trig = {r[0]: (r[1], fl(r[2]), fl(r[3])) for r in dbc("AreaTrigger.dbc")[0]}
    for tid, target in q("SELECT ID,target_map FROM areatrigger_teleport"):
        tele[target].append(tid)

def entrance(m, depth=0):
    """Where on the outdoor map the way into instance m stands (through another dungeon if needed)."""
    out = set()
    for tid in tele.get(m, ()):
        if tid in trig:
            tm, x, y = trig[tid]
            if tm in WORLD:
                out.add((tm, x, y, False))
            elif depth < 3 and tm != m:
                out |= entrance(tm, depth + 1)
    return out

placed, events, dungeon = {}, {}, {}
def locate(key):
    """zone name -> set of map pins; spawns that only exist during an event are used only if nothing else exists."""
    if key not in placed:
        out = placed[key] = collections.defaultdict(set)
        pts = where.get(key, (None, ()))[1]
        live = [p for p in pts if not p[3]]
        events[key] = bool(pts) and not live
        use, inside = [], 0
        for p in (live or pts):
            if p[0] in WORLD or where[key][0] not in "dc":
                use.append(p)
            else:
                use.extend(entrance(p[0]))     # drops and chests inside a dungeon are pinned at its entrance
                inside += 1
        dungeon[key] = bool(inside) and inside == len(live or pts)
        for m, x, y, _ in use:
            if not a.data or m not in WORLD:
                continue
            area = area_at(m, x, y)
            while area and area not in zones:
                area = parent.get(area, 0)
            if area and zones[area][0] == m:
                _, zone, left, right, top, bottom, _d = zones[area]
                px, py = (left - y) / (left - right), (top - x) / (top - bottom)
                if 0 <= px <= 1 and 0 <= py <= 1:
                    out[zone].add((round(px * 1000), round(py * 1000)))
    return placed[key]

def shown(key):
    return key.split(SEP)[0]

def allowed(key, ilvl):
    pts = where.get(key, (None, ()))[1]
    if not pts:
        chest = key.split(SEP)[1][0] == "g" and shown(key).endswith("unknown location")
        return key not in later and not (chest and ilvl > 92)
    if locate(key):
        return True
    return any(m not in (530, 571) and not banned(m) for m, x, y, _ in pts)

def select(all_sources):
    """Every vendor and quest; drops limited per zone so each zone stays covered."""
    keep, used = [], collections.Counter()
    for key, pct in sorted(all_sources.items(), key=lambda kv: (-kv[1], kv[0])):
        if pct < 0:
            keep.append((key, pct))
            continue
        limit = 12 if pct >= 1 else 2
        locate(key)
        icon = where[key][0] if key in where else "q"
        spots = [f"{z}|{icon}" for z in placed[key]] or ["none:" + shown(key).rsplit(" - ", 1)[-1]]
        if dungeon.get(key):               # each dungeon gets its own allowance
            spots = ["inside:" + shown(key).rsplit(" - ", 1)[-1].split(" [")[0]]
        if any(used[z, pct >= 1] < limit for z in spots):
            keep.append((key, pct))
            used.update((z, pct >= 1) for z in spots)
    return keep

names = dict(q("SELECT entry,name FROM item_template"))
extcost = {}
if a.data and os.path.exists(os.path.join(a.data, "dbc", "ItemExtendedCost.dbc")):
    for r in dbc("ItemExtendedCost.dbc")[0]:
        parts = ([f"{r[1]} Honor"] if r[1] else []) + ([f"{r[2]} Arena Points"] if r[2] else [])
        parts += [f"{r[9 + i]}x {names.get(r[4 + i], 'item ' + str(r[4 + i]))}" for i in range(5) if r[4 + i]]
        extcost[r[0]] = " + ".join(parts)

sources, items, usedext = {}, [], set()
for entry, name, quality, ilvl, bcount, bprice in q(
        "SELECT entry,name,Quality,ItemLevel,BuyCount,BuyPrice FROM item_template ORDER BY name"):
    if quality < a.min_quality:
        continue
    chosen = select({k: p for k, p in found.get(entry, {}).items() if allowed(k, ilvl)})
    parts, vendor = [], False
    for key, p in chosen:
        idx = sources.setdefault(key, len(sources) + 1)
        if p == -1:
            vendor = True
            extra = list(vinfo.get((entry, key), (0, 0, 0)))
            while extra and not extra[-1]:
                extra.pop()
            usedext.update(extra[:1])
            parts.append(f"{idx},-1" + "".join(f",{v}" for v in extra))
        else:
            pct = f"{p:.4f}".rstrip("0").rstrip(".") or "0"
            parts.append(f"{idx},{pct}" + (",1" if (entry, key) in qonly else ""))
    rec = f'{entry},{lua(name)},{quality},"{";".join(parts)}"' + (f",{bcount},{bprice}" if vendor else "")
    items.append(f"t[#t+1]={{{rec}}}")

spawns = []
for key, idx in sources.items():
    byzone = locate(key)
    if not byzone:
        continue
    parts = []
    for zone, pts in sorted(byzone.items()):
        p = sorted(pts)
        p = p[::max(1, -(-len(p) // 25))]
        parts.append(f'{lua(zone)},"' + " ".join(f"{x},{y}" for x, y in p) + '"')
    icon = "x" if dungeon.get(key) else where[key][0]
    spawns.append(f't[{idx}]={{{lua(icon)},{",".join(parts)}}}')

zlines = [f't[{lua(z[1])}]={{{z[0]},{z[6]},{z[2]:.0f},{z[3]:.0f},{z[4]:.0f},{z[5]:.0f}}}'
          for z in zones.values()]
elines = [f"t[{i}]={lua(extcost[i])}" for i in sorted(usedext) if i in extcost]
slines = [f"t[{i}]={lua(shown(k) + (' (event)' if events.get(k) else ''))}" for k, i in sources.items()]

def write(f, var, lines):
    f.write(f"{var} = {{}}\n")
    for i in range(0, len(lines), 1000):   # chunked to stay under Lua's constant limit
        f.write(";(function(t)\n" + "\n".join(lines[i:i + 1000]) + f"\nend)({var})\n")

with open(a.out, "w", encoding="utf-8") as f:
    write(f, "DIDGM_Sources", slines)
    write(f, "DIDGM_Items", items)
    write(f, "DIDGM_Spawns", spawns)
    write(f, "DIDGM_Zones", zlines)
    write(f, "DIDGM_Ext", elines)
print(f"Wrote {len(items)} items, {len(sources)} sources, {len(spawns)} with map pins, {len(elines)} special costs")
