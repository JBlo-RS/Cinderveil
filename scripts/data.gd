extends RefCounted
## All game content: biomes, tiles, items, recipes, creatures, bosses, story.
## Tables that follow a pattern (gear tiers, ores) are built in _static_init().

const TS := 48.0 # pixels per tile (16 art pixels at 3x)
const PIX := 3.0 # screen pixels per art pixel
const CH := 16 # tiles per chunk side
const HEARTH_SAFE := 10.0

# ---------------- biomes (rings around the hearth) ----------------
# r: outer radius in tiles. tier: pickaxe tier needed for its walls.
const BIOMES := [
	{"id": "cinder", "n": "Cinder Hollow", "r": 70.0, "floor": "ash", "wall": "cinder", "ore": "copper", "ore2": "tin", "gem": "amber", "mat": "chitin",
		"food": "glowcap", "enemies": ["grub", "mite", "husk"], "animals": ["cow", "hen"], "boss": "rootmaw", "map": "6b4a3a", "fl": "3a2a22", "amb": 0.0,
		"open": 0.08, "liquid": ""},
	{"id": "moss", "n": "Mossway", "r": 150.0, "floor": "moss", "wall": "mossrock", "ore": "iron", "ore2": "coal", "gem": "jade", "mat": "spore_sac",
		"food": "sporecap", "enemies": ["crawler", "spitter", "shroom", "adder"], "animals": ["cow", "hen"], "boss": "bloomwarden", "map": "3f5e34", "fl": "263a22", "amb": 0.0,
		"open": 0.12, "liquid": "water"},
	{"id": "ash", "n": "Ashen Hollows", "r": 240.0, "floor": "basalt", "wall": "obsidian", "ore": "coal", "ore2": "iron", "gem": "ruby", "mat": "cinder_core",
		"food": "firebloom", "enemies": ["imp", "slug", "wraith", "salamander"], "boss": "kilnking", "map": "5a2a24", "fl": "2c1b19", "amb": 0.0,
		"open": 0.1, "liquid": "lava"},
	{"id": "glass", "n": "Glasswater", "r": 340.0, "floor": "sand", "wall": "glassrock", "ore": "cobalt", "ore2": "coal", "gem": "aquamarine", "mat": "shell_plate",
		"food": "lakereed", "enemies": ["crab", "wisp", "eel", "croc"], "boss": "shoalmirror", "map": "2f5a6e", "fl": "4a5560", "amb": 0.0,
		"open": 0.14, "liquid": "water"},
	{"id": "bastion", "n": "Sunken Bastion", "r": 450.0, "floor": "tiles", "wall": "bastion", "ore": "mithril", "ore2": "coal", "gem": "topaz", "mat": "brass_cog",
		"food": "goldmoss", "enemies": ["sentry", "cultist", "hound", "basilisk"], "boss": "brasswarden", "map": "6e6040", "fl": "3c3628", "amb": 0.0,
		"open": 0.12, "liquid": "water"},
	{"id": "rime", "n": "Rimefrost Deep", "r": 570.0, "floor": "snow", "wall": "rime", "ore": "adamantite", "ore2": "coal", "gem": "opal", "mat": "hoarhide",
		"food": "frostberry", "enemies": ["wight", "beetle", "hoarbeast"], "boss": "hoarfang", "map": "8fb4c8", "fl": "5a6a78", "amb": 0.0,
		"open": 0.12, "liquid": "ice"},
	{"id": "veil", "n": "Veilheart", "r": 700.0, "floor": "veilfloor", "wall": "veilstone", "ore": "orichalcum", "ore2": "coal", "gem": "voidstone", "mat": "veil_silk",
		"food": "duskbloom", "enemies": ["stalker", "eye", "shade", "drake"], "boss": "veilmother", "map": "4a2f6e", "fl": "241a33", "amb": 0.0,
		"open": 0.12, "liquid": "lava"},
	{"id": "beyond", "n": "The Beyond", "r": 1.0e9, "floor": "star", "wall": "starrock", "ore": "meteorite", "ore2": "coal", "gem": "starshard", "mat": "star_mote",
		"food": "starpetal", "enemies": ["voidling", "stalker", "hoarbeast", "eye", "wraith", "sentry", "dragon"], "boss": "echo", "map": "2a2f4a", "fl": "141829", "amb": 0.0,
		"open": 0.14, "liquid": "water"},
]

## Metal tiers, weakest first. "smelt" is what one bar costs at the furnace.
const METALS := [
	{"id": "bronze", "n": "Bronze", "c": "c8894a", "smelt": {"copper_ore": 1, "tin_ore": 1}},
	{"id": "iron", "n": "Iron", "c": "70757c", "smelt": {"iron_ore": 1}},
	{"id": "steel", "n": "Steel", "c": "c8d4e0", "smelt": {"iron_ore": 1, "coal": 1}},
	{"id": "cobalt", "n": "Cobalt", "c": "3f6fd8", "smelt": {"cobalt_ore": 1, "coal": 1}},
	{"id": "mithril", "n": "Mithril", "c": "8fe0e8", "smelt": {"mithril_ore": 1, "coal": 2}},
	{"id": "adamant", "n": "Adamant", "c": "4fb06a", "smelt": {"adamantite_ore": 1, "coal": 3}},
	{"id": "orichalcum", "n": "Orichalcum", "c": "e8a040", "smelt": {"orichalcum_ore": 1, "coal": 4}},
	{"id": "starmetal", "n": "Starmetal", "c": "fff0b0", "smelt": {"meteorite": 1, "coal": 5}},
]

## Ores found in the rock: key -> [item id, name, colour]. Each biome has a main ore and a second one.
const ORES := {
	"copper": ["copper_ore", "Copper Ore", "e0874e"],
	"tin": ["tin_ore", "Tin Ore", "e4ecf4"],
	"iron": ["iron_ore", "Iron Ore", "b04a36"],
	"coal": ["coal", "Coal", "4a4652"],
	"cobalt": ["cobalt_ore", "Cobalt Ore", "3f6fd8"],
	"mithril": ["mithril_ore", "Mithril Ore", "8fe0e8"],
	"adamantite": ["adamantite_ore", "Adamantite Ore", "4fb06a"],
	"orichalcum": ["orichalcum_ore", "Orichalcum Ore", "e8a040"],
	"meteorite": ["meteorite", "Meteorite", "fff0b0"],
}

## Item ids from before the metal rework, mapped to what they became (old saves).
const RENAMED := {
	"copper_bar": "bronze_bar", "emberite_bar": "steel_bar", "silverine_bar": "cobalt_bar", "aurum_bar": "mithril_bar",
	"froststeel_bar": "adamant_bar", "voidglass_bar": "orichalcum_bar", "starsteel_bar": "starmetal_bar",
	"emberite_ore": "coal", "silverine_ore": "cobalt_ore", "aurum_ore": "mithril_ore", "froststeel_ore": "adamantite_ore",
	"voidglass_ore": "orichalcum_ore", "starsteel_ore": "meteorite",
	# ids that were made by gluing "_ore"/"_bar" onto an ore name by mistake
	"coal_ore": "coal", "coal_bar": "coal", "meteorite_ore": "meteorite", "adamantite_bar": "adamant_bar",
	"meteorite_bar": "starmetal_bar", "tin_bar": "bronze_bar",
}


## The ore item a ring's rock gives (coal is just "coal", not "coal_ore").
static func ring_ore(ring: int) -> String:
	return ORES[BIOMES[ring]["ore"]][0]


## A metal bar that fits a ring.
static func ring_bar(ring: int) -> String:
	return METALS[clampi(ring, 0, METALS.size() - 1)]["id"] + "_bar"

const GEMS := [
	{"id": "amber", "n": "Amber", "c": "ffad3a", "stat": "regen", "v": 0.3, "d": "Health regeneration"},
	{"id": "jade", "n": "Jade", "c": "47d98a", "stat": "luck", "v": 20.0, "d": "Bonus loot chance"},
	{"id": "ruby", "n": "Ruby", "c": "ff3a5a", "stat": "dmgp", "v": 12.0, "d": "Damage"},
	{"id": "aquamarine", "n": "Aquamarine", "c": "5ae0ff", "stat": "speedp", "v": 8.0, "d": "Move speed"},
	{"id": "topaz", "n": "Topaz", "c": "ffd54a", "stat": "minep", "v": 18.0, "d": "Mining power"},
	{"id": "opal", "n": "Opal", "c": "eadcff", "stat": "armorp", "v": 15.0, "d": "Armour"},
	{"id": "voidstone", "n": "Voidstone", "c": "8a4aff", "stat": "crit", "v": 8.0, "d": "Critical chance"},
	{"id": "starshard", "n": "Starshard", "c": "fff6c8", "stat": "allp", "v": 10.0, "d": "Every stat"},
]

const MATS := {
	"chitin": ["Grub Chitin", "c8a070"], "spore_sac": ["Spore Sac", "a8e060"], "cinder_core": ["Cinder Core", "ff7a30"],
	"shell_plate": ["Shell Plate", "8ad8e8"], "brass_cog": ["Brass Cog", "e0b040"], "hoarhide": ["Hoarhide", "d8e4ee"],
	"veil_silk": ["Veil Silk", "9a6ae0"], "star_mote": ["Star Mote", "fff2a0"],
}

const FOODS := {
	"glowcap": ["Glowcap", "6fe0ff", 0.12], "sporecap": ["Sporecap", "c0e070", 0.14], "firebloom": ["Firebloom", "ff6a40", 0.16],
	"lakereed": ["Lakereed", "60d0a0", 0.18], "goldmoss": ["Goldmoss", "ffd860", 0.2], "frostberry": ["Frostberry", "90b8ff", 0.22],
	"duskbloom": ["Duskbloom", "c070ff", 0.24], "starpetal": ["Starpetal", "fff0c0", 0.3],
}

