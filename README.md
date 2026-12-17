# Cinderveil

A top-down mining, crafting and survival adventure for Android, built with Godot 4.

The sun-ember that warmed the underworld was swallowed by the Veilmother. Only a single hearth still burns, tended by Wick, a small flame spirit. Dig outward through eight rings of caverns. Smelt ore, forge gear, cook meals, grow crops and build bases. Wake the guardians sleeping on their altars, and win back the seven ember shards.

## The world
- **Eight rings** around the hearth: Cinder Hollow, Mossway, Ashen Hollows, Glasswater, Sunken Bastion, Rimefrost Deep, Veilheart, and the endless Beyond.
- Every ring has its own walls, ore, gem, plants, creatures and boss. A shimmering veil keeps you out of each ring until you have a strong enough pickaxe.
- The world is generated from a seed and is effectively endless. Echo altars in the Beyond keep spawning harder guardians forever.

## Things to do
- Mine and explore. Light the dark with torches and lamps; creatures only spawn in darkness.
- Crafting stations: workbench, furnace, anvil, cookpot, alchemy table, arcane forge.
- Eight gear tiers, plus lanterns, gem charms, unique boss drops and endless upgrades.
- Cook meals for long buffs, brew tonics, and plant crops in planters.
- Build: walls, floors, doors, chests and waystones for fast travel.
- Wick's requests, six skills, 36 relics, a journal and a full world map.
- Create your character: name, hair, skin and clothes, plus a starting background with its own perk.
- Hunger: keep fed to heal faster. Starving stops healing and slows you down. Cooked meals fill you more than raw food.

## Controls
- Left half of the screen: move.
- Big button: mine, attack or shoot, whatever is in front of you. Hold it to keep going.
- Hand: use the selected hotbar item. Footsteps: dodge roll. The gold pill appears when you can interact.
- Keyboard: WASD to move, J action, K use, Space dodge, E interact, I bag, M map, 1-6 hotbar.

## Building
- Pixel art. Creatures, objects and items are 3D models rendered down to outlined 16-pixel sprites by `tools/bake.gd`: `godot --path . res://tools/bake.tscn --rendering-method forward_plus`. The player is hand-drawn pixel by pixel in `scripts/pixel_char.gd` (4 hair styles, 3 directions, 4 walk frames) and recoloured from the look chosen at character creation. Interface icons are hand-drawn in `scripts/pixel_icons.gd`.
- Ground and wall tiles are drawn pixel by pixel by `tools/pixel_tiles.gd`: `godot --headless --path . res://tools/pixel_tiles.tscn`.
- Everything is drawn at 3 screen pixels per art pixel, with nearest filtering.
- Tests: `res://tests/smoke.tscn` (headless playthrough), `res://tests/shots.tscn` (screenshots) and `res://tests/worldmap.tscn` (world overview).
- To export, use the "Android" preset.

Font: our own bitmap font (`scripts/pixel_font.gd`). Icons: Lucide (ISC). See `assets/licenses`.
