extends Node
## Save state, inventory, equipment, stats, crafting, skills and requests. Autoloaded as "Game".

const D = preload("res://scripts/data.gd")
const W = preload("res://scripts/world.gd")
const SAVE := "user://cinderveil.json"
const INV := 36
const HOT := 6
const CHEST := 30
const SUNFIRE_ALL := 10.0 # % to all stats once the hearth is whole
const EQ_SLOTS := ["pick", "sword", "ranged", "helm", "chest", "boots", "lantern", "charm1", "charm2", "legs", "shield", "hands"]

signal changed
signal toast(text: String, col: Color)
signal overflow(id: String, n: int, lv: int)

var s := {}
var world: W
var _stats := {}
var _dirty := true
var _save_t := 0.0
var no_save := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	changed.connect(func(): _dirty = true)
	get_tree().root.theme = preload("res://scripts/util.gd").theme()
	if not load_game():
		new_game(randi() % 1000000 + 1)


func _process(delta: float) -> void:
	_save_t += delta
	if _save_t > 30.0:
		_save_t = 0.0
		save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not s.is_empty():
			save_game()


func fresh(seed: int) -> Dictionary:
	var inv := []
	inv.resize(INV)
	var sk := {}
	for k in D.SKILLS:
		sk[k["id"]] = {"lv": 0, "xp": 0.0, "t": [0, 0, 0, 0, 0, 0, 0, 0]}
	return {
		"v": 1, "seed": seed, "time": 0.0, "pos": [0.5 * D.TS, 2.6 * D.TS], "hp": 100.0, "inv": inv,
		"eq": {"pick": {"id": "pick_0", "n": 1, "lv": 0}}, "sel": 0, "bosses": {}, "echo": {}, "sk": sk, "relics": [],
		"quests": [], "qdone": 0, "buff": {}, "story": {}, "pending": ["intro"], "st": {}, "rings": [0],
		"settings": {"sfx": true, "music": true, "vib": true, "shake": true}, "world": {},
		"food": 100.0, "look": {}, "bg": "", "hunt": {}, "boat": false,
		"trader": {"next": 300.0, "left": 0.0, "stock": [], "x": 0.0, "y": 0.0},
	}


func new_game(seed: int) -> void:
	s = fresh(seed)
	world = W.new()
	world.setup(seed)
	add_item("torch", 6)
	add_item("glowcap", 4)
	ensure_quests()
	_dirty = true
	changed.emit()


## How much hunger an item restores: cooked meals fill you up, raw food a little.
func food_value(id: String) -> float:
	var I: Dictionary = item(id)
	if I.get("k") != "food":
		return 0.0
	var st := stats()
	if I.has("buff"):
		return 45.0 * (1.0 + float(st.get("t_mealfood", 0.0)) / 100.0)
	return 18.0 * (1.0 + float(st.get("t_raw", 0.0)) / 100.0)


func setting(k: String) -> bool:
	return bool(s.get("settings", {}).get(k, true))


func save_game() -> void:
	if world == null or no_save:
		return
	s["world"] = world.to_save()
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(s))
		f.close()
	s["world"] = {}


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE):
		return false
	var f := FileAccess.open(SAVE, FileAccess.READ)
	if f == null:
		return false
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var base := fresh(int(data.get("seed", 1)))
	for k in base:
		if not data.has(k):
			data[k] = base[k]
	s = data
	s["seed"] = int(s["seed"])
	s["sel"] = int(s["sel"])
	var inv: Array = s["inv"]
	inv.resize(INV)
	for i in INV:
		inv[i] = _norm(inv[i])
	for k in s["eq"].keys():
		s["eq"][k] = _norm(s["eq"][k])
	# older saves could hold a sword and a bow at once: keep the sword, bag the other
	if s["eq"].get("sword") != null and s["eq"].get("ranged") != null:
		var o: Dictionary = s["eq"]["ranged"]
		for i in INV:
			if inv[i] == null:
				inv[i] = o
				s["eq"]["ranged"] = null
				break
	for k in D.SKILLS:
		if not s["sk"].has(k["id"]):
			s["sk"][k["id"]] = {"lv": 0, "xp": 0.0}
	for k in s["sk"]:
		var e: Dictionary = s["sk"][k]
		e["lv"] = mini(int(e["lv"]), D.SKILL_CAP)
		var tl: Array = e.get("t", [])
		tl.resize(8)
		for i in 8:
			tl[i] = int(tl[i]) if tl[i] != null else 0
		e["t"] = tl
	world = W.new()
	world.setup(s["seed"])
	world.from_save(s.get("world", {}))
	_restore_meta()
	s["world"] = {}
	for q in s["quests"]:
		q["target"] = D.RENAMED.get(str(q.get("target", "")), q.get("target", ""))
		for rw in q.get("reward", []):
			rw[0] = D.RENAMED.get(str(rw[0]), rw[0])
	ensure_quests()
	_dirty = true
	return true