# meals: cookpot. buff lasts 10 minutes.
const MEALS := [
	{"id": "glow_soup", "n": "Glowcap Soup", "cost": {"glowcap": 3}, "heal": 0.35, "buff": {"regen": 0.5}, "d": "Restores health over time.", "c": "6fe0ff"},
	{"id": "steak", "n": "Seared Steak", "cost": {"raw_beef": 2}, "heal": 0.4, "buff": {"meleep": 15.0, "acc_melee": 5.0}, "d": "Melee damage +15%, melee accuracy +5.", "c": "a0502a"},
	{"id": "roast_hen", "n": "Roast Hen", "cost": {"raw_chicken": 1, "glowcap": 1}, "heal": 0.35, "buff": {"rangedp": 15.0, "acc_ranged": 5.0}, "d": "Ranged damage +15%, ranged accuracy +5.", "c": "d89a50"},
	{"id": "omelette", "n": "Glowcap Omelette", "cost": {"egg": 2, "glowcap": 1}, "heal": 0.3, "buff": {"magicp": 15.0, "acc_magic": 5.0}, "d": "Magic damage +15%, magic accuracy +5.", "c": "f0d060"},
	{"id": "spore_stew", "n": "Spore Stew", "cost": {"sporecap": 2, "glowcap": 1}, "heal": 0.3, "buff": {"minep": 30.0, "mspeed": 15.0}, "d": "Mining power +30%, mining speed +15%.", "c": "c0e070"},
	{"id": "ember_chili", "n": "Ember Chili", "cost": {"firebloom": 2, "sporecap": 1}, "heal": 0.3, "buff": {"dmgp": 20.0}, "d": "Damage +20%.", "c": "ff6a40"},
	{"id": "reed_salad", "n": "Reed Salad", "cost": {"lakereed": 2, "firebloom": 1}, "heal": 0.3, "buff": {"speedp": 15.0, "light": 2.0}, "d": "Move speed +15%, light +2.", "c": "60d0a0"},
	{"id": "gold_broth", "n": "Golden Broth", "cost": {"goldmoss": 2, "lakereed": 1}, "heal": 0.35, "buff": {"luck": 40.0, "xpp": 25.0}, "d": "Loot +40%, skill XP +25%.", "c": "ffd860"},
	{"id": "frost_tart", "n": "Frostberry Tart", "cost": {"frostberry": 2, "goldmoss": 1}, "heal": 0.4, "buff": {"armorp": 30.0, "regen": 0.3}, "d": "Armour +30%, regeneration.", "c": "90b8ff"},
	{"id": "dusk_pie", "n": "Duskbloom Pie", "cost": {"duskbloom": 2, "frostberry": 1}, "heal": 0.4, "buff": {"crit": 15.0, "critd": 50.0}, "d": "Critical chance +15%, critical damage +50%.", "c": "c070ff"},
	{"id": "star_feast", "n": "Starfeast", "cost": {"starpetal": 2, "duskbloom": 1, "glowcap": 2}, "heal": 0.6, "buff": {"allp": 20.0, "regen": 0.6}, "d": "Everything +20%.", "c": "fff0c0"},
]

## Fish by biome ring: [id, name, colour, belly colour, heal, rare]. No fish in Cinder Hollow (no water).
const FISH := [
	[], [["fish_mossback", "Mossback Carp", "6a8a3a", "c8d890", 0.16, false], ["fish_glowgill", "Glowgill", "4ad0e0", "e0fff8", 0.22, true]],
	[["fish_cinderfin", "Cinderfin", "e0582a", "ffc060", 0.18, false], ["fish_magma_eel", "Magma Eel", "8a2a1a", "ff8a2a", 0.26, true]],
	[["fish_glass_perch", "Glass Perch", "8ac8e0", "e8f8ff", 0.2, false], ["fish_prism_koi", "Prism Koi", "e070c0", "fff0a0", 0.28, true]],
	[["fish_brass_pike", "Brass Pike", "b8903a", "f0e0a0", 0.22, false], ["fish_gilded_ray", "Gilded Ray", "ffcc4d", "fff4c0", 0.3, true]],
	[["fish_frost_cod", "Frost Cod", "7a9ab8", "e0f0ff", 0.24, false], ["fish_aurora_trout", "Aurora Trout", "60e0b0", "c0a0ff", 0.32, true]],
	[["fish_void_angler", "Void Angler", "4a2a6e", "c070ff", 0.26, false], ["fish_dusk_jelly", "Duskjelly", "a060e0", "ffd0ff", 0.34, true]],
	[["fish_star_guppy", "Star Guppy", "e8d890", "ffffff", 0.3, false], ["fish_comet_koi", "Comet Koi", "70a0ff", "fff0c0", 0.4, true]],
]

## Fish dishes are meals too (cookpot, 10 minute buff).
const FISH_MEALS := [
	{"id": "fish_skewer", "n": "Fish Skewer", "cost": {"fish_mossback": 2, "wood": 1}, "heal": 0.35, "buff": {"rangedp": 20.0, "fishing": 10.0}, "d": "Ranged damage +20%, fishing power +10.", "c": "c8a060"},
	{"id": "fish_spiced_eel", "n": "Spiced Eel", "cost": {"fish_magma_eel": 1, "fish_cinderfin": 1, "firebloom": 1}, "heal": 0.35, "buff": {"maxmana": 40.0, "manareg": 50.0}, "d": "Max mana +40, mana regeneration +50%.", "c": "e0582a"},
	{"id": "fish_chowder", "n": "Glasswater Chowder", "cost": {"fish_glass_perch": 2, "lakereed": 1}, "heal": 0.4, "buff": {"fishing": 20.0, "luck": 25.0}, "d": "Fishing power +20, loot +25%.", "c": "e8f0f0"},
	{"id": "fish_frost_sushi", "n": "Frost Sushi", "cost": {"fish_frost_cod": 2, "frostberry": 1}, "heal": 0.4, "buff": {"minionp": 30.0, "magicp": 20.0}, "d": "Familiar damage +30%, magic damage +20%.", "c": "e0f0ff"},
	{"id": "fish_star_platter", "n": "Star Platter", "cost": {"fish_star_guppy": 2, "fish_prism_koi": 1}, "heal": 0.6, "buff": {"dmgp": 25.0, "maxmana": 60.0}, "d": "Damage +25%, max mana +60.", "c": "fff0c0"},
]

## Rods: [id, name, colour, fishing power, can fish lava, cost, station].
const RODS := [
	["rod_1", "Reed Rod", "a0704a", 5.0, false, {"wood": 6, "fiber": 6}, "workbench"],
	["rod_2", "Iron Rod", "70757c", 15.0, false, {"iron_bar": 4, "fiber": 6}, "anvil"],
	["rod_3", "Steel Rod", "c8d4e0", 30.0, true, {"steel_bar": 5, "cinder_core": 2}, "anvil"],
	["rod_4", "Mithril Rod", "8fe0e8", 50.0, true, {"mithril_bar": 6, "brass_cog": 2}, "anvil"],
	["rod_5", "Starmetal Rod", "fff0b0", 80.0, true, {"starmetal_bar": 8, "star_mote": 2}, "arcane"],
]

const STAFF_NAMES := ["Ember Wand", "Moss Rod", "Ashen Staff", "Glass Wand", "Bastion Sceptre", "Rime Staff", "Void Staff", "Star Sceptre"]

## Summoning tomes: [id, name, colour, tier, familiar name].
const TOMES := [
	["tome_1", "Ember Tome", "ff8a3a", 1, "Ember Wisp"],
	["tome_2", "Moss Grimoire", "8fe06a", 3, "Moss Sprite"],
	["tome_3", "Glass Codex", "8ae0ff", 5, "Glass Shard"],
	["tome_4", "Star Codex", "fff0b0", 7, "Star Familiar"],
]

const POTIONS := [
	{"id": "tonic_1", "n": "Glow Tonic", "cost": {"glowcap": 2, "chitin": 1}, "heal": 0.45, "st": "workbench", "c": "6fe0ff"},
	{"id": "tonic_2", "n": "Spore Tonic", "cost": {"sporecap": 2, "spore_sac": 1}, "heal": 0.6, "st": "alchemy", "c": "a8e060"},
	{"id": "tonic_3", "n": "Ember Draught", "cost": {"firebloom": 2, "cinder_core": 1, "lakereed": 1}, "heal": 0.75, "st": "alchemy", "c": "ff7a30"},
	{"id": "tonic_4", "n": "Starlight Elixir", "cost": {"frostberry": 2, "hoarhide": 1, "duskbloom": 1}, "heal": 1.0, "st": "alchemy", "c": "fff2a0"},
]

