extends Node
## Persönliche Einstellungen, liegen in user://settings.cfg.

var player_name := "Spieler"
var sensitivity := 1.0
var volume := 0.8        # Geräusche und Meer
var music := 0.6         # Musik im Menü
var game_music := 0.5    # leise Musik im Spiel, 0 schaltet sie aus
var fullscreen := false
var fov := 78.0
var server_password := ""
var quality := 1  # 0 niedrig, 1 mittel, 2 hoch
var menu_entry := true  # Eintrag im Startmenü
var menu_exe := ""      # Windows: worauf der Eintrag zeigt
var pid := ""           # zufällige Kennung, daran erkennt der Server seine Spieler wieder
var look := {}          # Aussehen der eigenen Figur, siehe Figure. Leer: der Server vergibt eines
var account := 0         # Nummer des Kontos, zu dem Name und Aussehen gehören
const PATH := "user://settings.cfg"
const OLD := "../Destroy All/settings.cfg"   # Einstellungen des Vorgängers übernehmen
const KEYS := ["player_name", "sensitivity", "volume", "music", "game_music", "fullscreen", "fov", "server_password", "quality", "menu_entry", "menu_exe", "pid", "look", "account"]

func _ready() -> void:
	var f := ConfigFile.new()
	var old := OS.get_user_data_dir().path_join(OLD).simplify_path()
	var fresh := f.load(PATH) != OK
	if not fresh or f.load(old) == OK:
		for k in KEYS:
			var v = f.get_value("s", k, get(k))
			if typeof(v) == typeof(get(k)):
				set(k, v)
	if fresh:
		menu_exe = ""
	if pid == "":
		pid = Crypto.new().generate_random_bytes(12).hex_encode()
		save()
	for b in ["Musik", "Ton", "Spielmusik"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	apply()

func save() -> void:
	var f := ConfigFile.new()
	for k in KEYS:
		f.set_value("s", k, get(k))
	f.save(PATH)

func apply() -> void:
	for e in [["Musik", music], ["Ton", volume], ["Spielmusik", game_music]]:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(e[0]), linear_to_db(maxf(e[1], 0.0001)))
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var is_full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if fullscreen != is_full:
		DisplayServer.window_set_mode(want)
	get_viewport().scaling_3d_scale = [0.7, 1.0, 1.0][quality]
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