func _norm(it) -> Variant:
	if typeof(it) != TYPE_DICTIONARY:
		return null
	var id := str(it["id"])
	id = D.RENAMED.get(id, id)
	return {"id": id, "n": int(it.get("n", 1)), "lv": int(it.get("lv", 0))}


func _restore_meta() -> void:
	for cell in world.meta:
		var m: Dictionary = world.meta[cell]
		if m.has("inv"):
			var a: Array = m["inv"]
			for i in a.size():
				a[i] = _norm(a[i])


func reset() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	new_game(randi() % 1000000 + 1)


func stat_add(k: String, n: float = 1.0) -> void:
	s["st"][k] = float(s["st"].get(k, 0.0)) + n


func st(k: String) -> float:
	return float(s["st"].get(k, 0.0))


# ---------------- items ----------------

static func item(id: String) -> Dictionary:
	return D.ITEMS.get(id, {"n": id, "k": "mat", "c": "ffffff", "stack": 999, "id": id})


func count(id: String, where: Array = []) -> int:
	var a: Array = where if not where.is_empty() else s["inv"]
	var n := 0
	for it in a:
		if it != null and it["id"] == id:
			n += int(it["n"])
	return n


## Adds to an inventory array; returns how many did not fit.
func add_to(a: Array, id: String, n: int, lv: int = 0) -> int:
	var mx: int = item(id)["stack"]
	if mx > 1:
		for it in a:
			if n <= 0:
				break
			if it != null and it["id"] == id and it["n"] < mx:
				var put := mini(n, mx - int(it["n"]))
				it["n"] += put
				n -= put
	for i in a.size():
		if n <= 0:
			break
		if a[i] == null:
			var put := mini(n, mx)
			a[i] = {"id": id, "n": put, "lv": lv}
			n -= put
	return n


func add_item(id: String, n: int, lv: int = 0, quiet: bool = false) -> int:
	var left := add_to(s["inv"], id, n, lv)
	if left > 0 and not quiet:
		overflow.emit(id, left, lv)
	if left < n:
		_progress_have(id)
	changed.emit()
	return left


func remove_from(a: Array, id: String, n: int) -> bool:
	if count(id, a) < n:
		return false
	for i in range(a.size() - 1, -1, -1):
		if n <= 0:
			break
		var it = a[i]
		if it != null and it["id"] == id:
			var take := mini(n, int(it["n"]))
			it["n"] -= take
			n -= take
			if it["n"] <= 0:
				a[i] = null
	return true


func remove_item(id: String, n: int) -> bool:
	var ok := remove_from(s["inv"], id, n)
	if ok:
		changed.emit()
	return ok


func can_afford(cost: Dictionary) -> bool:
	for k in cost:
		if count(k) < int(cost[k]):
			return false
	return true


func free_slots() -> int:
	var n := 0
	for it in s["inv"]:
		if it == null:
			n += 1
	return n


func hot(i: int) -> Variant:
	return s["inv"][i]


func selected() -> Variant:
	return s["inv"][clampi(int(s["sel"]), 0, HOT - 1)]


func swap(a: Array, i: int, b: Array, j: int) -> void:
	var t = a[i]
	a[i] = b[j]
	b[j] = t
	changed.emit()


## Moves n items from src[i] onto dst[j]: fills an empty slot, tops up a matching
## stack, or swaps two different stacks when the whole stack is moved.
func transfer(src: Array, i: int, dst: Array, j: int, n: int) -> void:
	var a = src[i]
	if a == null or (is_same(src, dst) and i == j):
		return
	n = clampi(n, 1, int(a["n"]))
	var b = dst[j]
	var mx: int = item(a["id"])["stack"]
	if b == null:
		dst[j] = {"id": a["id"], "n": n, "lv": int(a["lv"])}
		a["n"] = int(a["n"]) - n
	elif b["id"] == a["id"] and int(b["lv"]) == int(a["lv"]) and mx > 1:
		var put := mini(n, mx - int(b["n"]))
		b["n"] = int(b["n"]) + put
		a["n"] = int(a["n"]) - put
	elif n == int(a["n"]):
		src[i] = b
		dst[j] = a
	else:
		# part of a stack dropped on something else: find it a free spot instead
		var left := add_to(dst, a["id"], n, int(a["lv"]))
		a["n"] = int(a["n"]) - (n - left)
	if src[i] != null and int(src[i]["n"]) <= 0:
		src[i] = null
	changed.emit()


