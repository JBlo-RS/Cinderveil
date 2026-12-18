extends Node2D
## The running game: world view, player, creatures, bosses, projectiles, drops, light.

const D = preload("res://scripts/data.gd")
const U = preload("res://scripts/util.gd")
const ART = preload("res://scripts/art.gd")
const LIGHT = preload("res://scripts/light.gd")
const CHUNK_VIEW = preload("res://scripts/chunk_view.gd")
const HUD = preload("res://scripts/hud.gd")
const MENU = preload("res://scripts/menu.gd")
const TS := D.TS
const CH := 16
const FLOW_R := 22
const PR := 0.3 # player radius in tiles
const HUNGER := 0.11 # food lost per second
const HEARTH_AT := Vector2(0.5, 1.05) * D.TS # where the middle of the great hearth's dais sits
const HEARTH_SORT_Y := 1.0 * D.TS


class Mob:
	var id := ""
	var def := {}
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var kb := Vector2.ZERO
	var hp := 1.0
	var mhp := 1.0
	var dmg := 1.0
	var spd := 1.0
	var r := 0.4
	var ring := 0
	var pw := 1.0
	var state := ""
	var t := 0.0
	var cd := 0.0
	var hit_t := 0.0
	var poison := 0.0
	var burn := 0.0
	var freeze := 0.0
	var dot := 0.0
	var anim := 0.0
	var face := 1.0
	var tgt := Vector2.ZERO
	var boss := false
	var pat: Array = []
	var pi := 0
	var arena := {}
	var phase2 := false
	var hidden := false
	var beam_a := 0.0
	var aggro := false
	var home := Vector2.ZERO
	var wdir := Vector2.ZERO
	var wt := 0.0
	var lose := 0.0
	var beam_dir := 1.0
	var kills := 0
	var wave := 0
	var close_t := 0.0 # seconds the player has spent hugging this boss
	var note_t := 0.0 # cooldown for the "Weak" / "Resists" popups


class Shot:
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var dmg := 0.0
	var r := 0.18
	var col := Color.WHITE
	var life := 2.0
	var enemy := true
	var pierce := 0
	var fx := {}
	var hit := {}


class Minion:
	var p := Vector2.ZERO
	var life := 60.0
	var cd := 0.0
	var dmg := 1.0
	var col := Color.WHITE
	var t := 0.0
	var idx := 0


class Drop:
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var id := ""
	var n := 1
	var lv := 0
	var t := 0.0
	var z := 0.0
	var vz := 0.0


class Haz:
	var p := Vector2.ZERO
	var r := 1.0
	var t := 1.0
	var life := 0.0
	var dmg := 0.0
	var kind := "slam"
	var col := Color(1, 0.3, 0.3)
	var hit := false
	var a := 0.0
	var len := 0.0


var world
var floor_root: Node2D
var top_root: Node2D
var ent_layer: Node2D
var fx_layer: Node2D
var light_spr: Sprite2D
var cam: Camera2D
var hud
var menu
var views := {}
var light: LIGHT

var pp := Vector2.ZERO
var face := Vector2.DOWN
var move := Vector2.ZERO
var action_held := false
var hp := 100.0
var iframe := 0.0
var swing_cd := 0.0
var swing_t := 0.0
var swing_dir := Vector2.DOWN
var swing_kind := "pick"
var hungry_warned := false
var dash_t := 0.0
var dash_cd := 0.0
var still_t := 0.0 # seconds standing still (Still Hunter)
var rush_t := 0.0 # speed boost after breaking a wall (Rockfall Run)
var fury := 0 # Rising Fury stacks
var fury_t := 0.0
var mana := 100.0
var minions: Array = []
var fish := {} # fishing state; empty when not fishing
var blast_rush_t := 0.0 # Adrenaline
var fishfed_t := 0.0 # Fish Feast
var dash_v := Vector2.ZERO
var potion_cd := 0.0
var dead_t := 0.0
var walk_t := 0.0
var shake := 0.0
var aim_cell := Vector2i.ZERO
var aim_ok := false
var place_cell := Vector2i.ZERO
var place_ok := false
var in_boat := false # rowing: water is open, land is not
var sure_hit := false # tests: attacks never miss
var hurt_at := -99.0 # when you last took damage; regeneration slows right after
var interact_cell := Vector2i(999999, 0)
var interact_kind := ""

var mobs: Array = []
var shots: Array = []
var drops: Array = []
var hazards: Array = []
var texts: Array = []
var parts: Array = []
var boss: Mob = null

var flow := PackedInt32Array()
var flow_org := Vector2i.ZERO
var flow_cell := Vector2i(999999, 0)
var flow_t := 0.0
var light_t := 0.0
var light_cell := Vector2i(999999, 0)
var light_dirty := true
var seen_cell := Vector2i(999999, 0)
var light_task := -1
var spawn_t := 0.0
var chunk_t := 0.0
var cur_ring := -1
var deny_t := 0.0
var rng := RandomNumberGenerator.new()
var t_total := 0.0
var _redraw := {}


func _ready() -> void:
	rng.randomize()
	world = Game.world
	world.cell_changed.connect(_on_cell)
	floor_root = Node2D.new()
	add_child(floor_root)
	top_root = Node2D.new()
	top_root.z_index = 1
	add_child(top_root)
	ent_layer = Node2D.new()
	ent_layer.z_index = 2
	ent_layer.draw.connect(_draw_ents)
	add_child(ent_layer)
	fx_layer = Node2D.new()
	fx_layer.z_index = 4
	fx_layer.draw.connect(_draw_fx)
	add_child(fx_layer)
	light = LIGHT.new()
	light_spr = Sprite2D.new()
	light_spr.centered = false
	light_spr.z_index = 3
	light_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	light_spr.material = mat
	add_child(light_spr)
	cam = Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 9.0
	add_child(cam)
	hud = HUD.new()
	hud.play = self
	add_child(hud)
	menu = MENU.new()
	menu.play = self
	add_child(menu)
	var p: Array = Game.s["pos"]
	pp = Vector2(float(p[0]), float(p[1]))
	in_boat = bool(Game.s.get("boat", false)) or _on_water(pp)
	if _box_hits(pp, PR * TS, true):
		in_boat = false
		pp = Vector2(0.5, 2.6) * TS
	hp = clampf(float(Game.s.get("hp", 100.0)), 1.0, Game.stats()["maxhp"])
	cam.position = pp
	cam.reset_smoothing()
	Game.overflow.connect(func(id, n, lv): _spawn_drop(pp, id, n, lv))
	Game.toast.connect(func(t, c): hud.toast(t, c))
	_update_chunks(true)
	_update_light(true)
	Sfx.set_mood(0)
	_check_story()


func _on_cell(cell: Vector2i) -> void:
	var cc := Vector2i(floori(cell.x / float(CH)), floori(cell.y / float(CH)))
	_redraw[cc] = true
	# neighbours draw rims and faces from this cell
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var n: Vector2i = cell + d
		_redraw[Vector2i(floori(n.x / float(CH)), floori(n.y / float(CH)))] = true
	light_dirty = true
	flow_cell = Vector2i(999999, 0)


func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TS), floori(p.y / TS))


# ---------------- chunks ----------------

func _view_size() -> Vector2:
	return get_viewport_rect().size / cam.zoom


func _update_chunks(force: bool = false) -> void:
	var c := tile_of(pp)
	var cc := Vector2i(floori(c.x / float(CH)), floori(c.y / float(CH)))
	var vs := _view_size()
	var rx := int(ceil(vs.x / TS / CH / 2.0)) + 1
	var ry := int(ceil(vs.y / TS / CH / 2.0)) + 1
	var want := {}
	for y in range(cc.y - ry, cc.y + ry + 1):
		for x in range(cc.x - rx, cc.x + rx + 1):
			want[Vector2i(x, y)] = true
	for k in views.keys():
		if not want.has(k):
			for n in views[k]:
				n.queue_free()
			views.erase(k)
	for k in want:
		if not views.has(k):
			var a := CHUNK_VIEW.new()
			a.world = world
			a.cc = k
			a.mode = 0
			a.position = Vector2(k) * CH * TS
			floor_root.add_child(a)
			var b := CHUNK_VIEW.new()
			b.world = world
			b.cc = k
			b.mode = 1
			b.position = a.position
			top_root.add_child(b)
			views[k] = [a, b]
	world.drop_far(cc, maxi(rx, ry) + 3)


# ---------------- main loop ----------------

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	t_total += dt
	Game.s["time"] = float(Game.s["time"]) + dt
	_hunt(dt)
	_trader(dt)
	var st := Game.stats()
	if dead_t > 0.0:
		dead_t -= dt
		if dead_t <= 0.0:
			_respawn()
	else:
		_player(dt, st)
	_mobs(dt)
	_shots(dt)
	_minions(dt, st)
	_hazards(dt)
	_drops(dt)
	_fx(dt)
	# buff timer
	var b: Dictionary = Game.s.get("buff", {})
	if not b.is_empty():
		b["t"] = float(b["t"]) - dt
		if float(b["t"]) <= 0.0:
			Game.s["buff"] = {}
			Game.changed.emit()
	chunk_t -= dt
	if chunk_t <= 0.0:
		chunk_t = 0.25
		_update_chunks()
	for cc in _redraw:
		if views.has(cc):
			for n in views[cc]:
				n.queue_redraw()
	_redraw.clear()
	light_t -= dt
	var lc := tile_of(pp)
	if light_task != -1 and WorkerThreadPool.is_task_completed(light_task):
		WorkerThreadPool.wait_for_task_completion(light_task)
		light_task = -1
		_apply_light()
	if light_task == -1 and (light_dirty or lc != light_cell or light_t <= 0.0):
		_update_light()
	flow_t -= dt
	if flow_t <= 0.0 and lc != flow_cell and not mobs.is_empty():
		flow_t = 0.35
		_build_flow(lc)
	spawn_t -= dt
	if spawn_t <= 0.0:
		spawn_t = 1.2
		_spawn()
	_ring_check()
	cam.position = pp
	if shake > 0.0:
		shake = maxf(0.0, shake - dt * 18.0)
		if Game.setting("shake"):
			cam.offset = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * shake
	else:
		cam.offset = Vector2.ZERO
	Game.s["pos"] = [pp.x, pp.y]
	Game.s["boat"] = in_boat
	Game.s["hp"] = hp
	ent_layer.queue_redraw()
	fx_layer.queue_redraw()


func _update_light(sync: bool = false) -> void:
	if light_task != -1:
		if not WorkerThreadPool.is_task_completed(light_task) and not sync:
			return
		WorkerThreadPool.wait_for_task_completion(light_task)
		light_task = -1
		_apply_light()
	light_t = 0.25
	light_dirty = false
	light_cell = tile_of(pp)
	var vs := _view_size()
	light.resize(int(vs.x / TS) + 8, int(vs.y / TS) + 8)
	var st := Game.stats()
	var src := []
	if dead_t <= 0.0:
		src.append([pp / TS, Color(1.0, 0.93, 0.82), float(st["light"])])
	var hl := Game.hearth_level()
	src.append([Vector2(0.5, 0.5), Color(1.0, 0.86, 0.7), 13.0 + hl * 2.0])
	for m: Mob in mobs:
		if m.def.has("shot") or m.boss:
			src.append([m.p / TS, Color(m.def["c"]), 2.5 if not m.boss else 6.0])
	for s: Shot in shots:
		if not s.enemy:
			continue
		src.append([s.p / TS, s.col, 1.6])
	light.gather(world, light_cell, src)
	if sync:
		light.solve()
		_apply_light()
	else:
		light_task = WorkerThreadPool.add_task(light.solve, true)


func _apply_light() -> void:
	light.apply()
	light_spr.texture = light.tex
	light_spr.position = Vector2(light.org) * TS
	light_spr.scale = Vector2(TS, TS)
	light_spr.offset = Vector2.ZERO
	if light_cell == seen_cell and not light_dirty:
		return
	seen_cell = light_cell
	var newly: int = light.mark_seen(world, 0.12)
	if newly > 0:
		Game.stat_add("explored", newly)
		Game.progress("explore", newly)
		Game.add_xp("explorer", newly * 0.06)


func _exit_tree() -> void:
	if light_task != -1:
		WorkerThreadPool.wait_for_task_completion(light_task)
		light_task = -1


## Time spent looking for the current boss's altar; after a while Wick marks it.
func _hunt(dt: float) -> void:
	var hl := Game.hearth_level()
	if hl >= D.BIOMES.size() - 1 or cur_ring < hl or dead_t > 0.0:
		return
	var a: Dictionary = world.arenas[hl]
	if Game.altar_known(a) and not Game.altar_hinted(hl):
		return
	var k := str(hl)
	var before := Game.hunt_time(hl)
	Game.s["hunt"][k] = before + dt
	if before < Game.hunt_need(hl) and before + dt >= Game.hunt_need(hl):
		var bn: String = D.BOSSES[D.BIOMES[hl]["boss"]]["n"]
		hud.banner("Wick senses the way", "%s's altar is marked on your map" % bn)
		Sfx.play("relic")


## The wandering trader turns up near you every so often and stays a few minutes.
func _trader(dt: float) -> void:
	var T: Dictionary = Game.s["trader"]
	if float(T["left"]) > 0.0:
		T["left"] = float(T["left"]) - dt
		if float(T["left"]) <= 0.0:
			T["stock"] = []
			T["next"] = rng.randf_range(720.0, 1200.0)
			if (trader_pos() - pp).length() < TS * 20.0:
				hud.toast("The trader has packed up and moved on.", U.MUT)
		return
	if dead_t > 0.0 or in_boat or boss:
		return
	T["next"] = float(T["next"]) - dt
	if float(T["next"]) > 0.0:
		return
	# find open ground a few steps away
	var me := tile_of(pp)
	for tries in 30:
		var a := rng.randf() * TAU
		var dist := rng.randf_range(3.0, 5.5)
		var c := me + Vector2i(roundi(cos(a) * dist), roundi(sin(a) * dist))
		if world.solid(c.x, c.y) or world.block(c.x, c.y) != 0 or _water(c) or D.GROUNDS[world.ground(c.x, c.y)].get("hurt", false):
			continue
		T["x"] = (c.x + 0.5) * TS
		T["y"] = (c.y + 0.5) * TS
		T["left"] = 300.0
		T["stock"] = Game.trader_stock(rng)
		var rare := false
		for e in T["stock"]:
			if e.get("rare", false):
				rare = true
		hud.banner("A wandering trader", "has something special today" if rare else "is set up nearby for a few minutes")
		Sfx.play("relic")
		return
	T["next"] = 20.0


