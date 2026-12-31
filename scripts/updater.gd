class_name Updater
extends Node
## Sucht auf GitHub nach einer neuen Version, lädt sie auf Wunsch und tauscht das Programm aus.
## Der Ordner und der Eintrag im Startmenü bleiben gleich, Spielstände und Einstellungen liegen woanders.

signal found   # eine neuere Version ist da
signal done(ok: bool)

const API := "https://api.github.com/repos/markuspinkall-ux/voxelklon/releases/latest"
const FROM := "https://github.com/markuspinkall-ux/voxelklon/releases/download/"
const DIR := "user://update"
enum { NONE, FOUND, LOADING, READY }

var state := NONE
var version := ""     # die neue Version ohne „v“
var early := false
var checking := false
var current := false  # nachgesehen, und es gibt nichts Neueres
var error := ""
var urls := {}
var loader: HTTPRequest
var wait := 0.0

static func possible() -> bool:
	return OS.has_feature("template") and OS.get_name() in ["Linux", "Windows"] and not Net.dedicated and not Net.preview_client

static func package() -> String:
	return "hijacked-ship-windows.zip" if Startmenu.windows() else "hijacked-ship-linux.tar.gz"

static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in 3:
		var m := int(x[i]) if i < x.size() else 0
		var n := int(y[i]) if i < y.size() else 0
		if m != n:
			return m > n
	return false

func _ready() -> void:
	if not possible():
		set_process(false)
		return
	# Reste vom letzten Update. Unter Windows lässt sich das alte Programm erst löschen, wenn es beendet ist.
	Account.changed.connect(_account_refresh)
	_clean()
	if FileAccess.file_exists(OS.get_executable_path() + ".alt"):
		DirAccess.remove_absolute(OS.get_executable_path() + ".alt")

func _account_refresh() -> void:
	if state == FOUND:
		state = NONE
		urls.clear()
	if state == NONE:
		wait = 0.0

func _process(dt: float) -> void:
	wait -= dt
	if wait <= 0.0 and state == NONE:
		wait = 1200.0
		check()

func _clean() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))

func _fetch(url: String, file := "") -> Array:
	var h := HTTPRequest.new()
	h.use_threads = true
	h.timeout = 20.0 if file == "" else 0.0
	h.download_file = file
	add_child(h)
	if file != "":
		loader = h
	var out := [0, PackedByteArray()]
	if h.request(url, ["User-Agent: hijacked-ship", "Accept: application/vnd.github+json" if file == "" else "Accept: */*"]) == OK:
		var r: Array = await h.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS:
			out = [r[1], r[3]]
	loader = null
	h.queue_free()
	return out

func check() -> void:
	if checking or state != NONE:
		return
	checking = true
	await _check_release()
	checking = false

func _check_release() -> void:
	early = false
	var own: String = Net.args.get("update-api", "")   # nur für Tests
	var r: Array = await _fetch(own if own != "" else API)
	var d = JSON.parse_string(r[1].get_string_from_utf8()) if r[0] == 200 else null
	if own == "" and Account.on():
		var preview := await Account.early_release()
		if preview.get("ok", false) and preview.get("available", false) and newer(str(preview.get("tag_name", "")).trim_prefix("v"), str(d.get("tag_name", "")).trim_prefix("v") if d is Dictionary else Net.version):
			d = preview
			early = true
	if not d is Dictionary or state != NONE:
		return
	var tag := str(d.get("tag_name", ""))
	var rule := RegEx.create_from_string("^v\\d+\\.\\d+\\.\\d+$")
	if rule.search(tag) == null:
		return
	if not newer(tag.substr(1), Net.version):
		current = true
		return
	urls = {}
	for a in d.get("assets", []):
		var u := str(a.get("browser_download_url", ""))
		if own != "" or (early and u.begins_with(Account.address() + "/index.php?p=early_download&ticket=")) or (not early and u.begins_with(FROM)):
			urls[str(a.get("name", ""))] = u
	if urls.has(package()) and urls.has("SHA256SUMS"):
		version = tag.substr(1)
		state = FOUND
		found.emit()

## Anteil des Downloads von 0 bis 1
func progress() -> float:
	if loader == null or loader.get_body_size() <= 0:
		return 0.0
	return float(loader.get_downloaded_bytes()) / loader.get_body_size()

