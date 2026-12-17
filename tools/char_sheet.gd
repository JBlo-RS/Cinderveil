extends SceneTree
## Writes build/char_sheet.png: every hair style, direction and walk frame, scaled up.

const PC = preload("res://scripts/pixel_char.gd")


func _init() -> void:
	var looks := [
		{"hair": 0, "skin": "f0c8a0", "hc": "6a3a20", "shirt": "3a7ab8", "pants": "4a4038"},
		{"hair": 1, "skin": "d8a47c", "hc": "e6c466", "shirt": "b8443a", "pants": "3a3a44"},
		{"hair": 2, "skin": "8a5434", "hc": "2a1c14", "shirt": "4a8a3c", "pants": "c8963a"},
		{"hair": 3, "skin": "ffe0c4", "hc": "b8342c", "shirt": "6a4aa0", "pants": "3a7ab8"},
	]
	var k := 6
	var sheet := Image.create(12 * (PC.W + 2) * k, looks.size() * (PC.H + 2) * k, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("2a2220"))
	for li in looks.size():
		var i := 0
		for d in ["down", "side", "up"]:
			for f in 4:
				var img: Image = PC.build(looks[li], d, f)
				img.resize(PC.W * k, PC.H * k, Image.INTERPOLATE_NEAREST)
				sheet.blend_rect(img, Rect2i(0, 0, PC.W * k, PC.H * k), Vector2i(i * (PC.W + 2) * k, li * (PC.H + 2) * k))
				i += 1
	sheet.save_png("res://build/char_sheet.png")
	print("CHAR SHEET DONE")
	quit()