func trader_here() -> bool:
	return float(Game.s["trader"]["left"]) > 0.0


func trader_pos() -> Vector2:
	return Vector2(float(Game.s["trader"]["x"]), float(Game.s["trader"]["y"]))


func _ring_check() -> void:
	var c := tile_of(pp)
	var r: int = world.ring_at(c.x, c.y)
	if r == cur_ring:
		return
	cur_ring = r
	Sfx.set_mood(r)
	var B: Dictionary = D.BIOMES[r]
	hud.banner(B["n"], "Walls need a tier %d pickaxe" % r if r > Game.pick_tier() else "")
	if not r in Game.s["rings"]:
		Game.s["rings"].append(r)
		if r == D.BIOMES.size() - 1:
			Game.queue_story("beyond")
			_check_story()


func _check_story() -> void:
	if Game.s["pending"].is_empty():
		return
	var k: String = Game.s["pending"][0]
	Game.s["pending"].remove_at(0)
	Game.s["story"][k] = true
	if D.STORY.has(k):
		menu.dialogue(D.STORY[k][0], D.STORY[k][1])


# ---------------- player ----------------

func _player(dt: float, st: Dictionary) -> void:
	iframe = maxf(0.0, iframe - dt)
	swing_cd = maxf(0.0, swing_cd - dt)
	swing_t = maxf(0.0, swing_t - dt)
	dash_cd = maxf(0.0, dash_cd - dt)
	potion_cd = maxf(0.0, potion_cd - dt)
	deny_t = maxf(0.0, deny_t - dt)
	rush_t = maxf(0.0, rush_t - dt)
	blast_rush_t = maxf(0.0, blast_rush_t - dt)
	fishfed_t = maxf(0.0, fishfed_t - dt)
	mana = minf(float(st["maxmana"]), mana + float(st["manareg"]) * dt)
	_fishing(dt, st)
	fury_t = maxf(0.0, fury_t - dt)
	if fury_t <= 0.0:
		fury = 0
	still_t = still_t + dt if move.length() <= 0.15 else 0.0
	var mhp: float = st["maxhp"]
	# in a fight (hit in the last 6 seconds) your body barely recovers
	var calm := 0.15 if t_total - hurt_at < 6.0 else 1.0
	if hp < mhp * 0.5 and hp > 0.0:
		hp = minf(mhp, hp + mhp * float(st.get("t_mend", 0.0)) / 100.0 * dt * calm)
	# hunger: a full belly heals, an empty one stops regen and slows you down
	var food: float = maxf(0.0, float(Game.s.get("food", 100.0)) - dt * HUNGER * (1.0 - float(st.get("hunger", 0.0)) / 100.0))
	Game.s["food"] = food
	if food > 0.0:
		var bonus := 0.25 if food >= 60.0 else 0.0
		hp = minf(mhp, hp + mhp * (float(st["regen"]) + bonus) / 100.0 * dt * calm)
	if food < 20.0 and not hungry_warned:
		hungry_warned = true
		hud.toast("You're getting hungry. Eat something.", U.GOLD)
	elif food >= 30.0:
		hungry_warned = false
	# never get trapped inside something solid: step out to the nearest free spot
	if _box_hits(pp, PR * TS, true):
		pp = _unstick(pp)
	var mv := move
	if mv.length() > 1.0:
		mv = mv.normalized()
	if mv.length() > 0.15:
		face = mv.normalized()
	var spd: float = st["speed"] * TS
	if rush_t > 0.0:
		spd *= 1.0 + float(st.get("t_minerush", 0.0)) / 100.0
	if food <= 0.0:
		spd *= 0.85
	var gnd: Dictionary = D.GROUNDS[world.ground(floori(pp.x / TS), floori(pp.y / TS))]
	if in_boat:
		spd *= 1.0 + minf(float(st.get("t_wade", 0.0)), 100.0) / 100.0
	elif gnd["id"] == "ice":
		spd *= 1.25
	if dash_t > 0.0:
		dash_t -= dt
		pp = _move_box(pp, dash_v * dt, PR, true)
	else:
		pp = _move_box(pp, mv * spd * dt, PR, true)
		if mv.length() > 0.15:
			walk_t += dt * mv.length() * 9.0
			Game.stat_add("moved", dt)
	if gnd.get("hurt", false) and iframe <= 0.0 and dash_t <= 0.0:
		hurt(mhp * 0.08 + 5.0, Vector2.ZERO)
	_aim()
	if action_held:
		_action(st)


func _aim() -> void:
	aim_ok = false
	var base := pp
	for f in [0.55, 0.95, 1.35]:
		var c := tile_of(base + face * TS * f)
		var B: Dictionary = D.BLOCKS[world.block(c.x, c.y)]
		if B["kind"] != "air" and float(B["hp"]) > 0.0 and int(B["tier"]) < 99:
			aim_cell = c
			aim_ok = true
			break
		if B["solid"]:
			break
	place_ok = false
	var me := tile_of(pp)
	for f in [1.0, 1.45]:
		var c := tile_of(pp + face * TS * f)
		if c == me or _touches_player(c):
			continue
		if world.block(c.x, c.y) == 0:
			var g: Dictionary = D.GROUNDS[world.ground(c.x, c.y)]
			if not g.get("hurt", false) and g["id"] != "water":
				place_cell = c
				place_ok = true
		break
	# interactables within reach
	interact_kind = ""
	var best := 99.0
	if in_boat:
		# step ashore onto the nearest open land
		for y in range(-1, 2):
			for x in range(-1, 2):
				var c := me + Vector2i(x, y)
				if _water(c) or world.solid(c.x, c.y) or D.GROUNDS[world.ground(c.x, c.y)].get("hurt", false):
					continue
				var d := (Vector2(c) + Vector2(0.5, 0.5) - pp / TS).length()
				if d < 1.6 and d < best:
					best = d
					interact_cell = c
					interact_kind = "shore"
		return
	if trader_here() and (trader_pos() - pp).length() < TS * 1.9:
		interact_kind = "trader"
		interact_cell = tile_of(trader_pos())
		return
	for y in range(-2, 3):
		for x in range(-2, 3):
			var c := me + Vector2i(x, y)
			var B: Dictionary = D.BLOCKS[world.block(c.x, c.y)]
			var k: String = B["kind"]
			if not k in ["station", "chest", "cache", "hearth", "waystone", "altar", "planter", "boat"]:
				continue
			if k == "planter":
				var m: Dictionary = world.meta.get(c, {})
				if not m.has("crop") and not _sel_plantable():
					continue
			var d := (Vector2(c) + Vector2(0.5, 0.5) - pp / TS).length()
			var reach := 2.2 if k in ["hearth", "altar"] else 1.75
			if d < reach and d < best:
				best = d
				interact_cell = c
				interact_kind = k


func _sel_plantable() -> bool:
	var it = Game.selected()
	return it != null and Game.item(it["id"]).get("plant", false)


func _action(st: Dictionary) -> void:
	if swing_cd > 0.0 or dash_t > 0.0:
		return
	# 1. creatures in melee reach
	var target: Mob = null
	var td := 999.0
	for m: Mob in mobs:
		if m.hidden:
			continue
		var d := (m.p - pp).length() / TS - m.r
		if d < td:
			td = d
			target = m
	# one weapon at a time: a sword swings, a bow or staff shoots at any range
	var style := Game.weapon_style()
	if target and style != "melee" and td < 9.0 and _los(pp, target.p) and _can_fire():
		_fire(st, target)
		return
	if target and td < 1.25:
		_melee(st, (target.p - pp).normalized())
		return
	# 3. mine what we face
	if aim_ok:
		_mine(st, aim_cell)
		return
	_melee(st, face)


func _melee(st: Dictionary, dir: Vector2) -> void:
	face = dir
	swing_dir = dir
	swing_kind = "sword" if Game.s["eq"].get("sword") != null else "pick"
	swing_t = 0.22
	swing_cd = 0.42 / (1.0 + float(st.get("t_mspd", 0.0)) / 100.0)
	Sfx.play("swing", 1.0, -6.0)
	var arc := deg_to_rad(120.0 + float(st["arc"]))
	var reach := 1.45
	var hit_any := false
	for m: Mob in mobs.duplicate():
		if m.hidden:
			continue
		var to: Vector2 = m.p - pp
		if to.length() / TS > reach + m.r:
			continue
		if absf(dir.angle_to(to)) > arc * 0.5 and to.length() / TS > m.r + 0.3:
			continue
		if not _los(pp, m.p):
			continue
		_hit_mob(m, float(st["melee"]) + float(st["mine"]) * float(st.get("t_pickhand", 0.0)) / 100.0, st, dir, "melee")
		hit_any = true
	if hit_any:
		shake = maxf(shake, 3.0)


const SPELL_COST := 12.0


func _can_fire() -> bool:
	var it = Game.s["eq"].get("ranged")
	return it != null and (not Game.item(it["id"]).get("magic", false) or mana >= SPELL_COST)


func _cast(st: Dictionary, target: Mob) -> void:
	var it = Game.s["eq"]["ranged"]
	var I: Dictionary = Game.item(it["id"])
	var tier := int(I.get("tier", 1))
	var dir := (target.p - pp).normalized()
	face = dir
	swing_dir = dir
	swing_kind = "ranged"
	swing_t = 0.15
	swing_cd = 0.6
	mana -= SPELL_COST
	var dmg: float = st["magic"]
	if mana >= float(st["maxmana"]) * 0.8:
		dmg *= 1.0 + float(st.get("t_overcharge", 0.0)) / 100.0
	var casts := 2 if rng.randf() * 100.0 < float(st.get("t_echo", 0.0)) else 1
	var angs := [-0.22, 0.0, 0.22] if tier >= 5 else [0.0]
	for c in casts:
		for a in angs:
			var s := Shot.new()
			var d2 := dir.rotated(a + c * 0.08)
			s.p = pp + d2 * TS * 0.4
			s.v = d2 * TS * 11.0
			s.dmg = dmg if a == 0.0 else dmg * 0.5
			s.enemy = false
			s.life = 1.0
			s.r = 0.2
			s.col = Color(I["c"]).lightened(0.35)
			s.fx = {"kind": "magic", "splash": tier >= 3, "home": tier >= 7}
			shots.append(s)
	Sfx.play("shoot", 1.4, -4.0)


func _fire(st: Dictionary, target: Mob) -> void:
	if Game.item(Game.s["eq"]["ranged"]["id"]).get("magic", false):
		_cast(st, target)
		return
	var dir := (target.p - pp).normalized()
	face = dir
	swing_dir = dir
	swing_kind = "ranged"
	swing_t = 0.15
	swing_cd = 0.55 / (1.0 + float(st.get("t_rspd", 0.0)) / 100.0)
	var s := Shot.new()
	s.p = pp + dir * TS * 0.4
	s.v = dir * TS * 13.0
	s.dmg = st["ranged"]
	s.enemy = false
	s.life = 0.9
	s.r = 0.16
	var it = Game.s["eq"]["ranged"]
	s.col = Color(Game.item(it["id"])["c"])
	s.pierce = int(st["pierce"])
	if rng.randf() * 100.0 < float(st.get("t_pierce", 0.0)):
		s.pierce += 1
	if still_t >= 2.0:
		s.dmg *= 1.0 + float(st.get("t_still", 0.0)) / 100.0
	shots.append(s)
	Sfx.play("shoot", 1.0, -4.0)


func _mine(st: Dictionary, c: Vector2i) -> void:
	var B: Dictionary = D.BLOCKS[world.block(c.x, c.y)]
	var dir := (Vector2(c) + Vector2(0.5, 0.5) - pp / TS).normalized()
	face = dir if dir.length() > 0.1 else face
	swing_dir = face
	swing_kind = "pick"
	swing_t = 0.2
	swing_cd = 0.34 / float(st["mspeed"])
	if int(B["tier"]) > Game.pick_tier():
		if deny_t <= 0.0:
			deny_t = 1.5
			hud.toast("Too hard. Needs a tier %d pickaxe." % int(B["tier"]), U.BAD)
			Sfx.play("denied")
		_burst(Vector2(c) * TS + Vector2(TS, TS) * 0.5, Color(B["map"]), 3)
		return
	var dmg: float = st["mine"]
	if B["kind"] in ["plant", "breakable", "cache", "torch", "door", "planter"]:
		dmg = 9999.0
	var cur: float = world.dmg.get(c, 0.0) + dmg
	var center := Vector2(c) * TS + Vector2(TS, TS) * 0.5
	if cur >= float(B["hp"]):
		_break(c, B)
	else:
		world.dmg[c] = cur
		Sfx.play("mine", 1.0 + rng.randf() * 0.1, -4.0)
		_burst(center, Color(B["map"]), 4)
		_redraw[Vector2i(floori(c.x / float(CH)), floori(c.y / float(CH)))] = true