## Moves n items of a stack into another array wherever they fit.
func move_some(src: Array, i: int, dst: Array, n: int) -> void:
	var a = src[i]
	if a == null:
		return
	n = clampi(n, 1, int(a["n"]))
	var left := add_to(dst, a["id"], n, int(a["lv"]))
	a["n"] = int(a["n"]) - (n - left)
	if int(a["n"]) <= 0:
		src[i] = null
	changed.emit()


const SORT_ORDER := ["pick", "sword", "ranged", "rod", "tome", "helm", "chest", "legs", "boots", "shield", "lantern", "charm", "potion", "food", "bomb", "rune", "place", "mat"]

## Merges stacks and sorts by kind, then name. Slots before `from` are left alone.
func sort_items(a: Array, from: int = 0) -> void:
	var items := []
	for k in range(from, a.size()):
		if a[k] != null:
			items.append(a[k])
		a[k] = null
	var tmp := []
	tmp.resize(a.size() - from)
	for it in items:
		add_to(tmp, it["id"], int(it["n"]), int(it["lv"]))
	var kept := []
	for it in tmp:
		if it != null:
			kept.append(it)
	kept.sort_custom(func(x, y):
		var kx := SORT_ORDER.find(item(x["id"])["k"])
		var ky := SORT_ORDER.find(item(y["id"])["k"])
		kx = 99 if kx < 0 else kx
		ky = 99 if ky < 0 else ky
		if kx != ky:
			return kx < ky
		var nx: String = item(x["id"])["n"]
		var ny: String = item(y["id"])["n"]
		if nx != ny:
			return nx < ny
		return int(x["lv"]) > int(y["lv"]))
	for k in kept.size():
		a[from + k] = kept[k]
	changed.emit()


## Moves a whole stack from one array into another (merging), returns true if all moved.
func move_stack(src: Array, i: int, dst: Array) -> bool:
	var it = src[i]
	if it == null:
		return false
	var left := add_to(dst, it["id"], int(it["n"]), int(it["lv"]))
	if left == 0:
		src[i] = null
	else:
		it["n"] = left
	changed.emit()
	return left == 0


# ---------------- equipment ----------------

func eq_slot_for(id: String) -> String:
	var k: String = item(id)["k"]
	if k == "charm":
		if s["eq"].get("charm1") == null:
			return "charm1"
		if s["eq"].get("charm2") == null:
			return "charm2"
		return "charm1"
	if k in EQ_SLOTS:
		return k
	return ""


func equip(i: int) -> void:
	var it = s["inv"][i]
	if it == null:
		return
	var slot := eq_slot_for(it["id"])
	if slot == "":
		return
	var old = s["eq"].get(slot)
	s["eq"][slot] = it
	s["inv"][i] = old
	# one weapon at a time: a sword, a bow or a staff
	var other: String = {"sword": "ranged", "ranged": "sword"}.get(slot, "")
	if other != "" and s["eq"].get(other) != null:
		var o = s["eq"][other]
		s["eq"][other] = null
		if s["inv"][i] == null:
			s["inv"][i] = o
		elif add_to(s["inv"], o["id"], 1, int(o["lv"])) > 0:
			overflow.emit(o["id"], 1, int(o["lv"]))
	Sfx.play("equip")
	changed.emit()


## Which weapon slot is in use ("sword" or "ranged"), or "" for none.
func weapon_slot() -> String:
	if s["eq"].get("sword") != null:
		return "sword"
	if s["eq"].get("ranged") != null:
		return "ranged"
	return ""


## "melee", "ranged" or "magic": how the equipped weapon fights.
func weapon_style() -> String:
	var it = s["eq"].get("ranged")
	if s["eq"].get("sword") == null and it != null:
		return "magic" if item(it["id"]).get("magic", false) else "ranged"
	return "melee"


func unequip(slot: String) -> void:
	var it = s["eq"].get(slot)
	if it == null:
		return
	if add_to(s["inv"], it["id"], 1, int(it["lv"])) == 0:
		s["eq"][slot] = null
		changed.emit()
	else:
		toast.emit("Your bag is full.", Color("ff5470"))


func pick_tier() -> int:
	var p = s["eq"].get("pick")
	if p == null:
		return -1
	return int(item(p["id"]).get("tier", 0))


func item_stats(it: Dictionary) -> Dictionary:
	var base: Dictionary = item(it["id"]).get("stats", {})
	var m := 1.0 + 0.12 * int(it.get("lv", 0))
	var out := {}
	for k in base:
		if k in ["chain", "pierce", "poison", "burn", "freeze"] or k.begins_with("acc_"):
			out[k] = base[k]
		else:
			out[k] = float(base[k]) * m
	return out


