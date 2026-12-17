extends Node
## Procedural sound effects and an ambient music bed. Autoloaded as "Sfx".

const RATE := 22050
var sounds := {}
var pool: Array[AudioStreamPlayer] = []
var _next := 0
var _last_play := {}

# ambient music
var music: AudioStreamPlayer
var gen_pb: AudioStreamGeneratorPlayback
var _t := 0.0
var _note_t := 0.0
var _notes: Array = []
var _mood := 0
const SCALES := [
	[0, 3, 5, 7, 10], [0, 2, 3, 7, 8], [0, 2, 4, 7, 9], [0, 3, 5, 6, 10],
	[0, 2, 3, 5, 7], [0, 3, 5, 7, 8], [0, 2, 5, 7, 9], [0, 1, 5, 7, 8], [0, 1, 3, 6, 8],
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)
	sounds["hit"] = _make(0.07, func(t, _i): return _noise() * 0.3 * exp(-t * 70.0) + sin(t * TAU * (220.0 - t * 900.0)) * 0.45 * exp(-t * 40.0))
	sounds["crit"] = _make(0.14, func(t, _i): return sin(t * TAU * (900.0 - t * 3000.0)) * 0.35 * exp(-t * 22.0) + _noise() * 0.2 * exp(-t * 40.0))
	sounds["mine"] = _make(0.09, func(t, _i): return _noise() * 0.35 * exp(-t * 55.0) + sin(t * TAU * 420.0) * 0.3 * exp(-t * 50.0) + sin(t * TAU * 1300.0) * 0.12 * exp(-t * 70.0))
	sounds["break"] = _make(0.3, func(t, _i): return _noise() * 0.55 * exp(-t * 14.0) + sin(t * TAU * (150.0 - t * 200.0)) * 0.45 * exp(-t * 12.0))
	sounds["swing"] = _make(0.14, func(t, _i): return _noise() * 0.25 * sin(t / 0.14 * PI))
	sounds["shoot"] = _make(0.16, func(t, _i): return sin(t * TAU * (700.0 - t * 2500.0)) * 0.3 * exp(-t * 16.0))
	sounds["kill"] = _make(0.28, func(t, _i): return _noise() * 0.35 * exp(-t * 12.0) + sin(t * TAU * (300.0 - t * 700.0)) * 0.35 * exp(-t * 9.0))
	sounds["hurt"] = _make(0.22, func(t, _i): return sin(t * TAU * (180.0 - t * 300.0)) * 0.5 * exp(-t * 12.0) + _noise() * 0.2 * exp(-t * 20.0))
	sounds["death"] = _make(1.0, func(t, _i): return sin(t * TAU * (220.0 - t * 160.0)) * 0.4 * exp(-t * 2.5))
	sounds["pickup"] = _make(0.1, func(t, _i): return sin(t * TAU * (880.0 + t * 2000.0)) * 0.2 * exp(-t * 25.0))
	sounds["place"] = _make(0.12, func(t, _i): return sin(t * TAU * 160.0) * 0.45 * exp(-t * 30.0) + _noise() * 0.15 * exp(-t * 40.0))
	sounds["eat"] = _make(0.25, func(t, _i): return _noise() * 0.25 * (0.5 + 0.5 * sin(t * TAU * 22.0)) * exp(-t * 6.0))
	sounds["denied"] = _make(0.18, func(t, _i): return (1.0 if fmod(t * 140.0, 1.0) > 0.5 else -1.0) * 0.12 * exp(-t * 10.0))
	sounds["dash"] = _make(0.2, func(t, _i): return _noise() * 0.3 * sin(t / 0.2 * PI) * (0.5 + t * 3.0))
	sounds["ui"] = _make(0.06, func(t, _i): return sin(t * TAU * 520.0) * 0.25 * exp(-t * 60.0))
	sounds["equip"] = _make(0.18, func(t, _i): return sin(t * TAU * 330.0) * 0.25 * exp(-t * 20.0) + sin(t * TAU * 1250.0) * 0.12 * exp(-t * 30.0))
	sounds["craft"] = _make(0.3, func(t, _i): return sin(t * TAU * (523.0 if t < 0.1 else 784.0)) * 0.3 * exp(-t * 8.0) + _noise() * 0.1 * exp(-t * 40.0))
	sounds["forge"] = _make(0.5, func(t, _i): return (sin(t * TAU * 1250.0) + sin(t * TAU * 1870.0) * 0.6) * 0.18 * exp(-t * 7.0) + _noise() * 0.2 * exp(-t * 30.0))
	sounds["level"] = _make(0.7, func(t, _i): return sin(t * TAU * (523.0 if t < 0.12 else (659.0 if t < 0.24 else (784.0 if t < 0.36 else 1046.0)))) * 0.28 * exp(-maxf(0.0, t - 0.36) * 5.0))
	sounds["relic"] = _make(0.9, func(t, _i): return (sin(t * TAU * 880.0) + sin(t * TAU * 1320.0) + sin(t * TAU * 1760.0 * (1.0 + t * 0.1))) * 0.12 * exp(-t * 3.5))
	sounds["win"] = _make(1.1, func(t, _i): return sin(t * TAU * (392.0 if t < 0.18 else (523.0 if t < 0.36 else 659.0))) * 0.3 * exp(-maxf(0.0, t - 0.36) * 3.0))
	sounds["boss"] = _make(1.6, func(t, _i): return (sin(t * TAU * 55.0) + 0.5 * sin(t * TAU * 82.5)) * 0.5 * minf(1.0, t * 6.0) * exp(-t * 1.6) + _noise() * 0.12 * exp(-t * 2.5))
	sounds["blast"] = _make(0.7, func(t, _i): return _noise() * 0.8 * exp(-t * 6.0) + sin(t * TAU * (90.0 - t * 80.0)) * 0.5 * exp(-t * 4.0))
	sounds["summon"] = _make(0.6, func(t, _i): return sin(t * TAU * (120.0 + t * 400.0)) * 0.3 * exp(-t * 4.0))
	sounds["teleport"] = _make(0.6, func(t, _i): return sin(t * TAU * (300.0 + t * 1800.0)) * 0.25 * exp(-t * 4.0) + sin(t * TAU * (600.0 + t * 2400.0)) * 0.1 * exp(-t * 4.0))
	_setup_music()