func _break(c: Vector2i, B: Dictionary) -> void:
	var center := Vector2(c) * TS + Vector2(TS, TS) * 0.5
	var k: String = B["kind"]
	var ring: int = world.ring_at(c.x, c.y)
	var m: Dictionary = world.meta.get(c, {})
	world.meta.erase(c)
	world.set_block(c.x, c.y, 0)
	_burst(center, Color(B["map"]), 10)
	Sfx.play("break", 1.0 + rng.randf() * 0.15, -2.0)
	var st := Game.stats()
	var luck: float = st["luck"]
	if B["drop"] != "":
		var n: int = B["dn"]
		if k == "plant" and rng.randf() * 100.0 < float(st["forage"]):
			n *= 2
		if k in ["ore", "wall"] and rng.randf() * 100.0 < luck * 0.5:
			n += 1
		if k == "ore" and rng.randf() * 100.0 < float(st.get("t_ore", 0.0)):
			n += 1
		if k == "plant" and rng.randf() * 100.0 < float(st.get("t_golden", 0.0)):
			n += 2
		_spawn_drop(center, B["drop"], n)
	if m.has("inv"):
		for it in m["inv"]:
			if it != null:
				_spawn_drop(center, it["id"], int(it["n"]), int(it["lv"]))
	if m.has("crop"):
		_spawn_drop(center, m["crop"], 1)
	match k:
		"wall", "ore", "veil":
			Game.stat_add("mined")
			Game.progress("mine", 1)
			Game.add_xp("mining", 1.0 + int(B.get("ring", 0)) * 0.6)
			if float(st.get("t_minerush", 0.0)) > 0.0:
				rush_t = 3.0
			hp = minf(float(st["maxhp"]), hp + float(st["maxhp"]) * float(st.get("t_mineheal", 0.0)) / 100.0)
			if rng.randf() * 100.0 < float(st.get("t_relic", 0.0)):
				var gem: String = D.GEMS[clampi(ring - 1, 0, D.GEMS.size() - 1)]["id"]
				_spawn_drop(center, gem, 1)
				hud.toast("Relic Finder: a gem!", U.GOLD)
		"plant":
			Game.stat_add("harvested")
			Game.progress("harvest", 1)
			Game.add_xp("foraging", 2.0)
			if float(st.get("t_snack", 0.0)) > 0.0:
				Game.s["food"] = minf(100.0, float(Game.s.get("food", 100.0)) + float(st["t_snack"]))
		"breakable":
			for d in Game.roll_loot(ring, "pot", rng):
				_loot_drop(center, d)
		"cache":
			# never opened: the treasure spills out. Opened: what's left fell out above.
			if not m.has("inv"):
				Sfx.play("relic")
				for d in Game.roll_loot(ring, "cache", rng):
					_loot_drop(center, d)
				Game.stat_add("caches")
				hud.toast("Treasure chest broken open!", U.GOLD)
			_spawn_drop(center, "chest", 1)


## First time a treasure chest is opened its loot is rolled into it, so it can be
## looted like any chest (relics are given straight away).
func open_cache(c: Vector2i) -> void:
	var m: Dictionary = world.meta.get(c, {})
	if m.has("inv"):
		return
	var inv := []
	inv.resize(Game.CHEST)
	var n := 0
	for d in Game.roll_loot(world.ring_at(c.x, c.y), "cache", rng):
		var id: String = d[0]
		if id.begins_with("relic:"):
			Game.give_relic(id.substr(6))
			continue
		inv[n] = {"id": id, "n": int(d[1]), "lv": 0}
		n += 1
	m["inv"] = inv
	world.meta[c] = m
	Sfx.play("relic")
	Game.stat_add("caches")


func _loot_drop(at: Vector2, d: Array) -> void:
	var id: String = d[0]
	if id.begins_with("relic:"):
		Game.give_relic(id.substr(6))
		return
	_spawn_drop(at, id, int(d[1]))


func use_item() -> void:
	if dead_t > 0.0:
		return
	var i := int(Game.s["sel"])
	var it = Game.s["inv"][i]
	if it == null:
		return
	var I: Dictionary = Game.item(it["id"])
	var k: String = I["k"]
	if not fish.is_empty():
		_fish_tap()
		return
	match k:
		"rod":
			_start_fish(I)
		"tome":
			_summon(I)
		"place":
			if I["place"] == "boat":
				if in_boat:
					return
				var bc := tile_of(pp + face * TS)
				if not _water(bc) or world.block(bc.x, bc.y) != 0:
					hud.toast("Face open water to launch the boat.", U.MUT)
					return
				world.set_block(bc.x, bc.y, D.bid("boat"))
				_consume(i)
				Sfx.play("place")
				hud.toast("Tap Board to climb in.", U.MUT)
				return
			if I.get("floor", "") == "bridge":
				var bc2 := tile_of(pp + face * TS)
				if in_boat:
					hud.toast("Go ashore to build a bridge.", U.MUT)
				elif not can_bridge(bc2):
					hud.toast("Bridges go on open water, joined to land or another bridge.", U.MUT)
				else:
					world.set_ground(bc2.x, bc2.y, D.gid("bridge"))
					_consume(i)
					Sfx.play("place")
				return
			if I.has("floor"):
				var c := tile_of(pp + face * TS)
				var g := D.gid(I["floor"])
				if world.ground(c.x, c.y) != g and not world.solid(c.x, c.y) and not _water(c):
					world.set_ground(c.x, c.y, g)
					_consume(i)
					Sfx.play("place")
				return
			if not place_ok:
				return
			for m: Mob in mobs:
				if tile_of(m.p) == place_cell:
					return
			var b := D.bid(I["place"])
			world.set_block(place_cell.x, place_cell.y, b)
			if I["place"] == "chest":
				var inv := []
				inv.resize(Game.CHEST)
				world.meta[place_cell] = {"inv": inv}
			elif I["place"] == "waystone":
				var n := 1
				for cm in world.meta.values():
					if cm.has("way"):
						n += 1
				world.meta[place_cell] = {"way": "Waystone %d" % n}
			_consume(i)
			Sfx.play("place")
			Game.stat_add("placed")
		"food", "potion":
			if k == "food" and I.get("plant", false) and interact_kind == "planter":
				var m: Dictionary = world.meta.get(interact_cell, {})
				if not m.has("crop"):
					world.meta[interact_cell] = {"crop": it["id"], "t0": Game.s["time"]}
					_consume(i)
					_redraw[Vector2i(floori(interact_cell.x / float(CH)), floori(interact_cell.y / float(CH)))] = true
					Sfx.play("place")
					return
			if k == "potion" and potion_cd > 0.0:
				hud.toast("Tonic ready in %ds" % ceili(potion_cd), U.MUT)
				return
			var mhp: float = Game.stats()["maxhp"]
			var fill := Game.food_value(it["id"]) if k == "food" else 0.0
			if k == "food" and not I.has("buff") and hp >= mhp - 0.5 and float(Game.s["food"]) >= 96.0:
				hud.toast("You're full.", U.MUT)
				return
			Game.s["food"] = minf(100.0, float(Game.s["food"]) + fill)
			var heal := mhp * float(I["heal"])
			var stt := Game.stats()
			if k == "potion":
				heal *= 1.0 + float(stt.get("t_tonic", 0.0)) / 100.0
			elif I.has("buff"):
				heal *= 1.0 + float(stt.get("t_mealheal", 0.0)) / 100.0
			hp = minf(mhp, hp + heal)
			if k == "potion":
				potion_cd = 10.0
			if I.has("buff"):
				Game.s["buff"] = {"id": it["id"], "t": 600.0 * (1.0 + float(Game.stats().get("t_buffdur", 0.0)) / 100.0)}
				hud.toast("%s: %s" % [I["n"], I["d"]], U.GOOD)
			Game.add_xp("vitality", 3.0)
			if str(it["id"]).begins_with("fish_") and float(stt.get("t_fishfeast", 0.0)) > 0.0:
				fishfed_t = 120.0
			_text(pp + Vector2(0, -TS), "+%d" % int(heal), U.GOOD)
			_consume(i)
			Sfx.play("eat")
			Game.changed.emit()
		"rune":
			_consume(i)
			teleport(Vector2(0.5, 2.5) * TS)
		"bomb":
			var bst := Game.stats()
			if rng.randf() * 100.0 < float(bst.get("t_nobomb", 0.0)):
				_text(pp + Vector2(0, -TS), "Spare fuse!", U.GOLD)
			else:
				_consume(i)
			var h := Haz.new()
			h.p = pp + face * TS * 2.2
			h.r = float(I.get("blast", 1.8)) * (1.0 + float(bst.get("t_radius", 0.0)) / 100.0)
			h.t = 1.1 * (1.0 - minf(float(bst.get("t_fuse", 0.0)), 60.0) / 100.0)
			h.kind = "bomb"
			h.dmg = 12.0 * pow(1.9, maxi(Game.pick_tier(), 1)) * float(I.get("mult", 4.0)) * (1.0 + float(bst["explp"]) / 100.0)
			h.col = Color(I["c"])
			h.a = 1.0 if I.get("fire", false) else 0.0
			hazards.append(h)
		_:
			if Game.eq_slot_for(it["id"]) != "":
				Game.equip(i)


func _consume(i: int) -> void:
	var it = Game.s["inv"][i]
	it["n"] -= 1
	if it["n"] <= 0:
		Game.s["inv"][i] = null
	Game.changed.emit()


func interact() -> void:
	if interact_kind == "":
		return
	var c := interact_cell
	match interact_kind:
		"trader":
			menu.open_tab("trade")
			return
		"boat":
			world.set_block(c.x, c.y, 0)
			in_boat = true
			pp = (Vector2(c) + Vector2(0.5, 0.5)) * TS
			Sfx.play("place")
			return
		"shore":
			var here := tile_of(pp)
			if world.block(here.x, here.y) == 0:
				world.set_block(here.x, here.y, D.bid("boat"))
			else:
				Game.add_item("boat", 1)
			in_boat = false
			pp = (Vector2(c) + Vector2(0.5, 0.5)) * TS
			Sfx.play("place")
			return
		"planter":
			var m: Dictionary = world.meta.get(c, {})
			if m.has("crop"):
				if Game.s["time"] - float(m["t0"]) >= 240.0:
					var n := 2 + (1 if rng.randf() * 100.0 < float(Game.stats()["forage"]) else 0)
					_spawn_drop(Vector2(c) * TS + Vector2(TS, TS) * 0.5, m["crop"], n)
					m["t0"] = Game.s["time"]
					Game.progress("harvest", n)
					Game.add_xp("foraging", 4.0)
					Sfx.play("pickup")
					_redraw[Vector2i(floori(c.x / float(CH)), floori(c.y / float(CH)))] = true
				else:
					hud.toast("Still growing (%ds)" % ceili(240.0 - (Game.s["time"] - float(m["t0"]))), U.MUT)
			else:
				use_item()
		"altar":
			_altar(c)
		_:
			menu.open_for(interact_kind, c)


func teleport(to: Vector2) -> void:
	pp = to
	_leave_boat()
	cam.position = pp
	cam.reset_smoothing()
	_update_chunks(true)
	light_dirty = true
	flow_cell = Vector2i(999999, 0)
	for m: Mob in mobs:
		if not m.boss:
			m.hp = 0.0
	mobs = mobs.filter(func(m): return m.boss and (m.p - pp).length() < TS * 30.0)
	if boss and not boss in mobs:
		boss = null
	Sfx.play("teleport")
	_burst(pp, Color("ffb060"), 20)
	fish = {}
	for mn: Minion in minions:
		mn.p = pp


func dodge() -> void:
	if dash_cd > 0.0 or dead_t > 0.0:
		return
	var dir := move.normalized() if move.length() > 0.2 else face
	dash_v = dir * TS * 15.0
	dash_t = 0.17
	dash_cd = 0.9 * (1.0 - minf(float(Game.stats().get("t_dashcd", 0.0)), 60.0) / 100.0)
	iframe = maxf(iframe, 0.3)
	Sfx.play("dash", 1.0, -6.0)


func hurt(dmg: float, from: Vector2) -> void:
	if iframe > 0.0 or dead_t > 0.0:
		return
	var st := Game.stats()
	if rng.randf() * 100.0 < float(st.get("t_dodge", 0.0)):
		iframe = 0.3
		_text(pp + Vector2(0, -TS * 0.8), "Dodged", U.MUT)
		return
	hurt_at = t_total
	var real := dmg * Game.armor_mult(dmg)
	if boss:
		real *= 1.0 - minf(float(st.get("t_bossres", 0.0)), 60.0) / 100.0
	if hp < float(st["maxhp"]) * 0.3:
		real *= 1.0 - minf(float(st.get("t_bulwark", 0.0)), 60.0) / 100.0
	real *= 1.0 - minf(float(st.get("t_minguard", 0.0)) * minions.size(), 40.0) / 100.0
	var shield := minf(real * minf(float(st.get("t_manashield", 0.0)), 60.0) / 100.0, mana)
	if shield > 0.0:
		mana -= shield
		real -= shield
	hp -= real
	iframe = 0.55
	shake = maxf(shake, 7.0)
	_text(pp + Vector2(0, -TS * 0.8), str(int(real)), U.BAD)
	Sfx.play("hurt")
	Sfx.vibrate(40)
	Game.add_xp("vitality", real / float(st["maxhp"]) * 12.0)
	if from != Vector2.ZERO:
		var k := (pp - from).normalized() * TS * 0.35
		pp = _move_box(pp, k, PR, true)
	if float(st["thorns"]) > 0.0 and from != Vector2.ZERO:
		for m: Mob in mobs:
			if (m.p - from).length() < TS * 0.2:
				_hit_mob(m, float(st["melee"]) * float(st["thorns"]) / 100.0, st, Vector2.ZERO, "thorns")
	if hp <= 0.0 and rng.randf() * 100.0 < float(st.get("t_cheat", 0.0)):
		hp = float(st["maxhp"]) * 0.2
		iframe = 1.5
		_text(pp + Vector2(0, -TS * 1.2), "Ember Heart!", U.GOLD, true)
		_burst(pp, Color("ffb04a"), 20)
		Sfx.play("relic")
	if hp <= 0.0:
		_die()


func _die() -> void:
	hp = 0.0
	dead_t = 2.5
	Sfx.play("death")
	Game.stat_add("deaths")
	hud.banner("You fell", "Wick pulls you back to the hearth")
	_burst(pp, Color("ff5470"), 30)


func _respawn() -> void:
	hp = Game.stats()["maxhp"]
	if boss:
		_reset_boss()
	teleport(Vector2(0.5, 2.5) * TS)
	iframe = 2.0