# ---------------- creatures ----------------
# ai: chase, swarm, dash, shoot, turret, tank, blink, trail
# weak: the fighting style that hurts it most (x1.5); res: the style it shrugs off (x0.5)
const WEAK_MULT := 1.5
const RES_MULT := 0.5
const STYLE_NAMES := {"melee": "Melee", "ranged": "Ranged", "magic": "Magic"}
const ENEMIES := {
	"grub": {"weak": "melee", "res": "", "n": "Gloomgrub", "ai": "chase", "hp": 32.0, "dmg": 8.0, "spd": 1.7, "r": 0.42, "c": "c8a070", "xp": 3},
	"mite": {"weak": "melee", "res": "magic", "n": "Ash Mite", "ai": "swarm", "hp": 12.0, "dmg": 5.0, "spd": 3.6, "r": 0.28, "c": "a08070", "xp": 1},
	"husk": {"weak": "ranged", "res": "melee", "n": "Hollow Husk", "ai": "dash", "hp": 48.0, "dmg": 12.0, "spd": 1.5, "r": 0.48, "c": "8a6a58", "xp": 5},
	"crawler": {"weak": "magic", "res": "ranged", "n": "Moss Crawler", "ai": "chase", "hp": 38.0, "dmg": 9.0, "spd": 2.1, "r": 0.44, "c": "6aa050", "xp": 4},
	"spitter": {"weak": "melee", "res": "ranged", "n": "Spore Spitter", "ai": "shoot", "hp": 28.0, "dmg": 8.0, "spd": 1.4, "r": 0.4, "c": "b8e070", "xp": 4, "shot": "a8e060"},
	"shroom": {"weak": "magic", "res": "ranged", "n": "Shroom Brute", "ai": "tank", "hp": 110.0, "dmg": 16.0, "spd": 1.1, "r": 0.62, "c": "c08860", "xp": 9},
	"imp": {"weak": "ranged", "res": "magic", "n": "Cinder Imp", "ai": "dash", "hp": 34.0, "dmg": 11.0, "spd": 2.6, "r": 0.36, "c": "ff6a30", "xp": 5},
	"slug": {"weak": "ranged", "res": "melee", "n": "Magma Slug", "ai": "trail", "hp": 70.0, "dmg": 12.0, "spd": 1.0, "r": 0.5, "c": "ff8a40", "xp": 7},
	"wraith": {"weak": "magic", "res": "ranged", "n": "Ash Wraith", "ai": "shoot", "hp": 40.0, "dmg": 10.0, "spd": 1.8, "r": 0.42, "c": "c0a0a0", "xp": 6, "shot": "ff9a50"},
	"crab": {"weak": "melee", "res": "ranged", "n": "Shard Crab", "ai": "tank", "hp": 120.0, "dmg": 14.0, "spd": 1.3, "r": 0.55, "c": "8ad8e8", "xp": 9},
	"wisp": {"weak": "ranged", "res": "magic", "n": "Prism Wisp", "ai": "shoot", "hp": 30.0, "dmg": 9.0, "spd": 2.2, "r": 0.34, "c": "c8f4ff", "xp": 6, "shot": "8af0ff"},
	"eel": {"weak": "magic", "res": "melee", "n": "Glass Eel", "ai": "dash", "hp": 50.0, "dmg": 13.0, "spd": 2.4, "r": 0.4, "c": "5ab8d8", "xp": 6},
	"sentry": {"weak": "magic", "res": "ranged", "n": "Brass Sentry", "ai": "turret", "hp": 90.0, "dmg": 10.0, "spd": 0.0, "r": 0.5, "c": "e0b040", "xp": 8, "shot": "ffd060"},
	"cultist": {"weak": "melee", "res": "magic", "n": "Veil Cultist", "ai": "blink", "hp": 55.0, "dmg": 11.0, "spd": 1.8, "r": 0.42, "c": "8a6ab0", "xp": 8, "shot": "b080ff"},
	"hound": {"weak": "melee", "res": "magic", "n": "Bone Hound", "ai": "swarm", "hp": 30.0, "dmg": 9.0, "spd": 3.4, "r": 0.4, "c": "e0d8c0", "xp": 4},
	"wight": {"weak": "magic", "res": "melee", "n": "Frost Wight", "ai": "shoot", "hp": 48.0, "dmg": 11.0, "spd": 1.9, "r": 0.42, "c": "c8e8ff", "xp": 8, "shot": "a0e0ff"},
	"beetle": {"weak": "magic", "res": "ranged", "n": "Rime Beetle", "ai": "tank", "hp": 140.0, "dmg": 15.0, "spd": 1.3, "r": 0.58, "c": "7fb0d0", "xp": 10},
	"hoarbeast": {"weak": "ranged", "res": "melee", "n": "Hoarbeast", "ai": "dash", "hp": 95.0, "dmg": 18.0, "spd": 2.2, "r": 0.62, "c": "e8eef4", "xp": 12},
	"stalker": {"weak": "melee", "res": "magic", "n": "Veil Stalker", "ai": "blink", "hp": 60.0, "dmg": 14.0, "spd": 2.6, "r": 0.44, "c": "6a3ab0", "xp": 10, "shot": "a060ff"},
	"eye": {"weak": "ranged", "res": "magic", "n": "Gazer", "ai": "turret", "hp": 70.0, "dmg": 11.0, "spd": 0.6, "r": 0.48, "c": "ff4a8a", "xp": 10, "shot": "ff6aa0"},
	"shade": {"weak": "magic", "res": "melee", "n": "Shade", "ai": "swarm", "hp": 26.0, "dmg": 9.0, "spd": 3.8, "r": 0.34, "c": "3a2a5a", "xp": 4},
	"voidling": {"weak": "melee", "res": "magic", "n": "Voidling", "ai": "swarm", "hp": 40.0, "dmg": 11.0, "spd": 3.4, "r": 0.36, "c": "7a5aff", "xp": 6},
	# beasts whose hides make ranged armour
	"adder": {"weak": "magic", "res": "melee", "n": "Bog Adder", "ai": "dash", "hp": 36.0, "dmg": 10.0, "spd": 2.4, "r": 0.4, "c": "6a8a3a", "xp": 5, "hide": "snakeskin"},
	"salamander": {"weak": "ranged", "res": "magic", "n": "Cinder Salamander", "ai": "chase", "hp": 64.0, "dmg": 13.0, "spd": 2.1, "r": 0.46, "c": "d0542a", "xp": 7, "hide": "salamander_hide"},
	"croc": {"weak": "magic", "res": "ranged", "n": "Glass Croc", "ai": "tank", "hp": 150.0, "dmg": 17.0, "spd": 1.5, "r": 0.6, "c": "4a8a7a", "xp": 11, "hide": "croc_hide"},
	"basilisk": {"weak": "melee", "res": "ranged", "n": "Brass Basilisk", "ai": "shoot", "hp": 96.0, "dmg": 14.0, "spd": 1.6, "r": 0.5, "c": "b89a40", "xp": 10, "shot": "ffd060", "hide": "basilisk_scale"},
	"drake": {"weak": "ranged", "res": "magic", "n": "Veil Drake", "ai": "dash", "hp": 115.0, "dmg": 17.0, "spd": 2.6, "r": 0.55, "c": "6a3ab0", "xp": 13, "hide": "drake_hide"},
	"dragon": {"weak": "magic", "res": "melee", "n": "Star Dragon", "ai": "shoot", "hp": 280.0, "dmg": 24.0, "spd": 1.8, "r": 0.78, "c": "e8c060", "xp": 26, "shot": "ffd080", "hide": "dragon_hide"},
	# farm animals: never attack, run when hit
	"cow": {"weak": "melee", "res": "", "n": "Cave Cow", "ai": "graze", "passive": true, "hp": 40.0, "dmg": 0.0, "spd": 1.3, "r": 0.55, "c": "8a6a4a", "xp": 2,
		"drops": [["cowhide", 1, 2], ["raw_beef", 1, 2]]},
	"hen": {"weak": "melee", "res": "", "n": "Cave Hen", "ai": "graze", "passive": true, "hp": 12.0, "dmg": 0.0, "spd": 1.8, "r": 0.32, "c": "e8e0d0", "xp": 1,
		"drops": [["raw_chicken", 1, 1], ["feather", 1, 3]], "lays": "egg"},
}

## Ranged armour is leather: [hide id, hide name, colour, set name]. Tier 1 comes from
## cows, the rest from a wild beast in each ring (Hoarhide from Hoarbeasts).
const LEATHERS := [
	["cowhide", "Cowhide", "9a6a40", "Leather"], ["snakeskin", "Snakeskin", "6a8a3a", "Snakeskin"],
	["salamander_hide", "Salamander Hide", "d0542a", "Salamander"], ["croc_hide", "Croc Hide", "4a8a7a", "Crocodile"],
	["basilisk_scale", "Basilisk Scales", "b89a40", "Basilisk"], ["hoarhide", "Hoarhide", "d8e4ee", "Hoarhide"],
	["drake_hide", "Drake Hide", "6a3ab0", "Drakehide"], ["dragon_hide", "Dragonhide", "e8c060", "Dragonhide"],
]
## Magic armour is cloth, dyed with each ring's plant: [set name, colour, plant].
const CLOTHS := [
	["Glowthread", "3aa8c8", "glowcap"], ["Sporesilk", "7aa038", "sporecap"], ["Emberweave", "c8402a", "firebloom"],
	["Reedweave", "2a8a6a", "lakereed"], ["Goldthread", "c89a28", "goldmoss"], ["Frostweave", "6a90e0", "frostberry"],
	["Duskweave", "8038b8", "duskbloom"], ["Starweave", "e0d4a8", "starpetal"],
]
## Piece names per style.
const PIECES := {
	"melee": {"helm": "Helm", "chest": "Chestplate", "legs": "Platelegs", "boots": "Boots", "hands": "Gauntlets"},
	"ranged": {"helm": "Coif", "chest": "Body", "legs": "Chaps", "boots": "Boots", "hands": "Vambraces"},
	"magic": {"helm": "Hood", "chest": "Robe Top", "legs": "Robe Skirt", "boots": "Shoes", "hands": "Gloves"},
}
const ARMOUR_SLOTS := ["helm", "chest", "legs", "boots", "hands"]

# Boss attack patterns are run in order, looping. phase 2 below half health adds extra.
const BOSSES := {
	"rootmaw": {"weak": "magic", "res": "ranged", "n": "The Rootmaw", "t": "Gnarled mouth of the old roots", "hp": 900.0, "dmg": 14.0, "spd": 1.6, "r": 1.3, "c": "8a5a3a",
		"pat": ["burrow", "ring:10", "summon:grub:3", "slam"], "p2": ["burrow", "ring:16"], "unique": "rootbreaker"},
	"bloomwarden": {"weak": "melee", "res": "magic", "n": "The Bloomwarden", "t": "Gardener of the drowned light", "hp": 1100.0, "dmg": 15.0, "spd": 1.4, "r": 1.35, "c": "8ac060",
		"pat": ["ring:12", "summon:crawler:3", "fan:5", "rain:4"], "p2": ["spiral", "summon:spitter:2"], "unique": "bloombow"},
	"kilnking": {"weak": "ranged", "res": "melee", "n": "The Kiln King", "t": "Crowned in slag and spite", "hp": 1300.0, "dmg": 17.0, "spd": 1.8, "r": 1.4, "c": "ff6a30",
		"pat": ["charge", "fan:7", "rain:5", "charge"], "p2": ["ring:18", "charge"], "unique": "kilncrown", "trail": true},
	"shoalmirror": {"weak": "melee", "res": "magic", "n": "Shoalmirror", "t": "The lake that learned to bite", "hp": 1500.0, "dmg": 17.0, "spd": 2.0, "r": 1.35, "c": "8ae0ff",
		"pat": ["spiral", "charge", "ring:16", "rain:6"], "p2": ["blink", "fan:9", "spiral"], "unique": "mirroredge"},
	"brasswarden": {"weak": "magic", "res": "ranged", "n": "The Brass Warden", "t": "Last guard of a sunken throne", "hp": 1800.0, "dmg": 18.0, "spd": 1.2, "r": 1.45, "c": "e0b040",
		"pat": ["beam", "summon:sentry:2", "fan:9", "ring:20"], "p2": ["beam", "rain:8"], "unique": "aegis"},
	"hoarfang": {"weak": "ranged", "res": "melee", "n": "Old Hoarfang", "t": "Winter with teeth", "hp": 2100.0, "dmg": 20.0, "spd": 2.2, "r": 1.5, "c": "e8f4ff",
		"pat": ["charge", "rain:8", "fan:11", "charge"], "p2": ["spiral", "charge", "rain:10"], "unique": "hoarfang_fang"},
	"veilmother": {"weak": "ranged", "res": "magic", "n": "The Veilmother", "t": "She who swallowed the sun", "hp": 2800.0, "dmg": 22.0, "spd": 1.6, "r": 1.6, "c": "8a4aff",
		"pat": ["blink", "spiral", "beam", "rain:10", "summon:shade:4", "ring:24"], "p2": ["blink", "spiral", "beam", "ring:30"], "unique": "veilpiercer"},
}