func upgrade_cost(it: Dictionary) -> Dictionary:
	var t: int = item(it["id"]).get("tier", 0)
	var lv: int = int(it.get("lv", 0))
	var n := ceili(3.0 * pow(1.3, lv) * (1.0 - float(stats().get("t_upcost", 0.0)) / 100.0))
	if t <= 0:
		return {"wood": n * 2, "stone": n * 2}
	var c := {}
	var up: Dictionary = item(it["id"]).get("up", {})
	if up.is_empty():
		c[D.METALS[t - 1]["id"] + "_bar"] = n
	for k in up:
		c[k] = n * int(up[k])
	if lv >= 5 and lv % 5 == 4:
		c[D.GEMS[t - 1]["id"]] = 1 + lv / 10
	return c


func upgrade(slot: String) -> bool:
	var it = s["eq"].get(slot)
	if it == null:
		return false
	var c := upgrade_cost(it)
	if not can_afford(c):
		return false
	for k in c:
		remove_from(s["inv"], k, int(c[k]))
	it["lv"] = int(it["lv"]) + 1
	stat_add("upgrades")
	Sfx.play("forge")
	changed.emit()
	return true


# ---------------- stats ----------------

func stats() -> Dictionary:
	if not _dirty and not _stats.is_empty():
		return _stats
	var f := {"melee": 0.0, "ranged": 0.0, "mine": 0.0, "armor": 0.0, "maxhp": 0.0, "speedp": 0.0, "light": 0.0, "regen": 0.0,
		"luck": 0.0, "dmgp": 0.0, "minep": 0.0, "mspeed": 0.0, "armorp": 0.0, "crit": 5.0, "critd": 50.0, "allp": 0.0, "xpp": 0.0,
		"thorns": 0.0, "poison": 0.0, "burn": 0.0, "chain": 0.0, "freeze": 0.0, "pierce": 0.0, "arc": 0.0, "meleep": 0.0,
		"rangedp": 0.0, "forage": 0.0, "hunger": 0.0, "magic": 0.0, "magicp": 0.0, "maxmana": 0.0, "manareg": 0.0,
		"minionp": 0.0, "explp": 0.0, "fishing": 0.0, "acc_melee": 0.0, "acc_ranged": 0.0, "acc_magic": 0.0}
	# talents
	for sk in D.SKILLS:
		var ranks: Array = s["sk"][sk["id"]].get("t", [])
		for i in mini(ranks.size(), 8):
			if int(ranks[i]) > 0:
				var tal: Array = sk["t"][i]
				f[tal[3]] = float(f.get(tal[3], 0.0)) + float(tal[4]) * int(ranks[i])
	for bgd in D.BACKGROUNDS:
		if bgd["id"] == s.get("bg", ""):
			for k in bgd["stats"]:
				f[k] = float(f.get(k, 0.0)) + float(bgd["stats"][k])
	for slot in EQ_SLOTS:
		var it = s["eq"].get(slot)
		if it == null:
			continue
		var st := item_stats(it)
		for k in st:
			if slot == "pick" and k == "melee":
				continue
			f[k] = float(f.get(k, 0.0)) + st[k]
	for sk in D.SKILLS:
		f[sk["stat"]] = float(f.get(sk["stat"], 0.0)) + float(sk["per"]) * int(s["sk"][sk["id"]]["lv"])
	for r in D.RELICS:
		if r[0] in s["relics"]:
			f[r[2]] += float(r[3])
	var b: Dictionary = s.get("buff", {})
	if not b.is_empty() and float(b.get("t", 0.0)) > 0.0:
		for m in D.MEALS:
			if m["id"] == b.get("id"):
				for k in m["buff"]:
					f[k] = float(f.get(k, 0.0)) + float(m["buff"][k]) * (1.0 + float(f.get("t_buffpow", 0.0)) / 100.0)
	var hl := hearth_level()
	if hl >= 7:
		f["allp"] += SUNFIRE_ALL # the Sunfire Blessing
	var all: float = f["allp"]
	var out := f.duplicate()
	out["maxhp"] = (100.0 + f["maxhp"] + hl * 15.0) * (1.0 + (all + float(f.get("t_hpp", 0.0))) / 100.0)
	out["armor"] = f["armor"] * (1.0 + (f["armorp"] + all) / 100.0)
	var pk = s["eq"].get("pick")
	var pick_melee := 0.0
	if pk != null:
		pick_melee = float(item_stats(pk).get("melee", 0.0))
	var melee := maxf(f["melee"], pick_melee) if f["melee"] > 0.0 else maxf(pick_melee, 3.0)
	out["melee"] = melee * (1.0 + (f["dmgp"] + f["meleep"] + all) / 100.0)
	out["ranged"] = f["ranged"] * (1.0 + (f["dmgp"] + f["rangedp"] + all) / 100.0)
	out["ranged"] += float(f["fishing"]) * float(f.get("t_harpoon", 0.0)) / 100.0
	out["magic"] = f["magic"] * (1.0 + (f["dmgp"] + f["magicp"] + all) / 100.0)
	out["maxmana"] = 100.0 + f["maxmana"]
	out["manareg"] = 7.0 * (1.0 + (f["manareg"] + all * 0.5) / 100.0)
	out["minionp"] = f["minionp"] + f["dmgp"] + all
	out["explp"] = f["explp"] + f["dmgp"] + all
	out["mine"] = maxf(f["mine"], 4.0) * (1.0 + (f["minep"] + all) / 100.0)
	out["mspeed"] = 1.0 + (f["mspeed"] + all * 0.5) / 100.0
	out["speed"] = 4.4 * (1.0 + minf(f["speedp"] + all * 0.5, 120.0) / 100.0)
	out["light"] = 7.5 + f["light"]
	out["regen"] = f["regen"] + 0.08
	out["crit"] = minf(f["crit"] + all * 0.3, 90.0)
	out["critd"] = f["critd"] + all
	out["luck"] = f["luck"] + all
	out["pick"] = pick_tier()
	_stats = out
	_dirty = false
	return out