# ---------------- movement & collision ----------------

func _blocked(x: int, y: int, player: bool) -> bool:
	var B: Dictionary = D.BLOCKS[world.block(x, y)]
	if B["solid"]:
		return true
	if player:
		# water needs a boat, and a boat can't leave the water
		return _water(Vector2i(x, y)) != in_boat
	return B["kind"] == "door"


## The nearest cell centre (searching outwards) where the player fits.
func _unstick(p: Vector2) -> Vector2:
	var me := tile_of(p)
	for r in range(1, 8):
		var best := Vector2.ZERO
		var bd := 1e9
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(y)) != r:
					continue
				var q := (Vector2(me + Vector2i(x, y)) + Vector2(0.5, 0.5)) * TS
				if not _box_hits(q, PR * TS, true) and (q - p).length() < bd:
					bd = (q - p).length()
					best = q
		if bd < 1e9:
			return best
	return Vector2(0.5, 2.6) * TS


## True if any part of the player's body overlaps this cell, not just its centre.
func _touches_player(c: Vector2i) -> bool:
	var rr := PR * TS + 1.0
	var cell := Rect2(Vector2(c) * TS, Vector2(TS, TS))
	return cell.intersects(Rect2(pp - Vector2(rr, rr), Vector2(rr, rr) * 2.0))


func _water(c: Vector2i) -> bool:
	return D.GROUNDS[world.ground(c.x, c.y)]["id"] == "water"


## A bridge piece needs open water joined to land or another bridge.
func can_bridge(c: Vector2i) -> bool:
	if not _water(c) or world.block(c.x, c.y) != 0:
		return false
	for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = c + o
		if not _water(n) and not world.solid(n.x, n.y):
			return true
	return false


func _on_water(p: Vector2) -> bool:
	return _water(tile_of(p))


## Teleporting or dying out of a boat puts it back in your bag.
func _leave_boat() -> void:
	if in_boat:
		in_boat = false
		Game.add_item("boat", 1)


func _move_box(p: Vector2, d: Vector2, r: float, player: bool) -> Vector2:
	var rr := r * TS
	var steps := int(ceil(d.length() / (TS * 0.4))) if d.length() > 0.0 else 0
	if steps == 0:
		return p
	var sd := d / steps
	for i in steps:
		var nx := p + Vector2(sd.x, 0)
		if not _box_hits(nx, rr, player):
			p = nx
		var ny := p + Vector2(0, sd.y)
		if not _box_hits(ny, rr, player):
			p = ny
	return p


func _box_hits(p: Vector2, rr: float, player: bool) -> bool:
	var x0 := floori((p.x - rr) / TS)
	var x1 := floori((p.x + rr) / TS)
	var y0 := floori((p.y - rr) / TS)
	var y1 := floori((p.y + rr) / TS)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if _blocked(x, y, player):
				return true
	return false