func start() -> void:
	if state != FOUND:
		return
	state = LOADING
	if early:
		var preview := await Account.early_release()
		if not preview.get("available", false) or str(preview.get("tag_name", "")) != "v" + version:
			early = false
			state = NONE
			wait = 0.0
			return
		urls.clear()
		for a in preview.get("assets", []):
			var u := str(a.get("browser_download_url", ""))
			if u.begins_with(Account.address() + "/index.php?p=early_download&ticket="):
				urls[str(a.get("name", ""))] = u
		if not urls.has(package()) or not urls.has("SHA256SUMS"):
			state = NONE
			wait = 0.0
			return
	error = await _install()
	state = READY if error == "" else FOUND
	_clean()
	done.emit(error == "")

func _install() -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var sums: Array = await _fetch(urls["SHA256SUMS"])
	var want := ""
	for line in sums[1].get_string_from_utf8().split("\n") if sums[0] == 200 else []:
		var p: PackedStringArray = line.strip_edges().split(" ", false)
		if p.size() == 2 and p[1].trim_prefix("*") == package():
			want = p[0]
	var file := DIR.path_join(package())
	var r: Array = await _fetch(urls[package()], file)
	if want == "" or r[0] != 200:
		return "Der Download hat nicht geklappt. Versuch es später noch einmal."
	if FileAccess.get_sha256(file) != want:
		return "Der Download ist beschädigt. Versuch es noch einmal."
	var exe := OS.get_executable_path()
	if early:
		var folder := "user://preview/".path_join(version)
		DirAccess.make_dir_recursive_absolute(folder)
		exe = ProjectSettings.globalize_path(folder.path_join("HijackedShip.exe" if Startmenu.windows() else "HijackedShip.x86_64"))
	var fresh := exe + ".neu"
	var bytes := _unpack(file)
	if bytes.is_empty():
		return "Das Paket lässt sich nicht entpacken."
	var f := FileAccess.open(fresh, FileAccess.WRITE)
	if f == null:
		return "Der Spielordner ist schreibgeschützt: " + exe.get_base_dir()
	f.store_buffer(bytes)
	var bad := f.get_error() != OK
	f.close()
	if bad:
		DirAccess.remove_absolute(fresh)
		return "Der Platz auf der Festplatte reicht nicht."
	if not Startmenu.windows():
		FileAccess.set_unix_permissions(fresh, 0x1ed)   # 755
	# Ein laufendes Programm lässt sich umbenennen, aber nicht überschreiben
	if FileAccess.file_exists(exe + ".alt"):
		DirAccess.remove_absolute(exe + ".alt")
	if FileAccess.file_exists(exe) and DirAccess.rename_absolute(exe, exe + ".alt") != OK:
		DirAccess.remove_absolute(fresh)
		return "Das alte Programm lässt sich nicht ersetzen."
	if DirAccess.rename_absolute(fresh, exe) != OK:
		DirAccess.rename_absolute(exe + ".alt", exe)
		return "Das neue Programm lässt sich nicht einsetzen."
	program = exe
	return ""

var program := ""

func _unpack(file: String) -> PackedByteArray:
	if Startmenu.windows():
		var z := ZIPReader.new()
		if z.open(file) != OK:
			return PackedByteArray()
		return z.read_file("HijackedShip/HijackedShip.exe")
	var dir := ProjectSettings.globalize_path(DIR)
	if OS.execute("tar", ["-xzf", ProjectSettings.globalize_path(file), "-C", dir, "--no-same-owner"]) != 0:
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(DIR.path_join("HijackedShip.x86_64"))

func restart() -> void:
	OS.create_process(program, ["--", "--preview-client", "--stable-exe=" + OS.get_executable_path()] if early else [])
	get_tree().quit()

## Für Tests: ohne Bedienung aktualisieren und beenden
func run_now() -> void:
	set_process(false)
	if Net.args["update-jetzt"] == "verbindung":   # erreicht das Spiel GitHub, auch über die Weiterleitung beim Download?
		var a: Array = await _fetch(API)
		var b: Array = await _fetch(FROM.replace("download/", "latest/download/SHA256SUMS"))
		print("GitHub antwortet mit %d und %d" % [a[0], b[0]])
		get_tree().quit(0 if a[0] != 0 and b[0] == 200 else 1)
		return
	await check()
	print("Gefunden: ", version if state == FOUND else "nichts Neues")
	if state == FOUND:
		await start()
		print("Aktualisiert" if state == READY else "Fehlgeschlagen: " + error)
	if state == READY and Net.args["update-jetzt"] == "neustart":
		restart()
	else:
		get_tree().quit(0 if state == READY else 1)