## Chance (0-1) that an attack of this style lands on a creature from this ring.
func hit_chance(style: String, ring: int) -> float:
	var acc: float = float(stats().get("acc_" + style, 0.0))
	return clampf((D.BASE_HIT + acc) / 100.0 - 0.03 * ring, 0.05, 0.99)


## The wandering trader's wares: everyday goods for how far you've come, and once
## in a long while something rare. Each entry is {id, n, lv, price, rare}.
func trader_stock(rng: RandomNumberGenerator) -> Array:
	var hl := hearth_level()
	var tc := clampi(hl + 1, 1, 8)
	var out := []
	var add := func(id: String, n: int, lv: int = 0, rare: bool = false) -> void:
		var mul := 2.0 if rare else 3.0
		out.append({"id": id, "n": n, "lv": lv, "price": maxi(1, roundi(item_value(id, lv) * mul)) * n, "rare": rare})
	var meals := []
	for m in D.MEALS:
		meals.append(m["id"])
	for i in 2:
		add.call(meals[rng.randi() % meals.size()], rng.randi_range(1, 3))
	add.call("tonic_%d" % rng.randi_range(1, clampi(1 + hl / 2, 1, 4)), rng.randi_range(2, 4))
	add.call(D.METALS[rng.randi() % tc]["id"] + "_bar", rng.randi_range(3, 8))
	var t := rng.randi_range(1, tc)
	add.call(D.LEATHERS[t - 1][0] if rng.randf() < 0.5 else D.CLOTHS[t - 1][2], rng.randi_range(2, 5))
	add.call("bomb" if rng.randf() < 0.6 else "return_rune", rng.randi_range(1, 3))
	# one piece of gear of the tier you're at
	var styles := ["%s_%d", "hide_%s_%d", "robe_%s_%d"]
	var slot: String = D.ARMOUR_SLOTS[rng.randi() % D.ARMOUR_SLOTS.size()]
	var gid: String = styles[rng.randi() % 3] % [slot, maxi(1, tc - 1)]
	if ITEMS_OK(gid):
		add.call(gid, 1)
	# rarely, something you couldn't make yet
	if rng.randf() < 0.06:
		var rt := mini(8, tc + 1)
		var pool := ["sword_%d" % rt, "ranged_%d" % rt, "staff_%d" % rt, D.GEMS[rt - 1]["id"] + "_charm",
			styles[rng.randi() % 3] % [D.ARMOUR_SLOTS[rng.randi() % 5], rt]]
		var rid: String = pool[rng.randi() % pool.size()]
		if ITEMS_OK(rid):
			add.call(rid, 1, rng.randi_range(2, 5), true)
	return out


static func ITEMS_OK(id: String) -> bool:
	return D.ITEMS.has(id)


## Buy entry i of the trader's stock. Returns true on success.
func trader_buy(i: int) -> bool:
	var stock: Array = s["trader"]["stock"]
	if i < 0 or i >= stock.size():
		return false
	var e: Dictionary = stock[i]
	if count("coin") < int(e["price"]):
		return false
	var left := add_item(e["id"], int(e["n"]), int(e["lv"]), true)
	if left > 0:
		# no room: take back what fit
		remove_from(s["inv"], e["id"], int(e["n"]) - left)
		return false
	remove_from(s["inv"], "coin", int(e["price"]))
	stock.remove_at(i)
	Sfx.play("pickup")
	changed.emit()
	return true