# ---------------- story ----------------
const STORY := {
	"intro": ["Wick", "Oh! You're awake. Good. I was starting to talk to the rocks.\n\nI'm Wick, the last spark of this hearth. Long ago the Veilmother swallowed the sun-ember and pulled a shroud over the world. We call it the Cinderveil. Everything down here has been dark and hungry since.\n\nThe ember broke into seven shards. Each one is held by something big, ugly and very proud of itself. Bring them back and I can burn bright again.\n\nStart small. Pull up some roots, make a workbench, and light a few torches. The dark is braver than it looks."],
	"boss_0": ["Wick", "The Rootmaw is down! Feel that? The hearth is warmer already.\n\nWith this shard I can temper bronze into a proper pick. Smelt copper and tin together for bronze. The green glow past the old veil wall is the Mossway. Mind the spores."],
	"boss_1": ["Wick", "Two shards! The Bloomwarden won't be pruning anyone now.\n\nI can teach your pick to bite iron. Past the Mossway the rock runs hot: the Ashen Hollows. Bring water. Or don't, it'll just boil."],
	"boss_2": ["Wick", "The Kiln King has cooled off permanently. Ha!\n\nThat's three. Coal runs thick through the ash. Smelt it with iron and you have steel, and steel will cut glassrock. Beyond the ash lies Glasswater, where the lakes still remember daylight."],
	"boss_3": ["Wick", "Shoalmirror shattered. Four shards, and I can almost see the ceiling!\n\nCobalt picks will open the Sunken Bastion. People lived there once. Something still guards their gate."],
	"boss_4": ["Wick", "The Brass Warden finally gets to rest.\n\nFive. The cold beyond the Bastion is older than the Veil itself. Rimefrost Deep. Eat something warm before you go."],
	"boss_5": ["Wick", "Old Hoarfang won't be hoarding anything.\n\nSix shards. One left, and it's inside her. The Veilheart is the last ring. When you're ready, I'll be right here. Burning."],
	"boss_6": ["Wick", "...You did it. You actually did it.\n\nThe Veilmother is gone and the sun-ember is whole. Look up! The Cinderveil is thinning.\n\nBut something past the Veilheart is stirring. The Beyond. Echoes of everything you've beaten are gathering out there, stronger than before. The world down here goes on and on. So do we."],
	"beyond": ["Wick", "Welcome to the Beyond. Out here the rings stop counting. Every step outward the dark gets meaner and the treasure gets shinier.\n\nEcho altars wake old bosses with new tricks. Meteorites fall out here. Smelt one with plenty of coal and you get starmetal, for anyone stubborn enough. That's you."],
	"altar": ["Wick", "That's a boss altar. Step into the ring around it and whatever sleeps there will wake up. Make sure you've eaten and your gear is ready."],
}

const TIPS := [
	"Hold the action button to keep swinging. It attacks enemies in reach, otherwise it mines the wall you face.",
	"Torches stop creatures from appearing nearby. Light up your base.",
	"Every creature is weak to one fighting style and resists another. Green numbers mean you found its weakness.",
	"You can carry one weapon at a time: a sword, a bow or a staff. Swap at the bag to suit the fight.",
	"Bosses stomp anyone who stands next to them too long. Hit, then step back.",
	"Glowcaps can be eaten or planted in a planter to grow more.",
	"Boss altars are hidden. Explore each ring to find them. If one stays hidden long enough, Wick will mark it on your map.",
	"Upgrade gear at the anvil. Every level adds 12% to its stats, forever.",
	"Wick posts new requests at the hearth. They pay out well.",
	"Waystones let you teleport between places you've built them.",
]

# ---------------- relics (found in caches) ----------------
const RELICS := [
	["r_coin", "Miner's Lucky Coin", "luck", 10.0], ["r_lens", "Cracked Lens", "crit", 3.0], ["r_band", "Copper Band", "maxhp", 25.0],
	["r_boot", "Old Boot", "speedp", 4.0], ["r_tooth", "Grub Tooth", "dmgp", 5.0], ["r_lamp", "Tin Lamp", "light", 1.0],
	["r_pick", "Bent Pick Head", "minep", 8.0], ["r_moss", "Pressed Moss", "regen", 0.3], ["r_spore", "Spore Locket", "luck", 12.0],
	["r_ember", "Cold Ember", "dmgp", 6.0], ["r_glass", "Sea Glass", "armorp", 6.0], ["r_pearl", "Tidepearl", "maxhp", 50.0],
	["r_gear", "Brass Gear", "mspeed", 8.0], ["r_crown", "Small Crown", "luck", 15.0], ["r_tablet", "Bastion Tablet", "xpp", 10.0],
	["r_icicle", "Eternal Icicle", "crit", 4.0], ["r_hide", "Hoarfang Tuft", "armorp", 8.0], ["r_eye", "Glass Eye", "critd", 20.0],
	["r_silk", "Veil Thread", "speedp", 5.0], ["r_mask", "Cultist Mask", "dmgp", 8.0], ["r_star", "Fallen Star", "allp", 4.0],
	["r_bell", "Silent Bell", "regen", 0.6], ["r_key", "Rusted Key", "luck", 8.0], ["r_map", "Torn Map", "speedp", 3.0],
	["r_horn", "Hollow Horn", "maxhp", 40.0], ["r_quill", "Ink Quill", "xpp", 8.0], ["r_dice", "Bone Dice", "crit", 5.0],
	["r_feather", "Ash Feather", "speedp", 4.0], ["r_compass", "Spinning Compass", "light", 1.0], ["r_heart", "Stone Heart", "armorp", 10.0],
	["r_ring", "Wedding Ring", "regen", 0.5], ["r_seed", "First Seed", "luck", 10.0], ["r_clock", "Stopped Clock", "mspeed", 10.0],
	["r_skull", "Polished Skull", "dmgp", 10.0], ["r_candle", "Endless Candle", "light", 2.0], ["r_scale", "Leviathan Scale", "maxhp", 80.0],
]

