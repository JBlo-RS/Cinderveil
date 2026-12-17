extends Node
## Renders the generated world to build/worldmap.png (1 pixel per STEP tiles).

const D = preload("res://scripts/data.gd")
const W = preload("res://scripts/world.gd")
const HUD = preload("res://scripts/hud.gd")


func _ready() -> void:
	var w := W.new()
	w.setup(12345)
	var R := int(OS.get_environment("MAPR")) if OS.get_environment("MAPR") != "" else 760
	var step := 1 if R < 300 else 2
	var n := R * 2 / step
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var counts := {}
	for j in n:
		for i in n:
			var x := -R + i * step
			var y := -R + j * step
			var v := w.gen_cell(x, y)
			var col: Color
			if v.y != 0:
				var B: Dictionary = D.BLOCKS[v.y]
				col = Color(B["map"])
				if B["kind"] == "wall":
					col = col.darkened(0.55)
				counts[B["kind"]] = counts.get(B["kind"], 0) + 1
			else:
				col = Color(D.GROUNDS[v.x]["map"]).lightened(0.25)
				counts["open"] = counts.get("open", 0) + 1
			img.set_pixel(i, j, col)
	for a in w.arenas:
		var c: Vector2i = a["c"]
		var px := (c.x + R) / step
		var py := (c.y + R) / step
		if px > 2 and py > 2 and px < n - 3 and py < n - 3:
			img.fill_rect(Rect2i(px - 2, py - 2, 5, 5), Color.RED)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	img.save_png("res://build/worldmap.png")
	print("MAP DONE ", counts)
	get_tree().quit()