## Sell n from inventory slot i. Returns the coins earned.
func trader_sell(i: int, n: int) -> int:
	var it = s["inv"][i]
	if it == null or it["id"] == "coin":
		return 0
	n = mini(n, int(it["n"]))
	var got: int = item_value(it["id"], int(it.get("lv", 0))) * n
	it["n"] = int(it["n"]) - n
	if int(it["n"]) <= 0:
		s["inv"][i] = null
	add_item("coin", got)
	Sfx.play("pickup")
	changed.emit()
	return got


## What the trader pays for one of these. Buying costs three times as much.
static func item_value(id: String, lv: int = 0) -> int:
	var I := item(id)
	if id == "coin":
		return 1
	var t: float = float(I.get("tier", 0))
	var k: String = I["k"]
	var base := 1.0
	match k:
		"mat":
			base = 1.5
			if id.ends_with("_bar"):
				base = 5.0
			for g in D.GEMS:
				if g["id"] == id:
					base = 20.0
		"food":
			base = 2.0 + float(I.get("heal", 0.0)) * 20.0
		"potion", "bomb", "rune":
			base = 6.0
		"place":
			base = 4.0
		_:
			base = 14.0
	var v := base * pow(t + 1.0, 1.6) * (1.0 + 0.3 * lv)
	if I.get("unique", false):
		v *= 5.0
	return maxi(1, roundi(v))


func armor_mult(dmg: float) -> float:
	var a: float = stats()["armor"]
	return 3.0 * dmg / (a + 3.0 * dmg)


# ---------------- skills ----------------

static func xp_need(lv: int) -> float:
	return 30.0 * pow(1.045, lv)


func skill_def(skill: String) -> Dictionary:
	for sk in D.SKILLS:
		if sk["id"] == skill:
			return sk
	return {}


func add_xp(skill: String, amt: float) -> void:
	if not s["sk"].has(skill):
		return
	var k: Dictionary = s["sk"][skill]
	if int(k["lv"]) >= D.SKILL_CAP:
		return
	k["xp"] = float(k["xp"]) + amt * (1.0 + float(stats()["xpp"]) / 100.0)
	var up := false
	var pts_before := talent_points(skill)
	while int(k["lv"]) < D.SKILL_CAP and float(k["xp"]) >= xp_need(int(k["lv"])):
		k["xp"] = float(k["xp"]) - xp_need(int(k["lv"]))
		k["lv"] = int(k["lv"]) + 1
		up = true
	if int(k["lv"]) >= D.SKILL_CAP:
		k["xp"] = 0.0
	if up:
		var sk := skill_def(skill)
		var gained := talent_points(skill) - pts_before
		if gained > 0:
			toast.emit("%s level %d: +%d talent point%s" % [sk["n"], k["lv"], gained, "s" if gained > 1 else ""], Color("ffcc4d"))
		else:
			toast.emit("%s level %d" % [sk["n"], k["lv"]], Color("ffcc4d"))
		Sfx.play("level")
		_dirty = true
		changed.emit()


## Talent points earned (1 per 5 levels, +5 at the cap) minus those spent.
func talent_points(skill: String) -> int:
	var e: Dictionary = s["sk"][skill]
	var lv := int(e["lv"])
	var earned := lv / 5 + (5 if lv >= D.SKILL_CAP else 0)
	var spent := 0
	for r in e.get("t", []):
		spent += int(r)
	return earned - spent


func talent_points_all() -> int:
	var n := 0
	for sk in D.SKILLS:
		n += maxi(0, talent_points(sk["id"]))
	return n


func talent_rank(skill: String, i: int) -> int:
	var tl: Array = s["sk"][skill].get("t", [])
	return int(tl[i]) if i < tl.size() else 0


func talent_open(skill: String, i: int) -> bool:
	var req: Array = D.TALENT_REQ[i]
	if req.is_empty():
		return true
	for j in req:
		if talent_rank(skill, j) >= D.TALENT_MAX:
			return true
	return false


func learn_talent(skill: String, i: int) -> bool:
	if talent_points(skill) <= 0 or not talent_open(skill, i) or talent_rank(skill, i) >= D.TALENT_MAX:
		return false
	var tl: Array = s["sk"][skill]["t"]
	tl[i] = int(tl[i]) + 1
	_dirty = true
	Sfx.play("level")
	changed.emit()
	return true


## Refunds every point in one tree. Levels stay.
func reset_talents(skill: String) -> void:
	s["sk"][skill]["t"] = [0, 0, 0, 0, 0, 0, 0, 0]
	_dirty = true
	changed.emit()