## Skills level from 0 to 100 by doing things. Each level gives a small bonus ("stat" x "per").
## Every 5 levels, and 5 more at level 100, gives a talent point for that skill's tree.
## Talents: [id, name, icon, stat, per rank, description with {v} for the total]. Five ranks
## each. Tree layout (index): 0 / 1 2 / 3 4 5 / 6 7. See TALENT_REQ.
const SKILLS := [
	{"id": "mining", "n": "Mining", "i": "pickaxe", "d": "+1% mining power per level", "stat": "minep", "per": 1.0, "how": "Break walls and ore.",
		"t": [["deep_cuts", "Deep Cuts", "pickaxe", "minep", 3.0, "+{v}% mining power"],
			["vein_sense", "Vein Sense", "gem", "t_ore", 4.0, "+{v}% chance of an extra ore from ore walls"],
			["stonewise", "Stonewise", "clock", "mspeed", 3.0, "+{v}% mining speed"],
			["pickhand", "Pickhand", "sword", "t_pickhand", 3.0, "{v}% of your mining power is added to melee damage"],
			["second_wind", "Second Wind", "heart", "t_mineheal", 0.2, "Breaking a wall heals {v}% of max health"],
			["prospector", "Prospector", "coins", "luck", 3.0, "+{v}% loot luck"],
			["rockfall_run", "Rockfall Run", "footprints", "t_minerush", 5.0, "+{v}% move speed for 3 seconds after breaking a wall"],
			["relic_finder", "Relic Finder", "sparkles", "t_relic", 0.3, "{v}% chance to unearth a gem from any wall"]]},
	{"id": "melee", "n": "Melee", "i": "sword", "d": "+0.5% melee damage per level", "stat": "meleep", "per": 0.5, "how": "Defeat creatures up close.",
		"t": [["swift_arm", "Swift Arm", "sword", "t_mspd", 3.0, "+{v}% melee attack speed"],
			["rising_fury", "Rising Fury", "flame", "t_fury", 2.0, "Each melee hit adds +2% melee damage, stacking {v} times. Resets after 3 seconds without a hit"],
			["keen_edge", "Keen Edge", "crosshair", "crit", 1.0, "+{v}% critical hit chance"],
			["iron_grip", "Iron Grip", "hammer", "meleep", 3.0, "+{v}% melee damage"],
			["bloodthirst", "Bloodthirst", "heart", "t_leech", 2.0, "{v}% chance on melee hit to heal 3% of your health"],
			["braced", "Braced", "shield", "armorp", 2.0, "+{v}% armour"],
			["giant_slayer", "Giant Slayer", "skull", "t_boss", 4.0, "+{v}% damage against guardians"],
			["thunder_swing", "Thunder Swing", "zap", "t_chain", 3.0, "{v}% chance on melee hit to arc lightning to a nearby creature"]]},
	{"id": "ranged", "n": "Ranged", "i": "bow-arrow", "d": "+0.5% ranged damage per level", "stat": "rangedp", "per": 0.5, "how": "Defeat creatures from range.",
		"t": [["quick_draw", "Quick Draw", "bow-arrow", "t_rspd", 3.0, "+{v}% ranged attack speed"],
			["steady_aim", "Steady Aim", "crosshair", "crit", 1.0, "+{v}% critical hit chance"],
			["barbed_tips", "Barbed Tips", "sword", "rangedp", 3.0, "+{v}% ranged damage"],
			["frost_fletch", "Frost Fletching", "droplet", "t_freeze", 4.0, "{v}% chance for ranged hits to freeze"],
			["skewer", "Skewer", "zap", "t_pierce", 6.0, "{v}% chance for a shot to pass through one more creature"],
			["venom_tips", "Venom Tips", "leaf", "t_poison", 4.0, "{v}% chance for hits to poison"],
			["still_hunter", "Still Hunter", "eye", "t_still", 6.0, "+{v}% ranged damage after standing still for 2 seconds"],
			["deadeye", "Deadeye", "star", "critd", 8.0, "+{v}% critical hit damage"]]},
	{"id": "magic", "n": "Magic", "i": "sparkles", "d": "+0.5% magic damage per level", "stat": "magicp", "per": 0.5, "how": "Defeat creatures with staffs.",
		"t": [["arcane_focus", "Arcane Focus", "sparkles", "magicp", 3.0, "+{v}% magic damage"],
			["mana_well", "Mana Well", "droplet", "maxmana", 10.0, "+{v} max mana"],
			["keen_mind", "Keen Mind", "eye", "t_magcrit", 2.0, "+{v}% critical chance with spells"],
			["flowing_mana", "Flowing Mana", "droplet", "manareg", 8.0, "+{v}% mana regeneration"],
			["overcharge", "Overcharge", "zap", "t_overcharge", 5.0, "+{v}% magic damage while mana is above 80%"],
			["mana_shield", "Mana Shield", "shield", "t_manashield", 4.0, "{v}% of damage you take drains mana instead"],
			["spell_echo", "Spell Echo", "star", "t_echo", 3.0, "{v}% chance a spell casts twice"],
			["soul_siphon", "Soul Siphon", "moon", "t_siphon", 5.0, "{v}% chance on spell hit to restore 10 mana"]]},
	{"id": "summoning", "n": "Summoning", "i": "book-open", "d": "+0.5% minion damage per level", "stat": "minionp", "per": 0.5, "how": "Let your familiars fight.",
		"t": [["bond", "Bond", "heart", "minionp", 3.0, "+{v}% minion damage"],
			["swift_familiars", "Swift Familiars", "zap", "t_minspd", 4.0, "+{v}% minion attack speed"],
			["lasting_bond", "Lasting Bond", "clock", "t_mindur", 10.0, "Familiars stay {v}% longer"],
			["cheap_call", "Cheap Call", "droplet", "t_mincost", 6.0, "Summoning costs {v}% less mana"],
			["pack_tactics", "Pack Tactics", "sword", "t_pack", 1.0, "+{v}% damage for every familiar you have out"],
			["familiar_guard", "Familiar Guard", "shield", "t_minguard", 1.5, "Take {v}% less damage for every familiar you have out"],
			["twin_call", "Twin Call", "sparkles", "t_twin", 8.0, "{v}% chance to summon two familiars at once"],
			["lifebond", "Lifebond", "heart", "t_minheal", 4.0, "{v}% chance on familiar hit to heal you 2% health"]]},
	{"id": "explosives", "n": "Explosives", "i": "flame", "d": "+1% blast damage per level", "stat": "explp", "per": 1.0, "how": "Blow things up with bombs.",
		"t": [["bigger_bang", "Bigger Bang", "flame", "t_radius", 8.0, "+{v}% blast radius"],
			["spare_fuse", "Spare Fuse", "package", "t_nobomb", 6.0, "{v}% chance a bomb is not used up"],
			["short_fuse", "Short Fuse", "clock", "t_fuse", 8.0, "Bombs go off {v}% sooner"],
			["shaped_charge", "Shaped Charge", "skull", "t_blastboss", 6.0, "+{v}% blast damage against guardians"],
			["powder_keg", "Powder Keg", "zap", "explp", 5.0, "+{v}% blast damage"],
			["adrenaline", "Adrenaline", "sword", "t_blastrush", 8.0, "+{v}% melee damage for 4 seconds after a blast"],
			["afterburn", "Afterburn", "flame", "t_afterburn", 15.0, "{v}% chance blasts set creatures on fire"],
			["firestorm", "Firestorm", "flame", "t_napalm", 12.0, "{v}% chance blasts leave burning ground"]]},
	{"id": "vitality", "n": "Vitality", "i": "heart", "d": "+2 max health per level", "stat": "maxhp", "per": 2.0, "how": "Defeat creatures and take hits.",
		"t": [["hardy", "Hardy", "heart", "t_hpp", 3.0, "+{v}% max health"],
			["full_vigor", "Full Vigor", "star", "t_fullhp", 2.0, "+{v}% damage while at full health"],
			["last_stand", "Last Stand", "skull", "t_lowhp", 4.0, "+{v}% damage below 30% health"],
			["mending", "Mending", "sprout", "t_mend", 0.15, "Heal {v}% of max health every second while below half health"],
			["thick_skin", "Thick Skin", "shield", "armorp", 2.0, "+{v}% armour"],
			["tonic_brewer", "Tonic Brewer", "droplet", "t_tonic", 8.0, "Tonics heal {v}% more"],
			["guardbreaker", "Guardbreaker", "shield", "t_bossres", 3.0, "Take {v}% less damage while a guardian is awake"],
			["ember_heart", "Ember Heart", "flame", "t_cheat", 3.0, "{v}% chance to survive a lethal blow with 20% health"]]},
	{"id": "foraging", "n": "Foraging", "i": "sprout", "d": "+0.4% chance of double harvests per level", "stat": "forage", "per": 0.4, "how": "Harvest plants and crops.",
		"t": [["green_thumb", "Green Thumb", "sprout", "forage", 4.0, "+{v}% chance of double harvests"],
			["hearty_greens", "Hearty Greens", "leaf", "t_raw", 6.0, "Raw food fills you {v}% more"],
			["trail_snack", "Trail Snack", "utensils", "t_snack", 1.0, "Harvesting a plant restores {v} food"],
			["thornhide", "Thornhide", "shield", "thorns", 8.0, "Creatures that hit you take {v}% of your melee damage"],
			["bramble_edge", "Bramble Edge", "sword", "critd", 4.0, "+{v}% critical hit damage"],
			["toxic_sap", "Toxic Sap", "leaf", "t_poison", 3.0, "{v}% chance for hits to poison"],
			["golden_crop", "Golden Crop", "coins", "t_golden", 3.0, "{v}% chance for a harvest to give 2 extra"],
			["wilt", "Wilt", "skull", "t_wilt", 5.0, "+{v}% damage against poisoned creatures"]]},
	{"id": "explorer", "n": "Explorer", "i": "compass", "d": "+0.1% move speed per level", "stat": "speedp", "per": 0.1, "how": "Uncover new ground.",
		"t": [["long_strides", "Long Strides", "footprints", "hunger", 5.0, "Hunger drains {v}% slower"],
			["light_feet", "Light Feet", "footprints", "t_dodge", 2.0, "{v}% chance to dodge a hit entirely"],
			["momentum", "Momentum", "zap", "speedp", 2.0, "+{v}% move speed"],
			["slip_away", "Slip Away", "clock", "t_dashcd", 6.0, "Dodge rolls recharge {v}% faster"],
			["lantern_eyes", "Lantern Eyes", "flame", "light", 0.3, "+{v} light radius"],
			["pathfinder", "Pathfinder", "map", "xpp", 3.0, "+{v}% experience for all skills"],
			["hit_and_run", "Hit and Run", "sword", "t_movedmg", 3.0, "+{v}% damage while moving"],
			["scavenger", "Scavenger", "package", "luck", 4.0, "+{v}% loot luck"]]},
	{"id": "crafting", "n": "Crafting", "i": "hammer", "d": "+0.5% armour per level", "stat": "armorp", "per": 0.5, "how": "Craft and smelt anything.",
		"t": [["mason", "Mason", "house", "t_mason", 8.0, "{v}% chance to craft double walls, floors and other placeables"],
			["thrifty", "Thrifty", "coins", "t_refund", 3.0, "{v}% chance a craft costs nothing"],
			["tempered", "Tempered", "shield", "armorp", 2.0, "+{v}% armour"],
			["alembic", "Alembic", "droplet", "t_brew", 6.0, "{v}% chance of an extra item from the alchemy table"],
			["smiths_eye", "Smith's Eye", "anvil", "dmgp", 2.0, "+{v}% damage"],
			["bellows", "Bellows", "flame", "t_smelt", 5.0, "{v}% chance of an extra bar when smelting"],
			["master_forger", "Master Forger", "anvil", "t_upcost", 4.0, "Gear upgrades cost {v}% less"],
			["bulwark", "Bulwark", "shield", "t_bulwark", 3.0, "Take {v}% less damage below 30% health"]]},
	{"id": "fishing", "n": "Fishing", "i": "droplet", "d": "+1 fishing power per level", "stat": "fishing", "per": 1.0, "how": "Catch fish with a rod.",
		"t": [["quick_bite", "Quick Bite", "clock", "t_bite", 6.0, "Fish bite {v}% faster"],
			["steady_hands", "Steady Hands", "hand", "t_zone", 6.0, "The reel zone is {v}% wider"],
			["lucky_lure", "Lucky Lure", "coins", "t_treasure", 2.0, "+{v}% chance to hook treasure"],
			["waders", "Waders", "footprints", "t_wade", 10.0, "Your boat moves {v}% faster"],
			["rare_waters", "Rare Waters", "star", "t_rarefish", 3.0, "+{v}% chance of a rare fish"],
			["double_catch", "Double Catch", "plus", "t_doublefish", 4.0, "{v}% chance to land two fish"],
			["harpooner", "Harpooner", "bow-arrow", "t_harpoon", 4.0, "{v}% of your fishing power is added to ranged damage"],
			["fish_feast", "Fish Feast", "utensils", "t_fishfeast", 4.0, "+{v}% damage for 2 minutes after eating fish"]]},
	{"id": "cooking", "n": "Cooking", "i": "utensils", "d": "+0.2% chance of an extra meal per level", "stat": "t_extrameal", "per": 0.2, "how": "Cook meals at a cookpot.",
		"t": [["hearty_portions", "Hearty Portions", "utensils", "t_mealfood", 6.0, "Meals fill you {v}% more"],
			["slow_burn", "Slow Burn", "clock", "t_buffdur", 8.0, "Meal buffs last {v}% longer"],
			["rich_flavour", "Rich Flavour", "star", "t_buffpow", 10.0, "Meal buffs are {v}% stronger"],
			["warm_belly", "Warm Belly", "heart", "regen", 0.04, "Heal {v}% of max health every second"],
			["second_helping", "Second Helping", "plus", "t_extrameal", 5.0, "{v}% chance to cook an extra meal"],
			["well_fed", "Well Fed", "sword", "t_fed", 3.0, "+{v}% damage while your food is above 60%"],
			["comfort_food", "Comfort Food", "heart", "t_mealheal", 8.0, "Meals heal {v}% more"],
			["iron_stomach", "Iron Stomach", "utensils", "hunger", 4.0, "Hunger drains {v}% slower"]]},
]

## For each talent slot, the slots of which any one must be at full rank to unlock it.
const TALENT_REQ := [[], [0], [0], [1], [1, 2], [2], [3, 4], [4, 5]]
const TALENT_MAX := 5
const SKILL_CAP := 100


