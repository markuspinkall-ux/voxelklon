extends Node
## Verbindung über UDP. Normalfall: eigener Server ohne Grafik ("--server"),
## die Spieler treten per Adresse bei. Zum Ausprobieren kann auch ein Spieler hosten.

const PORT := 24680

signal joined
signal failed(reason: String)
signal lost(reason: String)

var version: String = ProjectSettings.get_setting("application/config/version")
var args := {}
var settings := {"prep": 1800.0, "pause": 180.0, "waves": 5}
var server_name := "Destroy All"
var password := ""  # vom Server verlangt oder vom Client mitgeschickt
var status_file := ""
var max_players := 8
var dedicated := false
var port := PORT
var online := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=", true, 1)
		args[p[0]] = p[1] if p.size() > 1 else ""
	dedicated = args.has("server") or OS.has_feature("dedicated_server")
	if args.has("config"):
		_load_config(args["config"])
	for k in settings:
		if args.has(k):
			settings[k] = maxf(1.0, float(args[k]))
	port = int(args.get("port", port))
	password = args.get("password", password)
	status_file = args.get("status-file", status_file)
	multiplayer.connected_to_server.connect(func(): joined.emit())
	multiplayer.connection_failed.connect(func(): _close(); failed.emit("Keine Verbindung. Stimmen Adresse und Port, und läuft das Spiel beim Host?"))
	multiplayer.server_disconnected.connect(func(): _close(); lost.emit("Der Host hat das Spiel beendet oder die Verbindung ist abgebrochen."))

## Serverdatei im Format von server/server.cfg.
func _load_config(path: String) -> void:
	var f := ConfigFile.new()
	var err := f.load(path)
	if err != OK:
		printerr("Konfiguration %s nicht lesbar: %s" % [path, error_string(err)])
		get_tree().quit(2)
		return
	port = int(f.get_value("server", "port", port))
	server_name = str(f.get_value("server", "name", server_name))
	password = str(f.get_value("server", "password", password))
	max_players = clampi(int(f.get_value("server", "max_players", max_players)), 1, 32)
	status_file = str(f.get_value("server", "status_file", status_file))
	settings["prep"] = maxf(1.0, float(f.get_value("match", "prep_minutes", 30)) * 60.0)
	settings["pause"] = maxf(1.0, float(f.get_value("match", "pause_minutes", 3)) * 60.0)
	settings["waves"] = maxi(1, int(f.get_value("match", "waves", 5)))

func solo() -> void:
	_close()

func host(p: int) -> Error:
	_close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p, max_players if dedicated else max_players - 1)
	if err != OK:
		return err
	port = p
	multiplayer.multiplayer_peer = peer
	online = true
	return OK

## "adresse", "adresse:port" oder "[ipv6]:port"
func parse_address(text: String) -> Array:
	var t := text.strip_edges()
	if t.begins_with("["):
		var e := t.find("]")
		var rest := t.substr(e + 1)
		return [t.substr(1, e - 1), int(rest.substr(1)) if rest.begins_with(":") else PORT]
	if t.count(":") == 1:
		var s := t.split(":")
		return [s[0], int(s[1])]
	return [t, PORT]

func join(text: String) -> Error:
	_close()
	var a := parse_address(text)
	if a[0] == "" or a[1] < 1 or a[1] > 65535:
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(a[0], a[1])
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	online = true
	return OK

func leave() -> void:
	_close()

func _close() -> void:
	if online and multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false

func _exit_tree() -> void:
	_close()

func lan_addresses() -> Array:
	var out := []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out