func _noise() -> float:
	return randf() * 2.0 - 1.0


func _make(dur: float, f: Callable) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var v := clampf(float(f.call(t, i)), -1.0, 1.0)
		if i > n - 200:
			v *= float(n - i) / 200.0
		data.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func play(name: String, pitch: float = 1.0, vol: float = 0.0) -> void:
	if not Game.setting("sfx") or not sounds.has(name):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(name, 0)) < 35:
		return
	_last_play[name] = now
	var p := pool[_next]
	_next = (_next + 1) % pool.size()
	p.stream = sounds[name]
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.volume_db = vol
	p.play()


func vibrate(ms: int) -> void:
	if Game.setting("vib") and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


# ---------------- ambient music ----------------

func _setup_music() -> void:
	music = AudioStreamPlayer.new()
	var g := AudioStreamGenerator.new()
	g.mix_rate = RATE
	g.buffer_length = 0.25
	music.stream = g
	music.volume_db = -14.0
	add_child(music)
	music.play()
	gen_pb = music.get_stream_playback()


func set_mood(biome: int) -> void:
	_mood = clampi(biome, 0, SCALES.size() - 1)


func _process(_d: float) -> void:
	if gen_pb == null:
		return
	var on := Game.setting("music")
	var frames := gen_pb.get_frames_available()
	var root := 55.0 * pow(2.0, float(_mood % 5) / 12.0)
	var sc: Array = SCALES[_mood]
	for i in frames:
		_t += 1.0 / RATE
		_note_t -= 1.0 / RATE
		if _note_t <= 0.0:
			_note_t = randf_range(0.6, 2.2)
			var deg: int = sc[randi() % sc.size()]
			var oct := 2 + randi() % 2
			_notes.append([root * pow(2.0, oct + deg / 12.0), 0.0])
			if _notes.size() > 6:
				_notes.pop_front()
		var lfo := 0.5 + 0.5 * sin(_t * 0.25)
		var v := sin(_t * TAU * root) * 0.16 + sin(_t * TAU * root * 1.5 + lfo) * 0.07 * lfo + sin(_t * TAU * root * 2.003) * 0.05
		for n in _notes:
			n[1] += 1.0 / RATE
			v += sin(_t * TAU * n[0]) * 0.11 * exp(-n[1] * 1.6) * minf(1.0, n[1] * 60.0)
		if not on:
			v = 0.0
		gen_pb.push_frame(Vector2(v, v))
