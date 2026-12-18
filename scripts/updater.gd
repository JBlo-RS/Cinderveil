extends Node
## Checks the public downloads page for a newer version of the game.
## On Android the new APK is downloaded inside the game, then handed to Android's
## installer (Android asks once to allow installs from Cinderveil).
## Anywhere else, or if that fails, the download link opens in the browser instead.

const API := "https://api.github.com/repos/JBlo-RS/Cinderveil-releases/releases/latest"
const PAGE := "https://github.com/JBlo-RS/Cinderveil-releases/releases/latest"
const FILE := "user://update.apk"

signal changed
signal progress(frac: float)

var state := "idle" # idle, checking, latest, available, downloading, ready, failed
var latest := ""
var url := ""
var size := 0
var error := ""
var _http: HTTPRequest
var _dl: HTTPRequest
var _tick := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# a leftover download from the last update is no longer needed
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))


func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))


func check() -> void:
	if state in ["checking", "downloading"]:
		return
	state = "checking"
	error = ""
	changed.emit()
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	add_child(_http)
	_http.request_completed.connect(_done)
	var err := _http.request(API, PackedStringArray(["User-Agent: Cinderveil-game", "Accept: application/vnd.github+json"]))
	if err != OK:
		_fail("Couldn't reach the update server. Check your connection.")


func _fail(msg: String) -> void:
	state = "failed"
	error = msg
	if _http:
		_http.queue_free()
		_http = null
	changed.emit()


func _done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("Couldn't reach the update server (%s). Try again in a minute." % (str(code) if code != 0 else "no connection"))
		return
	var j = JSON.parse_string(body.get_string_from_utf8())
	if typeof(j) != TYPE_DICTIONARY:
		_fail("The update server sent something odd. Try again later.")
		return
	latest = str(j.get("tag_name", "")).trim_prefix("v")
	url = PAGE
	for a in j.get("assets", []):
		if typeof(a) == TYPE_DICTIONARY and str(a.get("name", "")).ends_with(".apk"):
			url = str(a.get("browser_download_url", PAGE))
			size = int(a.get("size", 0))
	state = "available" if newer(latest, version()) else "latest"
	_http.queue_free()
	_http = null
	changed.emit()


## True if version a is later than version b ("1.10.0" > "1.9.2").
static func newer(a: String, b: String) -> bool:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return x > y
	return false


## Get the update. On Android it downloads here and then opens the installer.
func download() -> void:
	if state == "downloading":
		return
	if state == "ready":
		install()
		return
	if OS.get_name() != "Android" or url == "" or url == PAGE:
		OS.shell_open(url if url != "" else PAGE)
		return
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	_dl = HTTPRequest.new()
	_dl.use_threads = true
	_dl.download_file = FILE
	_dl.max_redirects = 10
	_dl.timeout = 0.0
	add_child(_dl)
	_dl.request_completed.connect(_downloaded)
	var err := _dl.request(url, PackedStringArray(["User-Agent: Cinderveil-game", "Accept: application/octet-stream"]))
	if err != OK:
		_dl.queue_free()
		_dl = null
		OS.shell_open(url)
		return
	state = "downloading"
	error = ""
	changed.emit()


func _process(dt: float) -> void:
	if state != "downloading" or _dl == null:
		return
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.25
		progress.emit(fraction())


## 0..1 of the download so far.
func fraction() -> float:
	if _dl == null:
		return 1.0 if state == "ready" else 0.0
	var total := _dl.get_body_size()
	if total <= 0:
		total = size
	return clampf(float(_dl.get_downloaded_bytes()) / float(maxi(total, 1)), 0.0, 1.0)


func _downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_dl.queue_free()
	_dl = null
	var got := 0
	if FileAccess.file_exists(FILE):
		var f := FileAccess.open(FILE, FileAccess.READ)
		if f:
			got = f.get_length()
			f.close()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or got < 1000000 or (size > 0 and got != size):
		state = "available"
		error = "The download didn't finish. Check your connection and tap the button again."
		changed.emit()
		return
	state = "ready"
	changed.emit()
	install()


## Hand the downloaded APK to Android's installer.
func install() -> void:
	if not FileAccess.file_exists(FILE):
		state = "available"
		changed.emit()
		return
	var err := OS.shell_open(ProjectSettings.globalize_path(FILE))
	if err != OK:
		error = "Couldn't open the installer, so the update is opening in your browser instead."
		changed.emit()
		OS.shell_open(url)


func status_text() -> String:
	if error != "":
		return error
	match state:
		"checking":
			return "Checking for updates..."
		"latest":
			return "You have the latest version."
		"available":
			return "Version %s is ready." % latest
		"downloading":
			return "Downloading %s... %d%%" % [latest, int(fraction() * 100.0)]
		"ready":
			return "Version %s downloaded. Tap Install on the Android prompt." % latest
	return ""


## What the update button should say.
func button_text() -> String:
	match state:
		"downloading":
			return "Downloading %d%%" % int(fraction() * 100.0)
		"ready":
			return "Install %s" % latest
	return "Update to %s" % latest