## Starting backgrounds picked at character creation: a small lasting perk plus starting kit.
const BACKGROUNDS := [
	{"id": "delver", "n": "Delver", "i": "pickaxe", "d": "Mining power +15%. Starts with extra torches.", "stats": {"minep": 15.0}, "kit": {"torch": 6}},
	{"id": "warden", "n": "Warden", "i": "shield", "d": "Max health +20 and armour +10%.", "stats": {"maxhp": 20.0, "armorp": 10.0}, "kit": {}},
	{"id": "duelist", "n": "Duelist", "i": "sword", "d": "Melee damage +12% and crit chance +5%.", "stats": {"meleep": 12.0, "crit": 5.0}, "kit": {}},
	{"id": "forager", "n": "Forager", "i": "sprout", "d": "Hunger drains 30% slower. Starts with food.", "stats": {"hunger": 30.0, "forage": 10.0}, "kit": {"glowcap": 6}},
	{"id": "wayfarer", "n": "Wayfarer", "i": "footprints", "d": "Move speed +8% and +1 light radius.", "stats": {"speedp": 8.0, "light": 1.0}, "kit": {}},
	{"id": "scholar", "n": "Scholar", "i": "book-open", "d": "All skills gain 15% more experience.", "stats": {"xpp": 15.0}, "kit": {}},
]

const SKIN_TONES := ["ffe0c4", "f0c8a0", "d8a47c", "b57a52", "8a5434", "5e3822"]
const HAIR_COLS := ["2a1c14", "6a3a20", "b0702c", "e6c466", "d9d2c4", "b8342c", "3c5ab8", "6a3c9c"]
const CLOTH_COLS := ["3a7ab8", "b8443a", "4a8a3c", "c8963a", "6a4aa0", "3a3a44", "d8d0c0", "2a8a8a"]
const HAIR_STYLES := ["Short", "Long", "Bun", "Spiky"]

# ---------------- built tables ----------------
static var ITEMS := {}
static var RECIPES: Array = []
static var BLOCKS: Array = []
static var BLOCK_ID := {}
static var GROUNDS: Array = []
static var GROUND_ID := {}
static var GEAR_NAMES := {
	"pick": "Pickaxe", "sword": "Sword", "ranged": "", "helm": "Helm", "chest": "Chestplate", "legs": "Platelegs", "boots": "Boots", "shield": "Shield",
	"hands": "Gauntlets",
}
const RANGED_NAMES := ["Sling", "Shortbow", "Flamebow", "Glass Repeater", "Gilded Longbow", "Rime Crossbow", "Duskwood Bow", "Starfall Bow"]


static func _static_init() -> void:
	_build_items()
	_build_tiles()
	_build_recipes()


static func _item(id: String, d: Dictionary) -> void:
	d["id"] = id
	if not d.has("stack"):
		d["stack"] = 999
	ITEMS[id] = d


## How much of the armour total each piece carries.
const PIECE_W := {"helm": 3.0, "chest": 5.0, "legs": 4.0, "boots": 2.4, "hands": 2.0, "shield": 3.5}
## Base accuracy (out of 100) before gear; creatures in deeper rings dodge more.
const BASE_HIT := 85.0


## Stats of a piece of gear. Like a classic MMO, every piece has bonuses for its own
## fighting style and penalties for the others: a staff in plate armour rarely lands.
static func gear_stats(slot: String, t: int, style: String = "melee") -> Dictionary:
	var p := pow(1.9, t)
	var a := pow(1.55, t)
	match slot:
		"pick":
			return {"mine": 12.0 * pow(1.85, t), "melee": 4.0 * p}
		"sword":
			return {"melee": 10.0 * p, "acc_melee": 10.0}
		"ranged":
			return {"ranged": 8.0 * p, "acc_ranged": 10.0}
		"staff":
			return {"magic": 8.0 * p, "maxmana": 10.0 * t, "acc_magic": 10.0}
		"shield":
			return {"armor": 3.5 * a, "maxhp": 6.0 * a, "thorns": 4.0 + t * 1.5, "acc_ranged": -5.0, "acc_magic": -14.0}
	if not PIECE_W.has(slot):
		return {}
	var w: float = PIECE_W[slot]
	var hp := w * 4.0 * a
	var out := {}
	match style:
		"melee":
			out = {"armor": w * a, "maxhp": hp, "acc_melee": w, "meleep": w * 0.6, "acc_ranged": -w * 1.2, "acc_magic": -w * 4.0}
		"ranged":
			out = {"armor": w * a * 0.65, "maxhp": hp * 0.7, "acc_ranged": w * 1.2, "rangedp": w * 0.8, "acc_magic": -w * 2.0}
		"magic":
			out = {"armor": w * a * 0.35, "maxhp": hp * 0.5, "maxmana": w * (2.0 + t * 1.5), "manareg": w * 1.5,
				"acc_magic": w * 1.4, "magicp": w * 0.9, "acc_ranged": -w * 0.8, "acc_melee": -w * 1.2}
	if slot == "boots":
		out["speedp"] = 2.0 + t * 0.5
	return out