func skill_lv(skill: String) -> int:
	return int(s["sk"][skill]["lv"])


# ---------------- hearth & bosses ----------------

# ---------------- hidden altars ----------------
# Boss altars aren't marked until you find them. If one stays hidden long enough
# (time spent in its ring or deeper), Wick senses the way and marks it.

## Seconds of searching before Wick marks a ring's altar: 30 min, then 30 more per ring.
static func hunt_need(idx: int) -> float:
	return 1800.0 * (idx + 1)


func hunt_time(idx: int) -> float:
	return float(s["hunt"].get(str(idx), 0.0))


func altar_hinted(idx: int) -> bool:
	return idx < 100 and hunt_time(idx) >= hunt_need(idx)


## Whether this altar shows on the map and compass.
func altar_known(a: Dictionary) -> bool:
	var idx: int = a["idx"]
	var c: Vector2i = a["c"]
	return boss_kills(idx) > 0 or altar_hinted(idx) or world.was_seen(c.x, c.y)


func hearth_level() -> int:
	var n := 0
	for r in D.BIOMES.size() - 1:
		if int(s["bosses"].get(str(r), 0)) > 0:
			n += 1
	return n


func boss_kills(idx: int) -> int:
	if idx >= 100:
		return int(s["echo"].get(str(idx), 0))
	return int(s["bosses"].get(str(idx), 0))


func queue_story(key: String) -> void:
	if s["story"].has(key) or key in s["pending"]:
		return
	s["pending"].append(key)


# ---------------- crafting ----------------

func recipe_ok(r: Dictionary) -> bool:
	return hearth_level() >= int(r["hl"]) and can_afford(r["cost"])


func craft(r: Dictionary, times: int = 1) -> int:
	var made := 0
	for i in times:
		if not recipe_ok(r):
			break
		var st := stats()
		if randf() * 100.0 >= float(st.get("t_refund", 0.0)):
			for k in r["cost"]:
				remove_from(s["inv"], k, int(r["cost"][k]))
		var out: String = r["out"]
		var n := int(r["n"])
		var I: Dictionary = item(out)
		if I.get("k") == "place" and randf() * 100.0 < float(st.get("t_mason", 0.0)):
			n *= 2
		if r["st"] == "alchemy" and randf() * 100.0 < float(st.get("t_brew", 0.0)):
			n += 1
		if out.ends_with("_bar") and randf() * 100.0 < float(st.get("t_smelt", 0.0)):
			n += 1
		if r["st"] == "cookpot" and randf() * 100.0 < float(st.get("t_extrameal", 0.0)):
			n += 1
		add_item(out, n)
		made += 1
		stat_add("crafted")
		var tier := float(I.get("tier", 0))
		if out.ends_with("_bar"):
			progress("smelt", int(r["n"]))
			add_xp("crafting", 2.0 + tier)
		elif r["st"] == "cookpot":
			progress("cook", 1)
			add_xp("cooking", 6.0)
		else:
			progress("craft", 1)
			add_xp("crafting", 4.0 + tier * 2.0)
	if made > 0:
		Sfx.play("craft")
		changed.emit()
	return made


func max_craft(r: Dictionary) -> int:
	if hearth_level() < int(r["hl"]):
		return 0
	var n := 9999
	for k in r["cost"]:
		n = mini(n, count(k) / int(r["cost"][k]))
	return n


# ---------------- loot ----------------

func roll_loot(ring: int, kind: String, rng: RandomNumberGenerator) -> Array:
	var out := []
	var B: Dictionary = D.BIOMES[ring]
	var luck: float = stats()["luck"]
	if kind == "pot":
		var r := rng.randf()
		if r < 0.3:
			out.append([D.ring_ore(ring), rng.randi_range(1, 3)])
		elif r < 0.5:
			out.append([B["food"], 1])
		elif r < 0.7:
			out.append(["torch", rng.randi_range(1, 2)])
		elif r < 0.85:
			out.append(["wood", rng.randi_range(2, 4)])
		else:
			out.append([B["mat"], 1])
		if rng.randf() < luck / 100.0:
			out.append(out[0].duplicate())
	elif kind == "cache":
		out.append([D.ring_bar(ring), rng.randi_range(3, 6)])
		out.append([B["food"], rng.randi_range(2, 4)])
		if rng.randf() < 0.45:
			out.append([B["gem"], 1])
		if rng.randf() < 0.5:
			out.append([D.POTIONS[mini(ring / 2, 3)]["id"], rng.randi_range(1, 2)])
		if rng.randf() < 0.4:
			out.append(["return_rune", 1])
		if rng.randf() < 0.35 + luck / 300.0:
			var rel := random_relic(rng)
			if rel != "":
				out.append(["relic:" + rel, 1])
	return out


