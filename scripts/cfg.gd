extends Node
## Persönliche Einstellungen, liegen in user://settings.cfg.

var player_name := "Spieler"
var sensitivity := 1.0
var volume := 0.8
var fullscreen := false
var fov := 78.0
var server := ""       # leer: Server aus ui/server.txt
var server_password := ""
var quality := 1  # 0 niedrig, 1 mittel, 2 hoch
var menu_entry := true  # Eintrag im Startmenü
var menu_exe := ""      # Windows: worauf der Eintrag zeigt
const PATH := "user://settings.cfg"
const KEYS := ["player_name", "sensitivity", "volume", "fullscreen", "fov", "server", "server_password", "quality", "menu_entry", "menu_exe"]

func _ready() -> void:
	var f := ConfigFile.new()
	if f.load(PATH) == OK:
		for k in KEYS:
			var v = f.get_value("s", k, get(k))
			if typeof(v) == typeof(get(k)):
				set(k, v)
	apply()

func save() -> void:
	var f := ConfigFile.new()
	for k in KEYS:
		f.set_value("s", k, get(k))
	f.save(PATH)

func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var is_full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if fullscreen != is_full:
		DisplayServer.window_set_mode(want)
	get_viewport().scaling_3d_scale = [0.7, 1.0, 1.0][quality]
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