static func _build_items() -> void:
	_item("wood", {"n": "Rootwood", "k": "mat", "c": "a0704a", "d": "Tough, twisting wood pulled from cave roots."})
	_item("fiber", {"n": "Fiber", "k": "mat", "c": "b8c070", "d": "Stringy plant fiber."})
	_item("stone", {"n": "Stone", "k": "mat", "c": "8a8078", "d": "Rubble from mined walls."})
	_item("torch", {"n": "Torch", "k": "place", "place": "torch", "c": "ffb04a", "d": "Lights the dark and keeps creatures away."})
	for k in ORES:
		var O: Array = ORES[k]
		var first := 0
		for r in BIOMES.size():
			if BIOMES[r]["ore"] == k or BIOMES[r]["ore2"] == k:
				first = r
				break
		var od := "Fuel for smelting. Steel and the metals after it need coal." if k == "coal" else "Smelt it in a furnace."
		_item(O[0], {"n": O[1], "k": "mat", "c": O[2], "tier": first + 1, "d": od})
	for m in METALS.size():
		var M: Dictionary = METALS[m]
		_item(M["id"] + "_bar", {"n": M["n"] + " Bar", "k": "mat", "c": M["c"], "tier": m + 1, "d": "Used for tier %d gear." % (m + 1)})
	for g in GEMS.size():
		var G: Dictionary = GEMS[g]
		_item(G["id"], {"n": G["n"], "k": "mat", "c": G["c"], "tier": g + 1, "d": "A rare gem. Set it in a charm."})
		var st := {}
		st[G["stat"]] = G["v"]
		_item(G["id"] + "_charm", {"n": G["n"] + " Charm", "k": "charm", "c": G["c"], "tier": g + 1, "stats": st, "stack": 1, "d": G["d"] + "."})
	for k in MATS:
		_item(k, {"n": MATS[k][0], "k": "mat", "c": MATS[k][1], "d": "Dropped by creatures."})
	for k in FOODS:
		_item(k, {"n": FOODS[k][0], "k": "food", "c": FOODS[k][1], "heal": FOODS[k][2], "plant": true, "d": "Eat it, or grow more in a planter."})
	for m in MEALS:
		_item(m["id"], {"n": m["n"], "k": "food", "c": m["c"], "heal": m["heal"], "buff": m["buff"], "d": m["d"]})
	for m in FISH_MEALS:
		_item(m["id"], {"n": m["n"], "k": "food", "c": m["c"], "heal": m["heal"], "buff": m["buff"], "d": m["d"]})
	for ring in FISH:
		for f in ring:
			_item(f[0], {"n": f[1], "k": "food", "c": f[2], "c2": f[3], "heal": f[4], "fish": true, "rare": f[5],
				"d": ("A rare catch. " if f[5] else "") + "Eat it raw or cook it."})
	for rd in RODS:
		_item(rd[0], {"n": rd[1], "k": "rod", "c": rd[2], "fishing": rd[3], "lava": rd[4], "stack": 1,
			"d": "Fishing power %d.%s Use it facing water." % [int(rd[3]), " Can fish in lava." if rd[4] else ""]})
	for tm in TOMES:
		_item(tm[0], {"n": tm[1], "k": "tome", "c": tm[2], "tier": tm[3], "minion": 6.0 * pow(1.9, tm[3]), "fam": tm[4], "stack": 1,
			"d": "Summons a %s that fights beside you. Costs mana." % tm[4]})
	_item("blast_charge", {"n": "Blast Charge", "k": "bomb", "c": "e03a2a", "blast": 2.8, "mult": 7.0, "d": "A big blast with a wide reach."})
	_item("fire_flask", {"n": "Fire Flask", "k": "bomb", "c": "ff9a2a", "blast": 1.6, "mult": 2.5, "fire": true, "d": "Bursts into flames that keep burning."})
	for p in POTIONS:
		_item(p["id"], {"n": p["n"], "k": "potion", "c": p["c"], "heal": p["heal"], "d": "A quick healing drink for when a fight goes badly."})
	_item("return_rune", {"n": "Return Rune", "k": "rune", "c": "ffb04a", "d": "Carries you home to the hearth."})
	_item("bomb", {"n": "Cinder Bomb", "k": "bomb", "c": "ff5a2a", "d": "Blasts walls and creatures around where it lands."})
	# placeables
	var places := {
		"workbench": ["Workbench", "a0704a", "Crafts tools, furniture and more."],
		"furnace": ["Furnace", "ff8a40", "Smelts ore into bars."],
		"anvil": ["Anvil", "b8c0c8", "Forges gear and upgrades it."],
		"cookpot": ["Cookpot", "c08860", "Cooks meals that grant long buffs."],
		"alchemy": ["Alchemy Table", "a8e060", "Brews strong tonics."],
		"arcane": ["Arcane Forge", "a678ff", "Forges the strongest gear and charms."],
		"chest": ["Chest", "c09060", "Stores 30 stacks of items. Break it to pick it up again; anything inside falls out."],
		"planter": ["Planter", "7a5a3a", "Stand next to it with a plantable food (like a Glowcap) selected and tap Tend. It grows a fresh crop every 4 minutes."],
		"lamp": ["Lamp Post", "ffd080", "A bright, steady light."],
		"waystone": ["Waystone", "8ae0ff", "Build two or more. Stand next to one and tap Travel to teleport to any other waystone you've built."],
		"door": ["Door", "a0704a", "Lets you through, keeps creatures out."],
		"wall_wood": ["Wood Wall", "a0704a", "A simple wall."],
		"wall_brick": ["Stone Wall", "8a8078", "A sturdy wall."],
		"floor_planks": ["Plank Floor", "b08050", "Creatures don't spawn on built floors."],
		"floor_flag": ["Flagstone Floor", "9a9088", "Creatures don't spawn on built floors."],
		"tailor": ["Tailor's Bench", "c8a878", "Weaves cloth and makes leather and cloth armour. Upgrades them too."],
		"bridge": ["Bridge", "8a5e3a", "Planks laid over water. Build out from the shore, one piece at a time. Boats can't pass under bridges."],
		"boat": ["Rowboat", "a0704a", "The only way across water. Face water and use it to launch it, then tap Board. Tap Shore beside land to step off. Hit it with your pickaxe to pick it back up."],
	}
	for k in places:
		var d := {"n": places[k][0], "k": "place", "c": places[k][1], "d": places[k][2]}
		if k.begins_with("floor_") or k == "bridge":
			d["floor"] = k
		else:
			d["place"] = k
		_item(k, d)
	# gear
	for t in range(1, 9):
		var M: Dictionary = METALS[t - 1]
		for slot in ["pick", "sword", "ranged", "helm", "chest", "legs", "boots", "shield", "hands"]:
			var nm: String = RANGED_NAMES[t - 1] if slot == "ranged" else M["n"] + " " + GEAR_NAMES[slot]
			var d := {"n": nm, "k": slot, "tier": t, "c": M["c"], "stack": 1, "stats": gear_stats(slot, t)}
			if slot in ARMOUR_SLOTS or slot == "shield":
				d["style"] = "melee"
			if slot == "pick":
				d["d"] = "Mines walls up to tier %d." % t
			_item("%s_%d" % [slot, t], d)
		_item("staff_%d" % t, {"n": STAFF_NAMES[t - 1], "k": "ranged", "magic": true, "tier": t, "c": M["c"], "stack": 1, "stats": gear_stats("staff", t),
			"d": "Casts spells that cost mana." + (" Bolts burst on impact." if t >= 3 else "") + (" Casts three bolts (the side bolts hit for half)." if t >= 5 else "") + (" Bolts seek their target." if t >= 7 else "")})
	# leather (ranged) and cloth (magic) armour
	for t in range(1, 9):
		var L: Array = LEATHERS[t - 1]
		var C: Array = CLOTHS[t - 1]
		for slot in ARMOUR_SLOTS:
			_item("hide_%s_%d" % [slot, t], {"n": "%s %s" % [L[3], PIECES["ranged"][slot]], "k": slot, "tier": t, "c": L[2], "stack": 1,
				"style": "ranged", "stats": gear_stats(slot, t, "ranged"), "up": {L[0]: 1}})
			_item("robe_%s_%d" % [slot, t], {"n": "%s %s" % [C[0], PIECES["magic"][slot]], "k": slot, "tier": t, "c": C[1], "stack": 1,
				"style": "magic", "stats": gear_stats(slot, t, "magic"), "up": {"cloth": 1, C[2]: 1}})
		if not ITEMS.has(L[0]):
			_item(L[0], {"n": L[1], "k": "mat", "c": L[2], "tier": t, "d": "Makes tier %d ranged armour at a Tailor's Bench." % t})
	_item("cloth", {"n": "Woven Cloth", "k": "mat", "c": "d8d0b8", "d": "Spun from fiber at a Tailor's Bench. Dye it with plants to make magic robes."})
	_item("feather", {"n": "Feather", "k": "mat", "c": "f0ece0", "d": "Light and stiff. Fletchers and tailors use them."})
	_item("egg", {"n": "Egg", "k": "food", "c": "f4e8c8", "heal": 0.05, "d": "Laid by Cave Hens. Cook it for something better."})
	_item("raw_beef", {"n": "Raw Beef", "k": "food", "c": "c84a4a", "heal": 0.06, "d": "Better cooked."})
	_item("raw_chicken", {"n": "Raw Chicken", "k": "food", "c": "f0b0a0", "heal": 0.05, "d": "Better cooked."})
	_item("coin", {"n": "Coins", "k": "mat", "c": "ffcc4d", "stack": 99999, "d": "Spend them at the wandering trader. Creatures drop them, and the trader buys what you don't need."})
	_item("pick_0", {"n": "Worn Pick", "k": "pick", "tier": 0, "c": "8a7a6a", "stack": 1, "stats": gear_stats("pick", 0), "d": "Mines the soft walls of Cinder Hollow."})
	_item("sword_0", {"n": "Root Club", "k": "sword", "tier": 0, "c": "a0704a", "stack": 1, "stats": gear_stats("sword", 0)})
	var lan := [["lantern_1", "Glow Lantern", 1, 2.0, "6fe0ff"], ["lantern_2", "Ember Lantern", 3, 3.5, "ff8a40"],
		["lantern_3", "Gilded Lantern", 5, 5.0, "ffd860"], ["lantern_4", "Star Lantern", 8, 7.0, "fff0c0"]]
	for l in lan:
		_item(l[0], {"n": l[1], "k": "lantern", "tier": l[2], "c": l[4], "stack": 1, "stats": {"light": l[3], "regen": l[2] * 0.04}, "d": "Lights a wider area around you."})
	# boss uniques
	var u := {
		"rootbreaker": ["Rootbreaker", "sword", 2, {"melee": 26.0, "mine": 30.0, "arc": 40.0}, "8a5a3a", "A heavy maul. Wide swings that also mine."],
		"bloombow": ["Bloomwarden's Bow", "ranged", 3, {"ranged": 34.0, "poison": 1.0}, "8ac060", "Arrows poison their targets."],
		"kilncrown": ["Kiln Crown", "helm", 4, {"armor": 20.0, "maxhp": 60.0, "burn": 1.0, "dmgp": 10.0}, "ff6a30", "Your hits set creatures on fire."],
		"mirroredge": ["Mirror Edge", "sword", 5, {"melee": 135.0, "chain": 2.0}, "8ae0ff", "Hits leap to two more creatures."],
		"aegis": ["Warden's Aegis", "chest", 6, {"armor": 60.0, "maxhp": 260.0, "thorns": 40.0}, "e0b040", "Attackers take damage back."],
		"hoarfang_fang": ["Hoarfang Fang", "sword", 7, {"melee": 520.0, "crit": 15.0, "freeze": 1.0}, "e8f4ff", "Fast, cold, and very sharp."],
		"veilpiercer": ["Veilpiercer", "ranged", 8, {"ranged": 900.0, "pierce": 3.0}, "8a4aff", "Bolts pass through every creature in a line."],
	}
	for k in u:
		_item(k, {"n": u[k][0], "k": u[k][1], "tier": u[k][2], "stats": u[k][3], "c": u[k][4], "d": u[k][5], "stack": 1, "unique": true})


# ---------------- tiles ----------------

static func _block(id: String, d: Dictionary) -> void:
	d["id"] = id
	d["i"] = BLOCKS.size()
	for k in [["solid", true], ["hp", 30.0], ["tier", 0], ["kind", "wall"], ["drop", ""], ["dn", 1], ["light", 0.0], ["lc", "ffffff"]]:
		if not d.has(k[0]):
			d[k[0]] = k[1]
	BLOCK_ID[id] = BLOCKS.size()
	BLOCKS.append(d)


static func _ground(id: String, d: Dictionary) -> void:
	d["id"] = id
	d["i"] = GROUNDS.size()
	GROUND_ID[id] = GROUNDS.size()
	GROUNDS.append(d)


static func wall_hp(ring: int) -> float:
	return 36.0 * pow(1.85, ring)


static func _build_tiles() -> void:
	_block("air", {"solid": false, "kind": "air", "hp": 0.0})
	for r in BIOMES.size():
		var B: Dictionary = BIOMES[r]
		_block("w_" + B["wall"], {"tier": r, "hp": wall_hp(r), "drop": "stone", "map": B["map"], "ring": r})
		_block("o_" + B["ore"], _ore_block(B["ore"], r))
		_block("g_" + B["gem"], {"tier": r, "hp": wall_hp(r) * 2.5, "drop": B["gem"], "kind": "ore", "map": GEMS[r]["c"], "ring": r, "light": 0.45, "lc": GEMS[r]["c"]})
		if r > 0:
			_block("veil_%d" % r, {"tier": r, "hp": wall_hp(r) * 3.0, "drop": "", "kind": "veil", "map": "161320", "ring": r})
		_block("plant_" + B["food"], {"solid": false, "kind": "plant", "hp": 1.0, "drop": B["food"], "map": FOODS[B["food"]][1], "ring": r,
			"light": 0.35 if r in [0, 6, 7] else 0.0, "lc": FOODS[B["food"]][1]})
		_block("rock_" + B["id"], {"kind": "deco", "hp": wall_hp(r) * 0.5, "tier": 0, "drop": "stone", "map": B["map"], "ring": r})
	_block("roots", {"solid": false, "kind": "plant", "hp": 1.0, "drop": "wood", "dn": 2, "map": "8a6040"})
	_block("fiberweed", {"solid": false, "kind": "plant", "hp": 1.0, "drop": "fiber", "dn": 2, "map": "a0b060"})
	_block("pot", {"kind": "breakable", "hp": 1.0, "map": "a08060"})
	_block("cache", {"kind": "cache", "hp": 30.0, "map": "ffcc4d", "light": 0.3, "lc": "ffcc4d"})
	_block("hearth", {"kind": "hearth", "hp": 0.0, "tier": 99, "map": "ffb04a", "light": 1.0, "lc": "ffb060"})
	for r in BIOMES.size():
		_block("altar_%d" % r, {"kind": "altar", "hp": 0.0, "tier": 99, "map": "ff3a5a", "light": 0.6, "lc": "ff5a6a", "ring": r})
	var built := {
		"torch": {"solid": false, "kind": "torch", "hp": 1.0, "light": 0.95, "lc": "ffb060", "map": "ffb04a"},
		"lamp": {"solid": true, "kind": "torch", "hp": 10.0, "light": 1.25, "lc": "ffe0a0", "map": "ffd080"},
		"workbench": {"kind": "station", "hp": 10.0, "map": "a0704a"},
		"furnace": {"kind": "station", "hp": 10.0, "map": "ff8a40", "light": 0.45, "lc": "ff8a40"},
		"anvil": {"kind": "station", "hp": 10.0, "map": "b8c0c8"},
		"cookpot": {"kind": "station", "hp": 10.0, "map": "c08860", "light": 0.3, "lc": "ffa060"},
		"alchemy": {"kind": "station", "hp": 10.0, "map": "a8e060", "light": 0.3, "lc": "a8e060"},
		"arcane": {"kind": "station", "hp": 10.0, "map": "a678ff", "light": 0.5, "lc": "a678ff"},
		"chest": {"kind": "chest", "hp": 10.0, "map": "c09060"},
		"planter": {"kind": "planter", "hp": 4.0, "map": "7a5a3a", "solid": false},
		"waystone": {"kind": "waystone", "hp": 20.0, "map": "8ae0ff", "light": 0.6, "lc": "8ae0ff"},
		"door": {"kind": "door", "hp": 10.0, "map": "a0704a", "solid": false},
		"wall_wood": {"kind": "built", "hp": 20.0, "map": "8a6040"},
		"wall_brick": {"kind": "built", "hp": 45.0, "map": "8a8078"},
	}
	for k in built:
		var d: Dictionary = built[k]
		d["drop"] = k
		_block(k, d)
	for r in BIOMES.size():
		var B: Dictionary = BIOMES[r]
		_ground(B["floor"], {"map": B["fl"], "ring": r})
	# second ores were added later: registered last so saved worlds keep their block numbers
	for r in BIOMES.size():
		_block("o2_%d" % r, _ore_block(BIOMES[r]["ore2"], r))
	# the great hearth's dais fills the cells round the hearth itself
	_block("hearth_part", {"kind": "hearth", "hp": 0.0, "tier": 99, "map": "ffb04a"})
	_block("boat", {"kind": "boat", "solid": false, "hp": 2.0, "tier": 0, "drop": "boat", "map": "a0704a"})
	_block("tailor", {"kind": "station", "hp": 10.0, "map": "c8a878", "drop": "tailor"})
	for g in [["lava", "ff5a1a", true], ["water", "2a6a9a", false], ["ice", "a8d8f0", false], ["hearthstone", "6a5040", false],
			["arena", "4a2a30", false], ["floor_planks", "7a5a3a", false], ["floor_flag", "6a6660", false]]:
		_ground(g[0], {"map": g[1], "hurt": g[2]})
	# added later, so registered last to keep saved worlds' ground numbers
	_ground("bridge", {"map": "8a5e3a", "hurt": false})


