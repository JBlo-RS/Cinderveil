extends Node
## Checks the public downloads page for a newer version of the game.
## Downloading opens the APK link in the browser; Android then offers to install it.

const API := "https://api.github.com/repos/JBlo-RS/Cinderveil-releases/releases/latest"
const PAGE := "https://github.com/JBlo-RS/Cinderveil-releases/releases/latest"

signal changed

var state := "idle" # idle, checking, latest, available, failed
var latest := ""
var url := ""
var _http: HTTPRequest


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))


func check() -> void:
	if state == "checking":
		return
	state = "checking"
	changed.emit()
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(_done)
	var err := _http.request(API, PackedStringArray(["User-Agent: Cinderveil-game", "Accept: application/vnd.github+json"]))
	if err != OK:
		_fail()


func _fail() -> void:
	state = "failed"
	if _http:
		_http.queue_free()
		_http = null
	changed.emit()


func _done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail()
		return
	var j = JSON.parse_string(body.get_string_from_utf8())
	if typeof(j) != TYPE_DICTIONARY:
		_fail()
		return
	latest = str(j.get("tag_name", "")).trim_prefix("v")
	url = PAGE
	for a in j.get("assets", []):
		if typeof(a) == TYPE_DICTIONARY and str(a.get("name", "")).ends_with(".apk"):
			url = str(a.get("browser_download_url", PAGE))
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


func download() -> void:
	OS.shell_open(url if url != "" else PAGE)


func status_text() -> String:
	match state:
		"checking":
			return "Checking for updates..."
		"latest":
			return "You have the latest version."
		"available":
			return "Version %s is ready to download." % latest
		"failed":
			return "Couldn't reach the update server. Check your connection."
	return ""
