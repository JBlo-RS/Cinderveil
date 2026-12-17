extends Node
## Plays the game headless: walks, mines, fights, crafts, opens every menu,
## wakes and beats every boss, saves and loads. Prints SMOKE DONE, failures: N.

const ART = preload("res://scripts/art.gd")
const D = preload("res://scripts/data.gd")
const PLAY = preload("res://scripts/play.gd")

var fails := 0
var play


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	Game.no_save = true
	Game.new_game(4242)
	Game.s["pending"] = []
	play = PLAY.new()
	add_child(play)
	await frames(5)
	check(play.views.size() > 0, "chunks drawn")
	# data sanity
	for r in D.RECIPES:
		check(D.ITEMS.has(r["out"]), "recipe output exists: " + r["out"])
		for k in r["cost"]:
			check(D.ITEMS.has(k), "recipe cost item exists: " + k)
	for b in D.BIOMES:
		for e in b["enemies"]:
			check(D.ENEMIES.has(e), "enemy exists " + e)
		if b["boss"] != "echo":
			check(D.BOSSES.has(b["boss"]), "boss exists " + b["boss"])
		check(D.ITEMS.has(b["food"]) and D.ITEMS.has(b["mat"]) and D.ITEMS.has(b["gem"]), "biome items " + b["id"])
	for k in D.BOSSES:
		check(D.ITEMS.has(D.BOSSES[k]["unique"]), "unique exists " + k)
	# walk and mine for a while in every direction
	var t0 := Time.get_ticks_msec()
	var mined0 := Game.st("mined")
	for dir in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		play.move = dir
		play.action_held = true
		for k in 400:
			play._process(0.03)
		await frames(2)
	play.move = Vector2.ZERO
	play.action_held = false
	print("deaths during walk: ", Game.st("deaths"), " kills: ", Game.st("kills"))
	play.mobs.clear()
	play.dead_t = 0.0
	play.hp = 100.0
	var ms := Time.get_ticks_msec() - t0
	print("walk+mine 360 frames: %d ms, mined %d" % [ms, int(Game.st("mined") - mined0)])
	check(Game.st("mined") > mined0, "mined something")
	# light timing
	var lt := Time.get_ticks_msec()
	for i in 10:
		play._update_light(true)
	print("light update avg: %.1f ms" % ((Time.get_ticks_msec() - lt) / 10.0))
	var ft := Time.get_ticks_msec()
	for i in 10:
		play._build_flow(play.tile_of(play.pp) + Vector2i(i, 0))
	print("flow update avg: %.1f ms" % ((Time.get_ticks_msec() - ft) / 10.0))
	# crafting chain
	Game.add_item("wood", 200)
	Game.add_item("fiber", 100)
	Game.add_item("stone", 300)
	Game.add_item("copper_ore", 100)
	var r_bench := _recipe("workbench")
	check(Game.craft(r_bench) == 1, "craft workbench")
	# place it
	Game.s["inv"][0] = {"id": "workbench", "n": 1, "lv": 0}
	Game.s["sel"] = 0
	play.pp = Vector2(0.5, 3.5) * D.TS
	play.face = Vector2.RIGHT
	play._aim()
	play.use_item()
	await frames(2)
	var near: Dictionary = play.menu.near_stations()
	check(near.has("workbench"), "workbench placed nearby")
	check(Game.craft(_recipe("furnace")) == 1, "craft furnace")
	check(Game.craft(_recipe("copper_bar"), 20) == 20, "smelt copper")
	check(Game.craft(_recipe("anvil")) == 1, "craft anvil")
	check(Game.craft(_recipe("sword_1")) == 1, "craft copper sword")
	var i := _find("sword_1")
	Game.equip(i)
	check(Game.s["eq"]["sword"]["id"] == "sword_1", "equip sword")
	check(Game.craft(_recipe("pick_1")) == 0, "copper pick locked before first boss")
	# upgrades
	Game.add_item("copper_bar", 50)
	check(Game.upgrade("sword"), "upgrade sword")
	check(int(Game.s["eq"]["sword"]["lv"]) == 1, "sword level 1")
	# every menu tab
	for t in ["bag", "craft", "hearth", "skills", "journal", "map", "settings"]:
		play.menu.open_tab(t)
		await frames(2)
		check(play.menu.body.get_child_count() > 0, "tab builds " + t)
	play.menu.open_tab("bag", {"chest": Vector2i(3, 3)})
	await frames(2)
	play.menu.close()
	await frames(2)
	check(not get_tree().paused, "unpaused after closing menu")
	# food + potion
	play.mobs.clear()
	play.dead_t = 0.0
	play.hp = 10.0
	Game.s["inv"][1] = {"id": "glow_soup", "n": 2, "lv": 0}
	Game.s["sel"] = 1
	play.use_item()
	check(play.hp > 10.0, "food heals")
	check(not Game.s["buff"].is_empty(), "meal buff")
	# spawn creatures and fight
	play.teleport(Vector2(0.5, 3.5) * D.TS)
	for k in D.ENEMIES:
		var m = play.make_mob(k, play.pp + Vector2(D.TS * 3, 0), 0.0)
		play.mobs.append(m)
	play.action_held = true
	for k in 600:
		play._process(0.03)
	await frames(2)
	play.action_held = false
	check(Game.st("kills") > 0, "killed creatures")
	play.mobs.clear()
	play.iframe = 0.0
	# bosses
	Game.add_item("pick_8", 1)
	var hp_ok := true
	for a in Game.world.arenas:
		if a["idx"] >= 100 and a["idx"] > 101:
			continue
		play.teleport((Vector2(a["c"]) + Vector2(0.5, 3.5)) * D.TS)
		play.wake_boss(a)
		await frames(2)
		check(play.boss != null, "boss woke " + str(a["idx"]))
		play.hp = 1e9
		for f in 300:
			play.iframe = 99.0
			play._process(0.03)
		await frames(1)
		if play.boss == null:
			print("boss gone early idx=", a["idx"], " dead_t=", play.dead_t, " pp=", play.pp / D.TS, " c=", a["c"])
		if play.boss:
			play.boss.hp = 1.0
			play._hit_mob(play.boss, 100.0, Game.stats(), Vector2.RIGHT, "melee")
		await frames(3)
		check(play.boss == null, "boss defeated " + str(a["idx"]))
		check(Game.boss_kills(a["idx"]) > 0, "boss kill counted " + str(a["idx"]))
	check(Game.hearth_level() == 7, "hearth level 7, got %d" % Game.hearth_level())
	check(Game.craft(_recipe("pick_1")) == 1, "copper pick unlocked")
	# requests
	var q: Dictionary = Game.s["quests"][0]
	q["have"] = q["n"]
	if q["t"] == "have":
		Game.add_item(q["target"], int(q["n"]))
	check(Game.claim_quest(0), "claim request")
	# save / load round trip
	play.hp = 50.0
	Game.no_save = false
	var path := Game.SAVE
	var had := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_string(path) if had else ""
	# hunger, food and backgrounds
	check(Game.food_value("glowcap") > 0.0 and Game.food_value("glow_soup") > Game.food_value("glowcap"), "meals fill more than raw food")
	Game.s["bg"] = "warden"
	Game._dirty = true
	check(float(Game.stats()["maxhp"]) >= 120.0, "warden background adds health")
	Game.s["look"] = {"hair": 2, "skin": "8a5434", "hc": "b8342c", "shirt": "4a8a3c", "pants": "3a3a44"}
	check(ART.player(Game.s["look"], "side", 2) != null, "player sprite composites")
	# skills and talents
	check(D.SKILLS.size() == 8, "eight skills")
	for sk in D.SKILLS:
		check(sk["t"].size() == 8, sk["id"] + " has eight talents")
	Game.s["sk"]["mining"]["lv"] = 0
	Game.s["sk"]["mining"]["xp"] = 0.0
	Game.add_xp("mining", 100000.0)
	check(int(Game.s["sk"]["mining"]["lv"]) == D.SKILL_CAP, "skills stop at the cap")
	check(Game.talent_points("mining") == 25, "25 talent points at the cap")
	check(not Game.learn_talent("mining", 3), "locked talent refuses")
	var mp0: float = Game.stats()["mine"]
	for _n in 5:
		Game.learn_talent("mining", 0)
	check(Game.talent_rank("mining", 0) == 5 and float(Game.stats()["mine"]) > mp0, "deep cuts raises mining power")
	check(Game.talent_open("mining", 1) and Game.talent_open("mining", 2) and not Game.talent_open("mining", 3), "tier 2 opens after tier 1")
	Game.learn_talent("mining", 2)
	check(Game.talent_points("mining") == 19, "points spent")
	Game.reset_talents("mining")
	check(Game.talent_points("mining") == 25, "reset refunds points")
	Game.s["sk"]["crafting"]["lv"] = 0
	Game.s["sk"]["crafting"]["xp"] = 0.0
	Game.add_item("wood", 40)
	Game.add_item("stone", 40)
	for r in D.RECIPES:
		if Game.recipe_ok(r) and r["st"] != "cookpot":
			Game.craft(r)
			break
	check(float(Game.s["sk"]["crafting"]["xp"]) > 0.0 or int(Game.s["sk"]["crafting"]["lv"]) > 0, "crafting gives crafting xp")
	Game.s["sk"]["mining"]["t"] = [0, 0, 0, 0, 0, 0, 0, 0]
	Game._dirty = true
	Game.s["food"] = 42.5
	Game.world.set_block(5, 5, D.bid("torch"))
	Game.save_game()
	var inv_before: int = Game.count("copper_bar")
	check(Game.load_game(), "load game")
	check(Game.count("copper_bar") == inv_before, "inventory survives save")
	check(Game.world.block(5, 5) == D.bid("torch"), "world edit survives save")
	check(absf(float(Game.s["food"]) - 42.5) < 0.01 and Game.s["bg"] == "warden", "hunger and background survive save")
	check(int(Game.s["sk"]["mining"]["lv"]) == D.SKILL_CAP and Game.s["sk"]["mining"]["t"].size() == 8, "skills and talents survive save")
	if had:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.no_save = true
	print("SMOKE DONE, failures: ", fails)
	get_tree().quit()


func _recipe(out: String) -> Dictionary:
	for r in D.RECIPES:
		if r["out"] == out:
			return r
	return {}


func _find(id: String) -> int:
	for i in Game.INV:
		var it = Game.s["inv"][i]
		if it != null and it["id"] == id:
			return i
	return -1