static func _ore_block(k: String, r: int) -> Dictionary:
	var O: Array = ORES[k]
	return {"tier": r, "hp": wall_hp(r) * 1.6, "drop": O[0], "dn": 2, "kind": "ore", "map": O[2], "ring": r,
		"light": 0.1 if k == "coal" else 0.25, "lc": O[2], "art": k}


static func bid(id: String) -> int:
	return BLOCK_ID.get(id, 0)


static func gid(id: String) -> int:
	return GROUND_ID.get(id, 0)


# ---------------- recipes ----------------

static func _r(out: String, n: int, cost: Dictionary, st: String, hl: int = 0) -> void:
	RECIPES.append({"out": out, "n": n, "cost": cost, "st": st, "hl": hl})


static func _build_recipes() -> void:
	_r("workbench", 1, {"wood": 6}, "")
	_r("torch", 4, {"wood": 1, "fiber": 1}, "")
	_r("planter", 1, {"wood": 4, "stone": 4}, "workbench")
	_r("furnace", 1, {"stone": 15, "wood": 4}, "workbench")
	_r("chest", 1, {"wood": 10}, "workbench")
	_r("wall_wood", 2, {"wood": 2}, "workbench")
	_r("wall_brick", 2, {"stone": 4}, "workbench")
	_r("floor_planks", 4, {"wood": 2}, "workbench")
	_r("floor_flag", 4, {"stone": 3}, "workbench")
	_r("door", 1, {"wood": 4}, "workbench")
	_r("boat", 1, {"wood": 14, "fiber": 6}, "workbench")
	_r("bridge", 2, {"wood": 6, "fiber": 2, "stone": 2}, "workbench")
	_r("tailor", 1, {"wood": 8, "fiber": 10}, "workbench")
	_r("cloth", 2, {"fiber": 4}, "tailor")
	_r("sword_0", 1, {"wood": 6}, "workbench")
	_r("anvil", 1, {"bronze_bar": 6, "stone": 10}, "workbench")
	_r("cookpot", 1, {"stone": 12, "bronze_bar": 2}, "workbench")
	_r("lamp", 1, {"bronze_bar": 1, "glowcap": 1, "stone": 4}, "workbench")
	_r("tonic_1", 2, POTIONS[0]["cost"], "workbench")
	_r("return_rune", 2, {"stone": 6, "amber": 1}, "workbench")
	_r("alchemy", 1, {"iron_bar": 6, "spore_sac": 4, "wood": 10}, "workbench", 1)
	_r("waystone", 1, {"steel_bar": 4, "stone": 20, "amber": 1}, "workbench", 2)
	_r("bomb", 3, {"cinder_core": 1, "fiber": 2, "stone": 2}, "workbench", 2)
	_r("arcane", 1, {"mithril_bar": 12, "topaz": 2, "brass_cog": 6}, "anvil", 4)
	for m in METALS.size():
		_r(METALS[m]["id"] + "_bar", 1, METALS[m]["smelt"], "furnace")
	for t in range(1, 9):
		var bar: String = METALS[t - 1]["id"] + "_bar"
		var mat := ""
		if t >= 2:
			mat = BIOMES[t - 2]["mat"]
		var st := "anvil" if t <= 5 else "arcane"
		var pc := {bar: 6, "wood": 4}
		_r("pick_%d" % t, 1, pc, st, mini(t, 7))
		_r("sword_%d" % t, 1, {bar: 8, "wood": 2}, st)
		var rc := {bar: 6, "fiber": 6}
		if mat != "":
			rc[mat] = 3
		_r("ranged_%d" % t, 1, rc, st)
		var sc := {bar: 5, "wood": 4}
		sc[GEMS[t - 1]["id"]] = 1
		if mat != "":
			sc[mat] = 2
		_r("staff_%d" % t, 1, sc, st)
		var hc := {bar: 8}
		var cc := {bar: 12}
		var bc := {bar: 6}
		var lc := {bar: 10}
		var shc := {bar: 7, "wood": 3}
		if mat != "":
			hc[mat] = 2
			cc[mat] = 4
			bc[mat] = 2
			lc[mat] = 3
			shc[mat] = 2
		_r("helm_%d" % t, 1, hc, st)
		_r("chest_%d" % t, 1, cc, st)
		_r("legs_%d" % t, 1, lc, st)
		_r("boots_%d" % t, 1, bc, st)
		_r("shield_%d" % t, 1, shc, st)
		var gc := {bar: 5}
		if mat != "":
			gc[mat] = 1
		_r("hands_%d" % t, 1, gc, st)
		# leather and cloth
		var hide: String = LEATHERS[t - 1][0]
		var plant: String = CLOTHS[t - 1][2]
		var amounts := {"helm": 3, "chest": 6, "legs": 5, "boots": 3, "hands": 2}
		for slot in ARMOUR_SLOTS:
			var n: int = amounts[slot]
			var lcost := {hide: n, "fiber": maxi(1, n / 2)}
			var ccost := {"cloth": n, plant: maxi(1, n / 2)}
			if mat != "":
				lcost[mat] = maxi(1, n / 2)
				ccost[mat] = maxi(1, n / 2)
			if t >= 5 and slot == "chest":
				ccost[GEMS[t - 1]["id"]] = 1
			_r("hide_%s_%d" % [slot, t], 1, lcost, "tailor")
			_r("robe_%s_%d" % [slot, t], 1, ccost, "tailor")
	for g in GEMS.size():
		var bar: String = METALS[g]["id"] + "_bar"
		_r(GEMS[g]["id"] + "_charm", 1, {GEMS[g]["id"]: 3, bar: 4}, "anvil" if g < 5 else "arcane")
	_r("lantern_1", 1, {"bronze_bar": 4, "glowcap": 3}, "anvil")
	_r("lantern_2", 1, {"steel_bar": 6, "cinder_core": 3}, "anvil")
	_r("lantern_3", 1, {"mithril_bar": 8, "topaz": 1}, "anvil")
	_r("lantern_4", 1, {"starmetal_bar": 10, "starshard": 2}, "arcane")
	for m in MEALS + FISH_MEALS:
		_r(m["id"], 1, m["cost"], "cookpot")
	for rd in RODS:
		_r(rd[0], 1, rd[5], rd[6])
	_r("tome_1", 1, {"bronze_bar": 4, "amber": 1, "fiber": 6}, "workbench")
	_r("tome_2", 1, {"steel_bar": 5, "jade": 1, "spore_sac": 4}, "anvil")
	_r("tome_3", 1, {"mithril_bar": 6, "aquamarine": 2, "shell_plate": 4}, "anvil")
	_r("tome_4", 1, {"orichalcum_bar": 8, "opal": 2, "veil_silk": 4}, "arcane")
	_r("blast_charge", 2, {"cinder_core": 2, "steel_bar": 1, "fiber": 2}, "workbench", 3)
	_r("fire_flask", 2, {"firebloom": 2, "cinder_core": 1, "stone": 2}, "workbench", 2)
	for i in range(1, POTIONS.size()):
		_r(POTIONS[i]["id"], 2, POTIONS[i]["cost"], POTIONS[i]["st"])


const STATION_NAMES := {"": "By hand", "workbench": "Workbench", "furnace": "Furnace", "anvil": "Anvil", "cookpot": "Cookpot",
	"alchemy": "Alchemy Table", "arcane": "Arcane Forge", "tailor": "Tailor's Bench"}

const STAT_NAMES := {
	"melee": "Melee damage", "ranged": "Ranged damage", "mine": "Mining power", "armor": "Armour", "maxhp": "Max health",
	"speedp": "Move speed", "light": "Light radius", "regen": "Regeneration", "luck": "Loot bonus", "dmgp": "Damage",
	"minep": "Mining power", "mspeed": "Mining speed", "armorp": "Armour", "crit": "Critical chance", "critd": "Critical damage",
	"allp": "Every stat", "xpp": "Skill XP", "thorns": "Thorns", "poison": "Poison", "burn": "Burn", "chain": "Chain hits",
	"freeze": "Freeze", "pierce": "Pierce", "arc": "Swing width", "meleep": "Melee damage", "rangedp": "Ranged damage", "forage": "Double harvest",
	"magic": "Magic damage", "magicp": "Magic damage", "maxmana": "Max mana", "manareg": "Mana regeneration", "minionp": "Familiar damage",
	"explp": "Blast damage", "fishing": "Fishing power",
	"acc_melee": "Melee accuracy", "acc_ranged": "Ranged accuracy", "acc_magic": "Magic accuracy",
}
const PCT_STATS := ["speedp", "luck", "dmgp", "minep", "mspeed", "armorp", "crit", "critd", "allp", "xpp", "meleep", "rangedp", "forage", "thorns", "arc", "magicp", "manareg", "minionp", "explp"]