func random_relic(rng: RandomNumberGenerator) -> String:
	var left := []
	for r in D.RELICS:
		if not r[0] in s["relics"]:
			left.append(r[0])
	if left.is_empty():
		return ""
	return left[rng.randi() % left.size()]


func give_relic(id: String) -> void:
	if id in s["relics"]:
		return
	s["relics"].append(id)
	for r in D.RELICS:
		if r[0] == id:
			toast.emit("Relic found: %s" % r[1], Color("ffcc4d"))
	Sfx.play("relic")
	changed.emit()


# ---------------- requests (quests) ----------------

const Q_TYPES := {
	"mine": ["Dig out %d walls", "pickaxe"], "kill": ["Defeat %d creatures", "sword"], "harvest": ["Harvest %d plants", "sprout"],
	"smelt": ["Smelt %d bars", "flame"], "explore": ["Explore %d new tiles", "compass"], "craft": ["Craft %d items", "hammer"],
	"cook": ["Cook %d meals", "utensils"], "have": ["Bring %d %s to the hearth", "package"],
}


func make_quest(rng: RandomNumberGenerator) -> Dictionary:
	var hl := hearth_level()
	var types := ["mine", "kill", "harvest", "smelt", "explore", "craft", "have"]
	if hl >= 1:
		types.append("cook")
	var t: String = types[rng.randi() % types.size()]
	var n := 0
	var target := ""
	match t:
		"mine": n = 40 + 25 * hl
		"kill": n = 15 + 10 * hl
		"harvest": n = 10 + 5 * hl
		"smelt": n = 8 + 6 * hl
		"explore": n = 300 + 200 * hl
		"craft": n = 4 + hl
		"cook": n = 2 + hl / 2
		"have":
			var ring := mini(hl, D.BIOMES.size() - 1)
			target = D.ring_ore(ring)
			n = 20 + 10 * hl
	var tier := mini(hl, D.METALS.size() - 1)
	var reward := [[D.METALS[tier]["id"] + "_bar", 4 + 2 * hl]]
	var extra := rng.randf()
	if extra < 0.3:
		reward.append([D.GEMS[tier]["id"], 1 + hl / 3])
	elif extra < 0.6:
		reward.append([D.POTIONS[mini(hl / 2, 3)]["id"], 2])
	else:
		reward.append([D.BIOMES[tier]["food"], 4])
	if rng.randf() < 0.15:
		reward.append(["relic", 1])
	return {"t": t, "n": n, "have": 0, "target": target, "reward": reward, "xp": 30.0 + 20.0 * hl}


func ensure_quests() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	while s["quests"].size() < 3:
		s["quests"].append(make_quest(rng))


func quest_text(q: Dictionary) -> String:
	var t: String = q["t"]
	if t == "have":
		return Q_TYPES[t][0] % [int(q["n"]), item(q["target"])["n"]]
	return Q_TYPES[t][0] % int(q["n"])


func progress(t: String, n: float = 1.0) -> void:
	for q in s["quests"]:
		if q["t"] == t and float(q["have"]) < float(q["n"]):
			q["have"] = minf(float(q["have"]) + n, float(q["n"]))
			if float(q["have"]) >= float(q["n"]):
				toast.emit("Request ready: " + quest_text(q), Color("4cf0a0"))


func _progress_have(_id: String) -> void:
	for q in s["quests"]:
		if q["t"] == "have":
			q["have"] = minf(float(count(q["target"])), float(q["n"]))


func quest_ready(q: Dictionary) -> bool:
	if q["t"] == "have":
		return count(q["target"]) >= int(q["n"])
	return float(q["have"]) >= float(q["n"])


func claim_quest(i: int) -> bool:
	var q: Dictionary = s["quests"][i]
	if not quest_ready(q):
		return false
	if q["t"] == "have":
		remove_from(s["inv"], q["target"], int(q["n"]))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for r in q["reward"]:
		if r[0] == "relic":
			var rel := random_relic(rng)
			if rel != "":
				give_relic(rel)
		else:
			add_item(r[0], int(r[1]))
	var sk: Array = ["mining", "melee", "foraging", "explorer", "vitality", "crafting", "cooking", "fishing", "explosives"]
	add_xp(sk[rng.randi() % sk.size()], float(q["xp"]))
	s["quests"].remove_at(i)
	s["qdone"] = int(s["qdone"]) + 1
	ensure_quests()
	Sfx.play("win")
	changed.emit()
	return true


func reroll_quest(i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	s["quests"][i] = make_quest(rng)
	changed.emit()