## Clear line between two points: no wall on the way, and no squeezing
## diagonally between two walls that meet at a corner.
func _los(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	var n := int(d.length() / (TS * 0.2)) + 1
	var prev := Vector2i(floori(a.x / TS), floori(a.y / TS))
	for i in range(1, n + 1):
		var p := a + d * (float(i) / n)
		var c := Vector2i(floori(p.x / TS), floori(p.y / TS))
		if c == prev:
			continue
		if i < n and world.solid(c.x, c.y):
			return false
		if c.x != prev.x and c.y != prev.y and world.solid(c.x, prev.y) and world.solid(prev.x, c.y):
			return false
		prev = c
	return true


# ---------------- flow field (creature pathing) ----------------

var walk := PackedByteArray()
var bl_walk := PackedByteArray()


func _build_flow(center: Vector2i) -> void:
	flow_cell = center
	var n := FLOW_R * 2 + 1
	flow_org = center - Vector2i(FLOW_R, FLOW_R)
	flow.resize(n * n)
	flow.fill(9999)
	if bl_walk.is_empty():
		for b in D.BLOCKS:
			bl_walk.append(0 if b["solid"] or b["kind"] == "door" else 1)
	walk.resize(n * n)
	walk.fill(0)
	var cc0 := Vector2i(floori(flow_org.x / float(CH)), floori(flow_org.y / float(CH)))
	var cc1 := Vector2i(floori((flow_org.x + n - 1) / float(CH)), floori((flow_org.y + n - 1) / float(CH)))
	for cy in range(cc0.y, cc1.y + 1):
		for cx in range(cc0.x, cc1.x + 1):
			var bs: PackedInt32Array = world.chunk(Vector2i(cx, cy))["b"]
			var y0 := maxi(0, flow_org.y - cy * CH)
			var y1 := mini(CH, flow_org.y + n - cy * CH)
			var x0 := maxi(0, flow_org.x - cx * CH)
			var x1 := mini(CH, flow_org.x + n - cx * CH)
			for j in range(y0, y1):
				var row := (cy * CH + j - flow_org.y) * n - flow_org.x + cx * CH
				for i in range(x0, x1):
					walk[row + i] = bl_walk[bs[j * CH + i]]
	var q := PackedInt32Array()
	var ci := FLOW_R * n + FLOW_R
	flow[ci] = 0
	q.append(ci)
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		var x := i % n
		var y := i / n
		var dv := flow[i]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + d.x
			var ny: int = y + d.y
			if nx < 0 or ny < 0 or nx >= n or ny >= n:
				continue
			var j := ny * n + nx
			if flow[j] <= dv + 1 or walk[j] == 0:
				continue
			flow[j] = dv + 1
			q.append(j)


func _flow_at(c: Vector2i) -> int:
	var n := FLOW_R * 2 + 1
	var x := c.x - flow_org.x
	var y := c.y - flow_org.y
	if x < 0 or y < 0 or x >= n or y >= n or flow.size() != n * n:
		return 9999
	return flow[y * n + x]


func _path_dir(m: Mob) -> Vector2:
	var to := pp - m.p
	if to.length() < TS * 1.6 or _los(m.p, pp) and to.length() < TS * 7.0:
		return to.normalized()
	var c := tile_of(m.p)
	var best := _flow_at(c)
	var bd := Vector2.ZERO
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var nc: Vector2i = c + d
		var f := _flow_at(nc)
		if d.x != 0 and d.y != 0:
			if _flow_at(c + Vector2i(d.x, 0)) >= 9999 or _flow_at(c + Vector2i(0, d.y)) >= 9999:
				continue
		if f < best:
			best = f
			bd = (Vector2(nc) + Vector2(0.5, 0.5)) * TS - m.p
	if bd == Vector2.ZERO:
		return to.normalized() if to.length() < TS * 12.0 else Vector2.ZERO
	return bd.normalized()


# ---------------- creatures ----------------

func ring_power(c: Vector2i) -> float:
	var r: int = world.ring_at(c.x, c.y)
	var k := float(r)
	if r == D.BIOMES.size() - 1:
		k += maxf(0.0, (world.depth_at(c.x, c.y) - D.BIOMES[r - 1]["r"]) / 140.0)
	return k


func make_mob(id: String, at: Vector2, k: float) -> Mob:
	var d: Dictionary = D.ENEMIES[id]
	var m := Mob.new()
	m.id = id
	m.def = d
	m.p = at
	m.pw = k
	m.ring = int(k)
	m.mhp = float(d["hp"]) * pow(1.9, k)
	m.hp = m.mhp
	m.dmg = float(d["dmg"]) * pow(1.55, k)
	m.spd = float(d["spd"]) * TS
	m.r = float(d["r"])
	m.cd = rng.randf_range(0.5, 2.0)
	m.anim = rng.randf() * 10.0
	return m


## Farm animals amble about, run from you for a while when hit, and hens lay eggs.
func _graze(m: Mob, dt: float, to: Vector2, dist: float) -> void:
	if m.def.has("lays"):
		m.cd -= dt * 0.0 # cd already ticks in _mobs
		if m.cd <= 0.0:
			m.cd = rng.randf_range(50.0, 90.0)
			if dist < 20.0:
				_spawn_drop(m.p, m.def["lays"], 1)
	if m.aggro:
		m.lose += dt
		m.v = m.v.move_toward(-to.normalized() * m.spd * 1.6, TS * 12.0 * dt)
		if m.lose > 4.0:
			m.aggro = false
			m.lose = 0.0
		return
	_wander(m, dt)


func _spawn_animals(me: Vector2i) -> void:
	var r: int = world.ring_at(me.x, me.y)
	var list: Array = D.BIOMES[r].get("animals", [])
	if list.is_empty():
		return
	var tame := 0
	for m: Mob in mobs:
		if m.def.get("passive", false):
			tame += 1
	if tame >= 5:
		return
	for tries in 6:
		var a := rng.randf() * TAU
		var dist := rng.randf_range(9.0, 15.0)
		var c := me + Vector2i(roundi(cos(a) * dist), roundi(sin(a) * dist))
		if not world.open_for_mobs(c.x, c.y) or _water(c):
			continue
		var id: String = list[rng.randi() % list.size()]
		var n := rng.randi_range(1, 2) if id == "cow" else rng.randi_range(2, 3)
		for i in n:
			var m := make_mob(id, (Vector2(c) + Vector2(0.5 + rng.randf_range(-0.6, 0.6), 0.5 + rng.randf_range(-0.6, 0.6))) * TS, 0.0)
			if m.def.has("lays"):
				m.cd = rng.randf_range(20.0, 60.0)
			mobs.append(m)
		return


func _spawn() -> void:
	var me := tile_of(pp)
	if rng.randf() < 0.25:
		_spawn_animals(me)
	if (pp / TS).length() < D.HEARTH_SAFE + Game.hearth_level() * 2.0:
		return
	var cap := 7 + int(ring_power(me))
	cap = mini(cap, 15)
	if boss:
		cap = 4
	var count := 0
	for m: Mob in mobs:
		if not m.boss:
			count += 1
	if count >= cap:
		return
	for tries in 8:
		var a := rng.randf() * TAU
		var dist := rng.randf_range(10.0, 17.0)
		var c := me + Vector2i(roundi(cos(a) * dist), roundi(sin(a) * dist))
		if not world.open_for_mobs(c.x, c.y):
			continue
		var g: Dictionary = D.GROUNDS[world.ground(c.x, c.y)]
		if g["id"] in ["hearthstone", "arena", "floor_planks", "floor_flag", "lava", "water", "bridge"]:
			continue
		if light.value_at(c) > 0.1:
			continue
		if (Vector2(c)).length() < D.HEARTH_SAFE + Game.hearth_level() * 2.0 + 4.0:
			continue
		var r: int = world.ring_at(c.x, c.y)
		var list: Array = D.BIOMES[r]["enemies"]
		var roll := rng.randf()
		var id: String = list[0] if roll < 0.5 else (list[1 % list.size()] if roll < 0.8 else list[2 % list.size()])
		if list.size() > 3:
			id = list[rng.randi() % list.size()]
		var k := ring_power(c)
		var n := 1
		if D.ENEMIES[id]["ai"] == "swarm":
			n = rng.randi_range(2, 4)
		for i in n:
			var m := make_mob(id, (Vector2(c) + Vector2(0.5 + rng.randf_range(-0.3, 0.3), 0.5 + rng.randf_range(-0.3, 0.3))) * TS, k)
			mobs.append(m)
		return


func _mobs(dt: float) -> void:
	var dead := []
	for m: Mob in mobs.duplicate():
		if not m in mobs:
			continue
		m.anim += dt
		m.hit_t = maxf(0.0, m.hit_t - dt)
		m.note_t -= dt
		m.cd -= dt
		# damage over time
		if m.poison > 0.0 or m.burn > 0.0:
			var tick := 0.0
			if m.poison > 0.0:
				m.poison -= dt
				tick += m.dot * 0.25 * dt
			if m.burn > 0.0:
				m.burn -= dt
				tick += m.dot * 0.4 * dt
			m.hp -= tick
			if m.hp <= 0.0:
				dead.append(m)
				continue
		var slow := 0.4 if m.freeze > 0.0 else 1.0
		m.freeze = maxf(0.0, m.freeze - dt)
		if m.boss:
			_boss_update(m, dt * slow)
			if not m in mobs:
				continue
		else:
			_mob_ai(m, dt * slow)
		m.kb = m.kb.move_toward(Vector2.ZERO, TS * 30.0 * dt)
		var step := (m.v + m.kb) * dt
		if step != Vector2.ZERO:
			m.p = _move_box(m.p, step, m.r * 0.85, false) if not m.hidden else m.p + step
		if m.v.x != 0.0:
			m.face = signf(m.v.x)
		# touch damage
		if not m.hidden and dead_t <= 0.0 and m.dmg > 0.0:
			var d := (m.p - pp).length()
			if d < (m.r + PR) * TS * 0.92 and _los(m.p, pp):
				hurt(m.dmg, m.p)
		if not m.boss and (m.p - pp).length() > TS * 34.0:
			dead.append(m)
			m.hp = -999.0
	for m in dead:
		if m.hp > -999.0 and m in mobs:
			_kill(m)
		mobs.erase(m)
	# keep creatures from stacking
	for i in mobs.size():
		var a: Mob = mobs[i]
		for j in range(i + 1, mobs.size()):
			var b: Mob = mobs[j]
			var d: Vector2 = b.p - a.p
			var min_d := (a.r + b.r) * TS * 0.8
			if d.length() < min_d and d.length() > 0.01:
				var push := d.normalized() * (min_d - d.length()) * 0.5
				if not a.boss:
					a.p = _move_box(a.p, -push, a.r * 0.85, false)
				if not b.boss:
					b.p = _move_box(b.p, push, b.r * 0.85, false)


func _mob_ai(m: Mob, dt: float) -> void:
	var ai: String = m.def["ai"]
	var to := pp - m.p
	var dist := to.length() / TS
	if m.def.get("passive", false):
		_graze(m, dt, to, dist)
		return
	if dead_t > 0.0 or dist > 26.0:
		m.v = m.v.move_toward(Vector2.ZERO, TS * 10.0 * dt)
		return
	# creatures only notice you when you're close and in sight (or you hit them)
	if not m.aggro:
		if dist < 2.5 or dist < 6.5 and _los(m.p, pp):
			_alert(m)
		else:
			_wander(m, dt)
			return
	elif dist > 14.0 or dist > 7.0 and not _los(m.p, pp):
		m.lose += dt
		if m.lose > 5.0:
			m.aggro = false
			m.home = m.p
			m.lose = 0.0
	else:
		m.lose = 0.0
	var dir := _path_dir(m)
	match ai:
		"chase", "swarm", "tank", "trail":
			m.v = dir * m.spd
			if ai == "trail" and m.cd <= 0.0:
				m.cd = 0.6
				var h := Haz.new()
				h.p = m.p
				h.r = 0.55
				h.t = 0.0
				h.life = 4.0
				h.kind = "pool"
				h.dmg = m.dmg * 0.6
				h.col = Color("ff6a20")
				hazards.append(h)
		"dash":
			match m.state:
				"wind":
					m.v = Vector2.ZERO
					m.t -= dt
					if m.t <= 0.0:
						m.state = "go"
						m.t = 0.45
						m.v = m.tgt * m.spd * 4.2
				"go":
					m.t -= dt
					if m.t <= 0.0:
						m.state = ""
						m.cd = rng.randf_range(1.4, 2.4)
				_:
					m.v = dir * m.spd
					if m.cd <= 0.0 and dist < 5.0 and _los(m.p, pp):
						m.state = "wind"
						m.t = 0.5
						m.tgt = to.normalized()
		"shoot", "turret":
			if ai == "turret":
				m.v = dir * m.spd if dist > 7.0 else Vector2.ZERO
			elif dist < 4.0:
				m.v = -to.normalized() * m.spd * 0.8
			elif dist > 6.5:
				m.v = dir * m.spd
			else:
				m.v = to.normalized().orthogonal() * m.spd * 0.5 * signf(sin(m.anim * 0.7))
			if m.cd <= 0.0 and dist < 9.0 and _los(m.p, pp):
				m.cd = rng.randf_range(1.6, 2.6)
				if ai == "turret":
					for i in 3:
						_enemy_shot(m.p, to.normalized().rotated((i - 1) * 0.22), m.dmg * 0.8, Color(m.def["shot"]), 6.5)
				else:
					_enemy_shot(m.p, to.normalized(), m.dmg, Color(m.def["shot"]), 7.0)
		"blink":
			m.v = dir * m.spd * 0.6
			if m.cd <= 0.0 and dist < 12.0:
				m.cd = rng.randf_range(2.5, 4.0)
				var spot := _free_spot_near(pp, 3.0, 5.0)
				if spot != Vector2.ZERO:
					_burst(m.p, Color(m.def["c"]), 8)
					m.p = spot
					_burst(m.p, Color(m.def["c"]), 8)
					if m.def.has("shot"):
						_enemy_shot(m.p, (pp - m.p).normalized(), m.dmg, Color(m.def["shot"]), 7.0)


## Wakes a creature and any sleepy neighbours of the same pack.
func _alert(m: Mob) -> void:
	if m.aggro:
		return
	m.aggro = true
	m.lose = 0.0
	for o: Mob in mobs:
		if o != m and not o.aggro and not o.boss and (o.p - m.p).length() < TS * 4.0:
			o.aggro = true


func _wander(m: Mob, dt: float) -> void:
	if m.home == Vector2.ZERO:
		m.home = m.p
	m.wt -= dt
	if m.wt <= 0.0:
		m.wt = rng.randf_range(1.2, 3.2)
		m.wdir = Vector2.ZERO if rng.randf() < 0.4 else Vector2.from_angle(rng.randf() * TAU)
		if (m.p - m.home).length() > TS * 3.5:
			m.wdir = (m.home - m.p).normalized()
	m.v = m.v.move_toward(m.wdir * m.spd * 0.3, TS * 8.0 * dt)


func _free_spot_near(c: Vector2, d0: float, d1: float) -> Vector2:
	for i in 10:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(d0, d1) * TS
		var t := tile_of(p)
		if world.open_for_mobs(t.x, t.y) and _los(c, p):
			return p
	return Vector2.ZERO


func _enemy_shot(from: Vector2, dir: Vector2, dmg: float, col: Color, speed: float, r: float = 0.18) -> void:
	var s := Shot.new()
	s.p = from
	s.v = dir * speed * TS
	s.dmg = dmg
	s.col = col
	s.r = r
	s.life = 3.5
	shots.append(s)


func _hit_mob(m: Mob, dmg: float, st: Dictionary, dir: Vector2, kind: String) -> void:
	if m.hidden or m.hp <= 0.0:
		return
	_alert(m)
	# your gear decides how often each fighting style lands
	if kind in ["melee", "ranged", "magic"] and not sure_hit and rng.randf() > Game.hit_chance(kind, m.ring):
		_text(m.p + Vector2(rng.randf_range(-8, 8), -m.r * TS - 12.0), "Miss", U.MUT)
		return
	var crit := rng.randf() * 100.0 < float(st["crit"])
	var mhp: float = st["maxhp"]
	var mult := 1.0
	if m.boss:
		mult += float(st.get("t_boss", 0.0)) / 100.0
	if hp >= mhp - 0.5:
		mult += float(st.get("t_fullhp", 0.0)) / 100.0
	elif hp < mhp * 0.3:
		mult += float(st.get("t_lowhp", 0.0)) / 100.0
	if m.poison > 0.0:
		mult += float(st.get("t_wilt", 0.0)) / 100.0
	if move.length() > 0.15:
		mult += float(st.get("t_movedmg", 0.0)) / 100.0
	if float(Game.s.get("food", 100.0)) >= 60.0:
		mult += float(st.get("t_fed", 0.0)) / 100.0
	mult += float(st.get("t_pack", 0.0)) * minions.size() / 100.0
	if fishfed_t > 0.0:
		mult += float(st.get("t_fishfeast", 0.0)) / 100.0
	if kind == "melee" and blast_rush_t > 0.0:
		mult += float(st.get("t_blastrush", 0.0)) / 100.0
	if kind == "blast" and m.boss:
		mult += float(st.get("t_blastboss", 0.0)) / 100.0
	if kind == "magic":
		if rng.randf() * 100.0 < float(st.get("t_magcrit", 0.0)):
			crit = true
		if rng.randf() * 100.0 < float(st.get("t_siphon", 0.0)):
			mana = minf(float(st["maxmana"]), mana + 10.0)
	if kind == "minion":
		Game.add_xp("summoning", 0.35)
		if rng.randf() * 100.0 < float(st.get("t_minheal", 0.0)):
			hp = minf(mhp, hp + mhp * 0.02)
	if kind == "blast" and rng.randf() * 100.0 < float(st.get("t_afterburn", 0.0)):
		m.burn = 3.0
		m.dot = maxf(m.dot, dmg * 0.2)
	if kind == "melee":
		mult += fury * 0.02
		if fury < int(st.get("t_fury", 0.0)):
			fury += 1
		fury_t = 3.0
		if rng.randf() * 100.0 < float(st.get("t_leech", 0.0)):
			hp = minf(mhp, hp + mhp * 0.03)
	# weaknesses: every creature takes extra from one fighting style and shrugs off another
	var style: String = {"melee": "melee", "thorns": "melee", "ranged": "ranged", "magic": "magic"}.get(kind, "")
	var weak: bool = style != "" and m.def.get("weak", "") == style
	var res: bool = style != "" and m.def.get("res", "") == style
	if weak:
		mult *= D.WEAK_MULT
	elif res:
		mult *= D.RES_MULT
	var d := dmg * mult * rng.randf_range(0.9, 1.1)
	if crit:
		d *= 1.0 + float(st["critd"]) / 100.0
	if (weak or res) and m.note_t <= 0.0 and kind != "thorns":
		m.note_t = 2.5
		_text(m.p + Vector2(0, -m.r * TS - 34), "Weak!" if weak else "Resists", Color("9cff6a") if weak else U.MUT)
	m.hp -= d
	m.hit_t = 0.12
	if not m.boss and m.def["ai"] != "tank":
		m.kb = dir * TS * 6.0
	elif not m.boss:
		m.kb = dir * TS * 2.0
	if float(st["poison"]) > 0.0 or rng.randf() * 100.0 < float(st.get("t_poison", 0.0)):
		m.poison = 4.0
		m.dot = maxf(m.dot, d)
	if float(st["burn"]) > 0.0:
		m.burn = 3.0
		m.dot = maxf(m.dot, d)
	if float(st["freeze"]) > 0.0 or (kind == "ranged" and rng.randf() * 100.0 < float(st.get("t_freeze", 0.0))):
		m.freeze = 2.0
	var tc := U.GOLD if crit else (Color("9cff6a") if weak else (U.MUT if res else U.INK))
	_text(m.p + Vector2(rng.randf_range(-10, 10), -m.r * TS - 10), U.fmt(d) + ("!" if crit else ""), tc, crit or weak)
	Sfx.play("crit" if crit else "hit", 1.0, -3.0)
	_burst(m.p, Color(m.def["c"]), 4)
	var arcs := int(st["chain"]) if kind == "melee" else 0
	if kind == "melee" and rng.randf() * 100.0 < float(st.get("t_chain", 0.0)):
		arcs += 1
	if arcs > 0:
		var n := arcs
		var gone := []
		for o: Mob in mobs:
			if n <= 0:
				break
			if o != m and not o.hidden and (o.p - m.p).length() < TS * 3.0:
				n -= 1
				o.hp -= d * 0.6
				o.hit_t = 0.12
				_zap(m.p, o.p)
				if o.hp <= 0.0 and not o.boss:
					gone.append(o)
		for o in gone:
			_kill(o)
			mobs.erase(o)
	if m.hp <= 0.0:
		if m.boss:
			_boss_killed(m)
		else:
			_kill(m)
			mobs.erase(m)
		var skill: String = {"ranged": "ranged", "magic": "magic", "minion": "summoning", "blast": "explosives", "fire": "explosives"}.get(kind, "melee")
		Game.add_xp(skill, float(m.def.get("xp", 3)) * (1.0 + m.pw) * (8.0 if m.boss else 1.0))


func _kill(m: Mob) -> void:
	Game.stat_add("kills")
	Game.progress("kill", 1)
	_burst(m.p, Color(m.def["c"]), 14)
	Sfx.play("kill", 1.0, -2.0)
	var r := clampi(m.ring, 0, D.BIOMES.size() - 1)
	var B: Dictionary = D.BIOMES[r]
	var luck: float = Game.stats()["luck"]
	if rng.randf() < 0.45 + luck / 200.0:
		_spawn_drop(m.p, B["mat"], 1)
	if rng.randf() < 0.08 + luck / 400.0:
		_spawn_drop(m.p, B["food"], 1)
	if rng.randf() < 0.1 + luck / 300.0:
		_spawn_drop(m.p, D.ring_ore(r), rng.randi_range(1, 2))
	for dr in m.def.get("drops", []):
		_spawn_drop(m.p, dr[0], rng.randi_range(int(dr[1]), int(dr[2])))
	if m.def.has("hide") and rng.randf() < 0.65 + luck / 300.0:
		_spawn_drop(m.p, m.def["hide"], rng.randi_range(1, 2))
	if not m.def.get("passive", false) and rng.randf() < 0.6:
		_spawn_drop(m.p, "coin", rng.randi_range(2, 4) * (r + 1))


# ---------------- bosses ----------------

func _altar(c: Vector2i) -> void:
	var a := {}
	for ar in world.arenas:
		if ar["c"] == c:
			a = ar
	if a.is_empty():
		return
	if boss:
		hud.toast("Something is already awake.", U.MUT)
		return
	menu.altar(a)


func wake_boss(a: Dictionary) -> void:
	var idx: int = a["idx"]
	var kills := Game.boss_kills(idx)
	var bid := ""
	var k := 0.0
	if idx < 100:
		bid = D.BIOMES[idx]["boss"]
		k = float(idx) + kills * 0.6
	else:
		var keys := D.BOSSES.keys()
		bid = keys[(idx + kills) % keys.size()]
		k = ring_power(a["c"]) + kills * 0.6
	var d: Dictionary = D.BOSSES[bid]
	var m := Mob.new()
	m.id = bid
	m.def = d
	m.boss = true
	m.arena = a
	m.kills = kills
	m.pw = k
	m.ring = mini(idx, D.BIOMES.size() - 1) if idx < 100 else D.BIOMES.size() - 1
	m.p = (Vector2(a["c"]) + Vector2(0.5, -2.5)) * TS
	m.mhp = float(d["hp"]) * pow(1.9, k) * BOSS_HP
	m.hp = m.mhp
	m.dmg = float(d["dmg"]) * pow(1.55, k) * BOSS_DMG
	m.spd = float(d["spd"]) * TS
	m.r = float(d["r"])
	m.pat = d["pat"].duplicate()
	m.cd = 1.5
	m.state = "intro"
	m.t = 1.6
	mobs.append(m)
	boss = m
	var title: String = d["n"]
	if kills > 0:
		title += "  +%d" % kills
	hud.banner(title, d["t"])
	Sfx.play("boss")
	shake = 12.0


const BOSS_HP := 1.6
const BOSS_DMG := 2.0


func _reset_boss() -> void:
	if boss:
		mobs.erase(boss)
		boss = null
	hazards.clear()


func _boss_update(m: Mob, dt: float) -> void:
	var a: Dictionary = m.arena
	var center := (Vector2(a["c"]) + Vector2(0.5, 0.5)) * TS
	if (pp - center).length() > TS * 28.0 or dead_t > 0.0:
		if dead_t <= 0.0:
			hud.toast("%s returns to its slumber." % m.def["n"], U.MUT)
		_reset_boss()
		return
	if not m.phase2 and m.hp < m.mhp * 0.5:
		m.phase2 = true
		m.pat.append_array(m.def["p2"])
		hud.toast("%s is enraged!" % m.def["n"], U.BAD)
		shake = 10.0
	var to := pp - m.p
	var dir := to.normalized()
	m.t -= dt
	match m.state:
		"intro":
			m.v = Vector2.ZERO
			if m.t <= 0.0:
				m.state = ""
				m.cd = 0.4
		"":
			if to.length() > TS * 3.5:
				m.v = dir * m.spd
			else:
				m.v = dir.orthogonal() * m.spd * 0.6
			if m.def.get("trail", false):
				_trail(m, dt)
			# standing toe-to-toe gets you stomped: hit and step away
			if to.length() < TS * (m.r + 1.9):
				m.close_t += dt
			else:
				m.close_t = maxf(0.0, m.close_t - dt * 0.5)
			if m.close_t > (1.3 if m.phase2 else 1.8) and m.cd > 0.3:
				m.close_t = 0.0
				var h := Haz.new()
				h.p = m.p
				h.r = m.r + 2.1
				h.t = 0.6
				h.dmg = m.dmg * 1.4
				h.col = Color(m.def["c"])
				hazards.append(h)
				m.state = "slam"
				m.t = 0.75
			elif m.cd <= 0.0:
				_boss_start(m, m.pat[m.pi % m.pat.size()])
				m.pi += 1
		"volley":
			m.v = Vector2.ZERO
			if m.t <= 0.0:
				m.wave -= 1
				_boss_volley(m)
				if m.wave <= 0:
					m.state = ""
					m.cd = 1.0 if m.phase2 else 1.4
				else:
					m.t = 0.32
		"spiral":
			m.v = Vector2.ZERO
			m.beam_a += dt * 2.6
			if m.t <= 0.0:
				m.state = ""
				m.cd = 1.2
			elif fmod(m.anim, 0.09) < dt:
				for arm in (3 if m.phase2 else 2):
					var ang: float = m.beam_a + TAU * arm / (3.0 if m.phase2 else 2.0)
					_enemy_shot(m.p, Vector2(cos(ang), sin(ang)), m.dmg * 0.6, Color(m.def["c"]).lightened(0.3), 4.5)
		"wind":
			m.v = Vector2.ZERO
			if m.t <= 0.0:
				m.state = "charge"
				m.t = 0.75
				m.v = m.tgt * m.spd * 5.0
				Sfx.play("dash")
		"charge":
			if m.def.get("trail", false):
				_trail(m, dt)
			var before := m.p
			m.p = _move_box(m.p, m.v * dt, m.r * 0.8, false)
			if (m.p - before).length() < m.v.length() * dt * 0.3 or m.t <= 0.0:
				m.state = ""
				m.cd = 1.2
				m.v = Vector2.ZERO
				shake = maxf(shake, 6.0)
				if m.phase2:
					m.wave = 1
					m.state = "volley"
					m.tgt = Vector2(12, 0)
					m.t = 0.0
			else:
				m.v = m.v
		"burrow":
			m.v = dir * m.spd * 2.2
			if m.t <= 0.0:
				m.state = "emerge"
				m.t = 0.9
				var h := Haz.new()
				h.p = pp
				h.r = 2.0
				h.t = 0.9
				h.dmg = m.dmg * 1.8
				h.col = Color(m.def["c"])
				hazards.append(h)
				m.tgt = pp
		"emerge":
			m.v = Vector2.ZERO
			if m.t <= 0.0:
				m.hidden = false
				m.p = m.tgt
				m.state = "volley"
				m.wave = 1
				m.t = 0.0
				m.tgt = Vector2(12 if not m.phase2 else 18, 0)
				shake = 10.0
				Sfx.play("blast")
		"beam":
			m.v = Vector2.ZERO
			if m.t <= 2.6:
				m.beam_a += m.beam_dir * dt * 1.25
				var bd := Vector2(cos(m.beam_a), sin(m.beam_a))
				var rel := pp - m.p
				var along := rel.dot(bd)
				if along > 0.0 and along < TS * 13.0 and absf(rel.dot(bd.orthogonal())) < TS * 0.55:
					if _los(m.p, pp):
						hurt(m.dmg * 1.2, m.p)
			if m.t <= 0.0:
				m.state = ""
				m.cd = 1.0
		"slam":
			m.v = Vector2.ZERO
			if m.t <= 0.0:
				m.state = ""
				m.cd = 1.0
	m.p = center + (m.p - center).limit_length(TS * 9.0)


func _trail(m: Mob, dt: float) -> void:
	if fmod(m.anim, 0.25) < dt:
		var h := Haz.new()
		h.p = m.p
		h.r = 0.8
		h.t = 0.0
		h.life = 5.0
		h.kind = "pool"
		h.dmg = m.dmg * 0.5
		h.col = Color("ff6a20")
		hazards.append(h)


func _boss_start(m: Mob, pat: String) -> void:
	var parts := pat.split(":")
	var kind := parts[0]
	var to := pp - m.p
	match kind:
		"ring", "fan":
			m.state = "volley"
			m.wave = 3 if kind == "ring" else 3
			m.t = 0.5
			m.tgt = Vector2(int(parts[1]), 1 if kind == "fan" else 0)
		"spiral":
			m.state = "spiral"
			m.t = 3.0
			m.beam_a = rng.randf() * TAU
		"rain":
			var n := int(parts[1])
			for i in n:
				var h := Haz.new()
				h.p = pp + Vector2(rng.randf_range(-3.5, 3.5), rng.randf_range(-3.5, 3.5)) * TS if i > 0 else pp
				h.r = 1.35
				h.t = 1.0 + i * 0.12
				h.dmg = m.dmg * 1.3
				h.col = Color(m.def["c"])
				hazards.append(h)
			m.state = "slam"
			m.t = 1.2
		"charge":
			m.state = "wind"
			m.t = 0.65
			m.tgt = to.normalized()
		"burrow":
			m.state = "burrow"
			m.hidden = true
			m.t = 1.3
			_burst(m.p, Color(m.def["c"]), 20)
		"slam":
			var h := Haz.new()
			h.p = m.p
			h.r = 3.4
			h.t = 0.95
			h.dmg = m.dmg * 1.6
			h.col = Color(m.def["c"])
			hazards.append(h)
			m.state = "slam"
			m.t = 1.1
		"beam":
			m.state = "beam"
			m.t = 3.2
			m.beam_a = to.angle() - 1.6
			m.beam_dir = 1.0 if rng.randf() < 0.5 else -1.0
			if m.beam_dir < 0.0:
				m.beam_a = to.angle() + 1.6
		"summon":
			var id := parts[1]
			var n := int(parts[2])
			for i in n:
				var spot := _free_spot_near(m.p, 1.5, 3.0)
				if spot != Vector2.ZERO:
					var mm := make_mob(id, spot, maxf(0.0, m.pw - 0.5))
					mm.aggro = true
					mobs.append(mm)
			m.state = "slam"
			m.t = 0.6
			Sfx.play("summon")
		"blink":
			var spot := _free_spot_near(pp, 3.5, 6.0)
			if spot != Vector2.ZERO:
				_burst(m.p, Color(m.def["c"]), 16)
				m.p = spot
				_burst(m.p, Color(m.def["c"]), 16)
			m.state = "volley"
			m.wave = 2
			m.t = 0.35
			m.tgt = Vector2(7, 1)


func _boss_volley(m: Mob) -> void:
	var n := int(m.tgt.x)
	var fan := m.tgt.y > 0.5
	var col := Color(m.def["c"]).lightened(0.25)
	var to := (pp - m.p).normalized()
	var off := rng.randf() * TAU
	for i in n:
		var d := Vector2.ZERO
		if fan:
			d = to.rotated(lerpf(-0.7, 0.7, float(i) / maxf(1.0, n - 1.0)))
		else:
			d = Vector2.RIGHT.rotated(off + TAU * i / n)
		_enemy_shot(m.p + d * m.r * TS * 0.7, d, m.dmg * 0.7, col, 5.0 if not fan else 6.5, 0.22)
	Sfx.play("shoot", 0.7, -6.0)


func _boss_killed(m: Mob) -> void:
	var a: Dictionary = m.arena
	var idx: int = a["idx"]
	var first := Game.boss_kills(idx) == 0
	if idx < 100:
		Game.s["bosses"][str(idx)] = Game.boss_kills(idx) + 1
	else:
		Game.s["echo"][str(idx)] = Game.boss_kills(idx) + 1
	Game.stat_add("bosses")
	mobs.erase(m)
	boss = null
	hazards.clear()
	shots = shots.filter(func(s): return not s.enemy)
	_burst(m.p, Color(m.def["c"]), 60)
	shake = 18.0
	Sfx.play("win")
	var ring: int = m.ring
	var B: Dictionary = D.BIOMES[ring]
	var tier := mini(ring, D.METALS.size() - 1)
	var bar: String = D.METALS[tier]["id"] + "_bar"
	var scale := 1 + m.kills
	_spawn_drop(m.p, bar, 10 * scale)
	_spawn_drop(m.p, B["gem"], 2 + m.kills)
	_spawn_drop(m.p, B["mat"], 6 * scale)
	_spawn_drop(m.p, D.POTIONS[mini(ring / 2, 3)]["id"], 3)
	if first or rng.randf() < 0.25:
		_spawn_drop(m.p, m.def["unique"], 1)
	var rel := Game.random_relic(rng)
	if rel != "" and (first or rng.randf() < 0.4):
		Game.give_relic(rel)
	hud.banner("%s defeated" % m.def["n"], "Ember shard recovered" if first and idx < 100 else "Echo +%d" % (m.kills + 1))
	if first and idx < 100:
		Game.queue_story("boss_%d" % idx)
		Game.changed.emit()
		get_tree().create_timer(2.5).timeout.connect(_check_story)
	Game.save_game()


# ---------------- projectiles & hazards ----------------

func _shots(dt: float) -> void:
	var st := Game.stats()
	var dead := []
	for s: Shot in shots:
		s.life -= dt
		if s.fx.get("home", false):
			var best: Mob = null
			var bd := TS * 6.0
			for m: Mob in mobs:
				var dd := (m.p - s.p).length()
				if not m.hidden and dd < bd:
					bd = dd
					best = m
			if best:
				s.v = s.v.lerp((best.p - s.p).normalized() * s.v.length(), minf(1.0, dt * 6.0))
		s.p += s.v * dt
		if s.life <= 0.0 or world.solid(floori(s.p.x / TS), floori(s.p.y / TS)):
			dead.append(s)
			_burst(s.p, s.col, 3)
			continue
		if s.enemy:
			if dead_t <= 0.0 and (s.p - pp).length() < (s.r + PR) * TS:
				hurt(s.dmg, s.p - s.v.normalized() * TS)
				dead.append(s)
		else:
			for m: Mob in mobs.duplicate():
				if m.hidden or s.hit.has(m):
					continue
				if (m.p - s.p).length() < (m.r + s.r) * TS:
					s.hit[m] = true
					var kind: String = s.fx.get("kind", "ranged")
					_hit_mob(m, s.dmg, st, s.v.normalized(), kind)
					if s.fx.get("splash", false):
						_burst(s.p, s.col, 8)
						for o: Mob in mobs.duplicate():
							if o != m and not o.hidden and (o.p - s.p).length() < TS * 1.3:
								_hit_mob(o, s.dmg * 0.5, st, (o.p - s.p).normalized(), kind)
					if s.pierce <= 0:
						dead.append(s)
						break
					s.pierce -= 1
	for s in dead:
		shots.erase(s)


func _hazards(dt: float) -> void:
	var dead := []
	for h: Haz in hazards:
		if h.t > 0.0:
			h.t -= dt
			if h.t <= 0.0:
				if h.kind == "bomb":
					_explode(h)
					dead.append(h)
					continue
				if h.kind == "slam":
					shake = maxf(shake, 7.0)
					_burst(h.p, h.col, 12)
					Sfx.play("blast", 1.2, -6.0)
					if (pp - h.p).length() < h.r * TS + PR * TS:
						hurt(h.dmg, h.p)
					dead.append(h)
			continue
		h.life -= dt
		if h.kind == "fire":
			h.a -= dt
			if rng.randf() < dt * 10.0:
				_burst(h.p + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * h.r * TS * 0.7, Color("ff8a2a"), 1)
			if h.a <= 0.0:
				h.a = 0.4
				var fst := Game.stats()
				for m: Mob in mobs.duplicate():
					if not m.hidden and (m.p - h.p).length() < (h.r + m.r) * TS:
						m.burn = 3.0
						m.dot = maxf(m.dot, h.dmg)
						_hit_mob(m, h.dmg, fst, Vector2.ZERO, "fire")
		if h.kind == "pool" and (pp - h.p).length() < h.r * TS and dash_t <= 0.0:
			hurt(h.dmg, Vector2.ZERO)
		if h.life <= 0.0:
			dead.append(h)
	for h in dead:
		hazards.erase(h)


func _explode(h: Haz) -> void:
	shake = 14.0
	Sfx.play("blast")
	_burst(h.p, h.col, 40)
	var c := tile_of(h.p)
	var tier := Game.pick_tier()
	var rr := int(ceil(h.r))
	for y in range(-rr, rr + 1):
		for x in range(-rr, rr + 1):
			var cell := c + Vector2i(x, y)
			if Vector2(x, y).length() > h.r:
				continue
			var B: Dictionary = D.BLOCKS[world.block(cell.x, cell.y)]
			if B["kind"] in ["wall", "ore"] and int(B["tier"]) <= tier:
				_break(cell, B)
	var st := Game.stats()
	var hits := 0
	for m: Mob in mobs.duplicate():
		if (m.p - h.p).length() < (h.r + m.r) * TS:
			_hit_mob(m, h.dmg, st, (m.p - h.p).normalized(), "blast")
			hits += 1
	Game.add_xp("explosives", 2.0 + float(world.ring_at(c.x, c.y)) * 0.8 + hits)
	if float(st.get("t_blastrush", 0.0)) > 0.0:
		blast_rush_t = 4.0
	if h.a > 0.0 or rng.randf() * 100.0 < float(st.get("t_napalm", 0.0)):
		var f := Haz.new()
		f.p = h.p
		f.r = h.r * 0.8
		f.t = 0.0
		f.life = 5.0
		f.kind = "fire"
		f.dmg = h.dmg * 0.12
		f.col = Color("ff6a1a")
		hazards.append(f)


# ---------------- drops ----------------

func _spawn_drop(at: Vector2, id: String, n: int, lv: int = 0) -> void:
	if n <= 0:
		return
	var d := Drop.new()
	d.p = at
	d.id = id
	d.n = n
	d.lv = lv
	var a := rng.randf() * TAU
	d.v = Vector2(cos(a), sin(a)) * rng.randf_range(0.8, 2.2) * TS
	d.vz = rng.randf_range(140.0, 220.0)
	d.t = 0.0
	drops.append(d)


func _drops(dt: float) -> void:
	var dead := []
	for d: Drop in drops:
		d.t += dt
		d.vz -= 700.0 * dt
		d.z = maxf(0.0, d.z + d.vz * dt)
		d.v = d.v.move_toward(Vector2.ZERO, TS * 6.0 * dt)
		var to := pp - d.p
		if d.t > 0.45 and dead_t <= 0.0 and to.length() < TS * 2.4:
			d.v = to.normalized() * TS * 9.0
			if to.length() < TS * 0.45:
				var left := Game.add_to(Game.s["inv"], d.id, d.n, d.lv)
				if left < d.n:
					var nm: String = Game.item(d.id)["n"]
					_text(pp + Vector2(0, -TS * 1.1), "+%d %s" % [d.n - left, nm], Color(Game.item(d.id)["c"]).lightened(0.3))
					Sfx.play("pickup", 1.0 + rng.randf() * 0.2, -8.0)
					Game._progress_have(d.id)
					Game.changed.emit()
				if left <= 0:
					dead.append(d)
					continue
				d.n = left
				if d.t > 1.0 and fmod(d.t, 3.0) < dt:
					hud.toast("Your bag is full.", U.BAD)
				d.v = -to.normalized() * TS * 2.0
		d.p = _move_box(d.p, d.v * dt, 0.15, false)
		if d.t > 600.0:
			dead.append(d)
	for d in dead:
		drops.erase(d)


# ---------------- effects ----------------

func _burst(at: Vector2, col: Color, n: int) -> void:
	for i in n:
		var a := rng.randf() * TAU
		parts.append({"p": at, "v": Vector2(cos(a), sin(a)) * rng.randf_range(40.0, 220.0), "t": rng.randf_range(0.3, 0.7), "c": col, "s": rng.randf_range(2.0, 5.0)})
	if parts.size() > 400:
		parts = parts.slice(parts.size() - 400)


func _zap(a: Vector2, b: Vector2) -> void:
	parts.append({"p": a, "v": Vector2.ZERO, "t": 0.15, "c": Color("8ae0ff"), "s": 0.0, "to": b})


func _text(at: Vector2, t: String, col: Color, big: bool = false) -> void:
	texts.append({"p": at, "t": t, "c": col, "life": 0.9, "big": big})
	if texts.size() > 40:
		texts.pop_front()


func _fx(dt: float) -> void:
	for p in parts:
		p["t"] -= dt
		p["p"] += p["v"] * dt
		p["v"] *= 0.9
	parts = parts.filter(func(p): return p["t"] > 0.0)
	for t in texts:
		t["life"] -= dt
		t["p"] += Vector2(0, -50.0 * dt)
	texts = texts.filter(func(t): return t["life"] > 0.0)


# ---------------- drawing ----------------

## Blocky pixel shadow: two stacked bars.
func _shadow(ci: CanvasItem, at: Vector2, w: float) -> void:
	var P := D.PIX
	var hw := maxf(P * 2.0, floorf(w / P) * P)
	var x := roundf(at.x / P) * P
	var y := roundf(at.y / P) * P
	ci.draw_rect(Rect2(Vector2(x - hw, y - P), Vector2(hw * 2.0, P * 2.0)), Color(0, 0, 0, 0.32))
	ci.draw_rect(Rect2(Vector2(x - hw + P, y - P * 2.0), Vector2(hw * 2.0 - P * 2.0, P * 4.0)), Color(0, 0, 0, 0.18))


## Draws a pixel sprite at its native size (art pixels x PIX), bottom-centred on foot.
func _sprite(ci: CanvasItem, t: Texture2D, foot: Vector2, flip: bool = false, col: Color = Color.WHITE) -> void:
	var P := D.PIX
	var w := t.get_width() * P
	var h := t.get_height() * P
	var pos := Vector2(roundf((foot.x - w * 0.5) / P) * P, roundf((foot.y - h) / P) * P)
	if flip:
		ci.draw_set_transform(Vector2(pos.x * 2.0 + w, 0), 0.0, Vector2(-1, 1))
	ci.draw_texture_rect(t, Rect2(pos, Vector2(w, h)), false, col)
	if flip:
		ci.draw_set_transform(Vector2.ZERO)


func _draw_ents() -> void:
	var ci := ent_layer
	# hazards under everything
	for h: Haz in hazards:
		var rr: float = h.r * TS
		if h.t > 0.0:
			var k := 1.0 - clampf(h.t, 0.0, 1.0)
			ci.draw_circle(h.p, rr, Color(h.col, 0.12 + 0.2 * k))
			ci.draw_arc(h.p, rr * k, 0.0, TAU, 40, Color(h.col, 0.6), 3.0, true)
			ci.draw_arc(h.p, rr, 0.0, TAU, 40, Color(h.col.lightened(0.3), 0.8), 2.0, true)
		else:
			ci.draw_circle(h.p, rr, Color(h.col, 0.35 * clampf(h.life, 0.0, 1.0)))
	# aim highlight
	if aim_ok and dead_t <= 0.0:
		var r := Rect2(Vector2(aim_cell) * TS, Vector2(TS, TS))
		_brackets(ci, r, Color(1, 1, 1, 0.75))
		var B: Dictionary = D.BLOCKS[world.block(aim_cell.x, aim_cell.y)]
		var dm: float = world.dmg.get(aim_cell, 0.0)
		if dm > 0.0 and float(B["hp"]) > 0.0:
			var k := clampf(dm / float(B["hp"]), 0.0, 1.0)
			var P := D.PIX
			ci.draw_rect(Rect2(r.position + Vector2(P * 2, TS - P * 4), Vector2(TS - P * 4, P * 2)), Color(0, 0, 0, 0.7))
			ci.draw_rect(Rect2(r.position + Vector2(P * 2, TS - P * 4), Vector2(floorf((TS - P * 4) * k / P) * P, P * 2)), U.GOLD)
	var sel = Game.selected()
	if sel != null and Game.item(sel["id"]).get("k") == "place" and place_ok and dead_t <= 0.0:
		var pr := Rect2(Vector2(place_cell) * TS, Vector2(TS, TS))
		ci.draw_rect(pr, Color(U.AC, 0.16))
		_brackets(ci, pr, Color(U.AC, 0.9))
	# drops
	for d: Drop in drops:
		var t: Texture2D = ART.item(d.id)
		var s := 32.0
		_shadow(ci, d.p + Vector2(0, s * 0.3), D.PIX * 2.0)
		var bob := roundf((sin(d.t * 4.0) * 3.0 - d.z * 0.3) / 2.0) * 2.0
		var r := Rect2((d.p - Vector2(s, s) * 0.5 + Vector2(0, bob - 6)).round(), Vector2(s, s))
		if t:
			ci.draw_texture_rect(t, r, false)
		else:
			ci.draw_rect(Rect2(r.get_center() - Vector2(6, 6), Vector2(12, 12)), Color(Game.item(d.id)["c"]))
	# creatures and player sorted by height on screen
	var list := []
	for m: Mob in mobs:
		list.append([m.p.y, m])
	list.append([pp.y, null])
	if trader_here():
		list.append([trader_pos().y, "trader"])
	list.sort_custom(func(a, b): return a[0] < b[0])
	list.append([HEARTH_SORT_Y, "hearth"])
	list.sort_custom(func(a, b): return a[0] < b[0])
	for e in list:
		if e[1] == null:
			_draw_player(ci)
		elif e[1] is String and e[1] == "trader":
			_draw_trader(ci)
		elif e[1] is String:
			if (pp - Vector2(0.5, 1.0) * TS).length() < TS * 30.0:
				ART.draw_hearth(ci, HEARTH_AT, D.PIX, t_total, Game.hearth_level(), false)
		else:
			_draw_mob(ci, e[1])
	# familiars
	var gl := ART.glow()
	for mn: Minion in minions:
		var bob := roundf(sin(mn.t * 5.0) * 2.0) * D.PIX
		var fp := (mn.p / D.PIX).round() * D.PIX + Vector2(0, bob)
		ci.draw_texture_rect(gl, Rect2(fp - Vector2(30, 30), Vector2(60, 60)), false, Color(mn.col, 0.35))
		var mt := ART.minion(mn.col)
		var a := 1.0 if mn.life > 3.0 or fmod(mn.life, 0.3) < 0.15 else 0.35
		ci.draw_texture_rect(mt, Rect2(fp - Vector2(mt.get_width(), mt.get_height()) * D.PIX * 0.5, Vector2(mt.get_width(), mt.get_height()) * D.PIX), false, Color(1, 1, 1, a))
	# fishing line and bobber
	if not fish.is_empty():
		var bp: Vector2 = fish["p"]
		var dip := 0.0
		if fish["st"] == "bite":
			dip = 6.0 if fmod(t_total * 8.0, 2.0) < 1.0 else 0.0
		else:
			dip = roundf(sin(t_total * 3.0) * 1.0) * D.PIX
		var hand := pp + Vector2(face.x * 12.0, -30.0)
		var tip := hand + Vector2(face.x * 30.0 if absf(face.x) > 0.2 else 14.0, -20.0)
		ci.draw_line(hand, tip, Color(Game.item(fish["rod"])["c"]), 4.0)
		var steps := 10
		var prev := tip
		for si in range(1, steps + 1):
			var k := float(si) / steps
			var q := tip.lerp(bp + Vector2(0, dip), k) + Vector2(0, sin(k * PI) * 18.0)
			ci.draw_line(prev, q, Color(0.9, 0.9, 0.85, 0.8), 2.0)
			prev = q
		var P := D.PIX
		var bq := ((bp + Vector2(0, dip)) / P).round() * P
		ci.draw_rect(Rect2(bq - Vector2(P * 3, P * 2), Vector2(P * 6, P * 4)), U.OUT)
		ci.draw_rect(Rect2(bq - Vector2(P * 2, P), Vector2(P * 4, P)), Color("e9473f"))
		ci.draw_rect(Rect2(bq - Vector2(P * 2, 0), Vector2(P * 4, P)), Color("f6ead6"))
	# shots
	var g := gl
	for s: Shot in shots:
		var rr: float = s.r * TS
		ci.draw_texture_rect(g, Rect2(s.p - Vector2(rr, rr) * 2.5, Vector2(rr, rr) * 5.0), false, Color(s.col, 0.45))
		var P := D.PIX
		var q := (s.p / P).round() * P
		var hs := maxf(P, floorf(rr * 0.8 / P) * P)
		ci.draw_rect(Rect2(q - Vector2(hs + P, hs), Vector2(hs * 2.0 + P * 2.0, hs * 2.0)), s.col)
		ci.draw_rect(Rect2(q - Vector2(hs, hs + P), Vector2(hs * 2.0, hs * 2.0 + P * 2.0)), s.col)
		ci.draw_rect(Rect2(q - Vector2(hs, hs), Vector2(hs * 2.0, hs * 2.0)), s.col.lightened(0.55))
	# boss beam
	if boss and boss.state == "beam":
		var bd := Vector2(cos(boss.beam_a), sin(boss.beam_a))
		var live := boss.t <= 2.6
		var col := Color(boss.def["c"]).lightened(0.3)
		ci.draw_line(boss.p, boss.p + bd * TS * 13.0, Color(col, 0.9 if live else 0.3), TS * 0.9 if live else 3.0)
		if live:
			ci.draw_line(boss.p, boss.p + bd * TS * 13.0, Color(1, 1, 1, 0.8), TS * 0.25)


func _draw_mob(ci: CanvasItem, m: Mob) -> void:
	var P := D.PIX
	if m.hidden:
		var rr := m.r * TS
		_shadow(ci, m.p, rr * 0.6)
		for i in 3:
			var a := m.anim * 3.0 + i * 2.1
			var q := ((m.p + Vector2(cos(a), sin(a)) * rr * 0.5) / P).round() * P
			ci.draw_rect(Rect2(q, Vector2(P * 2, P * 2)), Color(m.def["c"]).darkened(0.3))
		return
	var t: Texture2D = ART.boss(m.id) if m.boss else ART.mob(m.id)
	var moving := m.v.length() > 1.0
	var bob := -absf(sin(m.anim * 9.0)) * P * (2.0 if m.boss else 1.0) if moving else (-P if fmod(m.anim, 1.2) < 0.6 else 0.0)
	var foot := m.p + Vector2(0, m.r * TS * 0.75)
	_shadow(ci, foot, m.r * TS * 0.75)
	var col := Color.WHITE
	if m.hit_t > 0.0:
		col = Color(3, 3, 3)
	elif m.freeze > 0.0:
		col = Color(0.6, 0.85, 1.4)
	if m.state == "wind":
		col = col * Color(1.4, 0.8, 0.8)
	if t:
		_sprite(ci, t, foot + Vector2(0, bob), m.face < 0.0, col)
		var size := t.get_height() * P
		if not m.boss and m.hp < m.mhp:
			var w := maxf(P * 8, floorf(m.r * TS * 1.6 / P) * P)
			var at := (Vector2(m.p.x - w * 0.5, foot.y - size - P * 3) / P).round() * P
			ci.draw_rect(Rect2(at - Vector2(P, P), Vector2(w + P * 2, P * 3)), Color(0.06, 0.03, 0.04))
			ci.draw_rect(Rect2(at, Vector2(floorf(w * clampf(m.hp / m.mhp, 0.0, 1.0) / P) * P, P)), U.BAD)
	else:
		ci.draw_circle(m.p, m.r * TS, Color(m.def["c"]) * col)


func _player_dir() -> String:
	if absf(face.x) > absf(face.y) * 0.9:
		return "side"
	return "down" if face.y >= 0.0 else "up"


func _draw_trader(ci: CanvasItem) -> void:
	var t: Texture2D = ART.mob("merchant")
	var at := trader_pos()
	_shadow(ci, at + Vector2(0, TS * 0.35), TS * 0.4)
	if t:
		var sz := Vector2(t.get_width(), t.get_height()) * D.PIX
		var bob := roundf(sin(t_total * 2.0) * 0.6) * D.PIX
		ci.draw_texture_rect(t, Rect2((at - Vector2(sz.x * 0.5, sz.y * 0.75) + Vector2(0, bob)).round(), sz), false)


func _draw_player(ci: CanvasItem) -> void:
	if dead_t <= 0.0:
		pass
	else:
		return
	var P := D.PIX
	var moving := move.length() > 0.15
	var dir := _player_dir()
	var frame := (int(walk_t * 0.75) % 4) if moving else 0
	var look: Dictionary = Game.s.get("look", ART.LOOK)
	var t: Texture2D = ART.player(look, dir, frame)
	var foot := pp + Vector2(0, PR * TS * 1.1)
	var boat_tex: Texture2D = ART.obj("boat", 0, 0) if in_boat else null
	if boat_tex:
		# sit low in the hull, bobbing on the water
		var bob := roundf(sin(t_total * 3.0) * 1.0) * P
		foot = pp + Vector2(0, -P * 1.0 + bob)
	else:
		_shadow(ci, foot, PR * TS * 0.9)
	var flip := dir == "side" and face.x < 0.0
	var col := Color(1, 1, 1, 0.45 if iframe > 0.0 and fmod(t_total, 0.16) < 0.08 else 1.0)
	if dash_t > 0.0:
		col = Color(1.3, 1.3, 1.6, 0.7)
	# tool swing
	var tool_tex: Texture2D = null
	var it = Game.s["eq"].get(swing_kind)
	if it == null:
		it = Game.s["eq"].get("pick")
	if it != null:
		tool_tex = ART.item(it["id"])
	var hand := pp + Vector2(0, -TS * 0.15)
	var behind := dir == "up"
	var swinging := swing_t > 0.0 and tool_tex != null and swing_kind != "ranged"
	if swinging and behind:
		_draw_swing(ci, tool_tex, hand)
	if t:
		_sprite(ci, t, foot, flip, col)
	if boat_tex:
		_sprite(ci, boat_tex, foot + Vector2(0, P * 7.0), face.x < 0.0, Color.WHITE)
	if swinging and not behind:
		_draw_swing(ci, tool_tex, hand)


func _draw_swing(ci: CanvasItem, tool_tex: Texture2D, hand: Vector2) -> void:
	var k := 1.0 - swing_t / 0.22
	var base_a := swing_dir.angle()
	var a := base_a - 1.2 + k * 2.4
	# blocky motion streak
	for i in 4:
		var aa := lerpf(base_a - 1.2, a, i / 4.0)
		var q := ((hand + Vector2(cos(aa), sin(aa)) * TS * 0.85) / D.PIX).round() * D.PIX
		ci.draw_rect(Rect2(q, Vector2(D.PIX * 2, D.PIX * 2)), Color(1, 1, 1, 0.12 + 0.1 * i))
	var s := tool_tex.get_width() * D.PIX
	ci.draw_set_transform(hand + Vector2(cos(a), sin(a)) * TS * 0.5, a + PI * 0.25, Vector2.ONE)
	ci.draw_texture_rect(tool_tex, Rect2(-Vector2(s, s) * 0.5, Vector2(s, s)), false)
	ci.draw_set_transform(Vector2.ZERO)


func _brackets(ci: CanvasItem, r: Rect2, col: Color) -> void:
	var P := D.PIX
	var L := P * 4
	for c in [r.position, Vector2(r.end.x - P, r.position.y), Vector2(r.position.x, r.end.y - P), r.end - Vector2(P, P)]:
		var sx := 1.0 if c.x <= r.position.x + 0.1 else -1.0
		var sy := 1.0 if c.y <= r.position.y + 0.1 else -1.0
		ci.draw_rect(Rect2(c, Vector2(P, P)), col)
		for i in range(1, int(L / P)):
			ci.draw_rect(Rect2(c + Vector2(sx * i * P, 0), Vector2(P, P)), col)
			ci.draw_rect(Rect2(c + Vector2(0, sy * i * P), Vector2(P, P)), col)


func _draw_fx() -> void:
	var ci := fx_layer
	for p in parts:
		if p.has("to"):
			ci.draw_line(p["p"], p["to"], Color(p["c"], p["t"] / 0.15), 3.0)
			continue
		var a := clampf(p["t"] * 2.0, 0.0, 1.0)
		var s := D.PIX * (2.0 if p["s"] > 3.5 else 1.0)
		ci.draw_rect(Rect2(((p["p"] - Vector2(s, s) * 0.5) / D.PIX).round() * D.PIX, Vector2(s, s)), Color(p["c"], a))
	var f := U.font("bold")
	for t in texts:
		var a := clampf(t["life"] * 2.0, 0.0, 1.0)
		U.text_c(ci, f, t["t"], t["p"].round(), 32 if t["big"] else 24, Color(t["c"], a), 6, Color(0.05, 0.02, 0.03, a))


# ---------------- fishing ----------------

func _start_fish(I: Dictionary) -> void:
	var st := Game.stats()
	for d in [1.4, 2.0, 2.7, 3.4]:
		var c := tile_of(pp + face * TS * d)
		if world.solid(c.x, c.y):
			break
		var g: String = D.GROUNDS[world.ground(c.x, c.y)]["id"]
		if g in ["water", "lava", "ice"]:
			if g == "lava" and not I.get("lava", false):
				hud.toast("This rod would burn. Lava needs a Steel Rod.", U.BAD)
				return
			var ring: int = world.ring_at(c.x, c.y)
			if D.FISH[ring].is_empty():
				hud.toast("Nothing lives in this water.", U.MUT)
				return
			var pw: float = float(st["fishing"]) + float(I["fishing"])
			fish = {"st": "wait", "p": Vector2(c) * TS + Vector2(TS, TS) * 0.5, "ring": ring, "pow": pw, "rod": I["id"],
				"t": rng.randf_range(3.0, 8.0) / (1.0 + pw / 100.0 + float(st.get("t_bite", 0.0)) / 100.0)}
			Sfx.play("swing", 0.8, -4.0)
			return
	hud.toast("Face some water to fish.", U.MUT)


func _fishing(dt: float, st: Dictionary) -> void:
	if fish.is_empty():
		return
	if move.length() > 0.3 or dead_t > 0.0:
		fish = {}
		return
	var sel = Game.selected()
	if sel == null or sel["id"] != fish["rod"]:
		fish = {}
		return
	fish["t"] = float(fish["t"]) - dt
	match fish["st"]:
		"wait":
			if float(fish["t"]) <= 0.0:
				fish["st"] = "bite"
				fish["t"] = 1.3
				Sfx.play("hit", 1.6, -2.0)
				Sfx.vibrate(30)
				_text(fish["p"] + Vector2(0, -TS * 0.6), "!", U.GOLD, true)
		"bite":
			if float(fish["t"]) <= 0.0:
				fish["st"] = "wait"
				fish["t"] = rng.randf_range(3.0, 7.0) / (1.0 + float(fish["pow"]) / 100.0)
				hud.toast("It got away.", U.MUT)
		"reel":
			var n: float = float(fish["n"]) + float(fish["dir"]) * float(fish["spd"]) * dt
			if n > 1.0 or n < 0.0:
				fish["dir"] = -float(fish["dir"])
				n = clampf(n, 0.0, 1.0)
			fish["n"] = n
			if float(fish["t"]) <= 0.0:
				_fish_lost()


func _fish_tap() -> void:
	match fish["st"]:
		"wait":
			fish = {}
		"bite":
			var st := Game.stats()
			var pw: float = fish["pow"]
			var catch := _fish_roll(st, pw)
			fish["catch"] = catch
			fish["st"] = "reel"
			fish["t"] = 9.0
			fish["n"] = 0.0
			fish["dir"] = 1.0
			fish["hits"] = 0
			fish["miss"] = 0
			fish["w"] = clampf(0.16 * (1.0 + float(st.get("t_zone", 0.0)) / 100.0) + pw * 0.0012, 0.12, 0.45)
			fish["spd"] = 0.8 + (0.55 if catch[2] else 0.0) + int(fish["ring"]) * 0.06
			fish["zone"] = rng.randf_range(0.2, 0.8)
		"reel":
			if absf(float(fish["n"]) - float(fish["zone"])) <= float(fish["w"]) * 0.5:
				fish["hits"] = int(fish["hits"]) + 1
				Sfx.play("pickup", 1.0 + int(fish["hits"]) * 0.15)
				if int(fish["hits"]) >= 3:
					_fish_land()
					return
				fish["zone"] = rng.randf_range(0.15, 0.85)
				fish["spd"] = float(fish["spd"]) * 1.1
			else:
				fish["miss"] = int(fish["miss"]) + 1
				Sfx.play("denied")
				if int(fish["miss"]) >= 3:
					_fish_lost()


## Returns [item id, count, rare].
func _fish_roll(st: Dictionary, pw: float) -> Array:
	var ring: int = fish["ring"]
	var r := rng.randf() * 100.0
	var treasure := 3.0 + float(st.get("t_treasure", 0.0)) + pw * 0.04
	var junk := maxf(4.0, 18.0 - pw * 0.15)
	if r < treasure:
		var B: Dictionary = D.BIOMES[ring]
		var opts := [[B["gem"], 1], [D.ring_ore(ring), 4], [D.ring_bar(ring), 2]]
		var o: Array = opts[rng.randi() % opts.size()]
		return [o[0], o[1], true]
	if r < treasure + junk:
		var j: Array = [["wood", 2], ["stone", 3], ["fiber", 2]][rng.randi() % 3]
		return [j[0], j[1], false]
	var rare := rng.randf() * 100.0 < 10.0 + pw * 0.2 + float(st.get("t_rarefish", 0.0))
	var f: Array = D.FISH[ring][1 if rare else 0]
	var n := 2 if rng.randf() * 100.0 < float(st.get("t_doublefish", 0.0)) else 1
	return [f[0], n, rare]


func _fish_land() -> void:
	var c: Array = fish["catch"]
	var ring: int = fish["ring"]
	_spawn_drop(pp + face * TS * 0.6, c[0], int(c[1]))
	var I: Dictionary = Game.item(c[0])
	hud.toast("Caught: %s%s" % [I["n"], " x%d" % int(c[1]) if int(c[1]) > 1 else ""], U.GOLD if c[2] else U.GOOD)
	Sfx.play("relic" if c[2] else "pickup")
	_burst(fish["p"], Color("8ae0ff"), 12)
	Game.add_xp("fishing", 4.0 + ring * 1.5 + (6.0 if c[2] else 0.0))
	Game.stat_add("fished")
	fish = {}


func _fish_lost() -> void:
	hud.toast("The fish slipped the hook.", U.MUT)
	Sfx.play("denied")
	fish = {}


# ---------------- familiars ----------------

func _summon(I: Dictionary) -> void:
	var st := Game.stats()
	var cost := 40.0 * (1.0 - minf(float(st.get("t_mincost", 0.0)), 60.0) / 100.0)
	if mana < cost:
		hud.toast("Not enough mana (%d needed)." % int(cost), U.BAD)
		Sfx.play("denied")
		return
	mana -= cost
	var n := 2 if rng.randf() * 100.0 < float(st.get("t_twin", 0.0)) else 1
	for i in n:
		if minions.size() >= 3:
			minions.pop_front()
		var mn := Minion.new()
		mn.p = pp + face * TS * 0.8 + Vector2(i * 20.0, 0)
		mn.dmg = float(I["minion"]) * (1.0 + float(st["minionp"]) / 100.0)
		mn.life = 60.0 * (1.0 + float(st.get("t_mindur", 0.0)) / 100.0)
		mn.col = Color(I["c"])
		mn.idx = rng.randi() % 100
		minions.append(mn)
		_burst(mn.p, mn.col, 14)
	Sfx.play("relic", 1.3, -4.0)
	Game.add_xp("summoning", 1.0)
	hud.toast("%s summoned%s" % [I["fam"], " twice!" if n > 1 else ""], Color(I["c"]))


func _minions(dt: float, st: Dictionary) -> void:
	var gone := []
	for mn: Minion in minions:
		mn.t += dt
		mn.life -= dt
		mn.cd -= dt
		if mn.life <= 0.0 or dead_t > 0.0:
			gone.append(mn)
			_burst(mn.p, mn.col, 10)
			continue
		var tgt: Mob = null
		var bd := TS * 7.0
		for m: Mob in mobs:
			if m.hidden or m.hp <= 0.0:
				continue
			var dd := (m.p - pp).length()
			if dd < bd:
				bd = dd
				tgt = m
		if tgt:
			var to := tgt.p - mn.p
			var reach := (tgt.r + 0.35) * TS
			if to.length() > reach:
				mn.p += to.normalized() * minf(to.length() - reach * 0.8, TS * 8.0 * dt)
			elif mn.cd <= 0.0:
				mn.cd = 0.8 / (1.0 + float(st.get("t_minspd", 0.0)) / 100.0)
				_hit_mob(tgt, mn.dmg, st, to.normalized(), "minion")
				mn.p -= to.normalized() * TS * 0.5
				_burst(tgt.p, mn.col, 4)
		else:
			var a := mn.t * 1.6 + mn.idx
			var goal := pp + Vector2(cos(a), sin(a) * 0.6) * TS * 1.2 + Vector2(0, -TS * 0.4)
			mn.p = mn.p.lerp(goal, minf(1.0, dt * 4.0))
	for mn in gone:
		minions.erase(mn)
