extends Node
## Verbindung über UDP. Im Menü verbindet sich das Spiel von selbst mit dem Server aus ui/server.txt
## und versucht es weiter, bis er antwortet. Der Server ist dasselbe Programm ohne Grafik ("--server").

const PORT := 24680

signal joined
signal lost(reason: String)
signal no_account    # der Server verlangt ein Konto

var version: String = ProjectSettings.get_setting("application/config/version")
var args := {}
var server_name := "Hijacked Ship"
var password := ""  # vom Server verlangt oder vom Client mitgeschickt
var status_file := ""
var forum := ""     # Server: anderes Forum als in ui/forum.txt, „aus“ für keines
var max_players := 24  # über alle Bündnisse
var dedicated := false
var preview_server := false
var preview_client := false
var port := PORT
var online := false

# Verbindung im Menü
const RETRY := 5.0
const PATIENCE := 6.0
enum {OFF, SEARCH, ON, WAIT}
var link := OFF
var seeking := false
var wanted := false      # ins Spiel, sobald der Server antwortet
var info := {}           # was der Server über sich sagt
var asked := {}          # Server: wer aus dem Menü zuschaut, Zeit der letzten Nachfrage
var link_t := 0.0
var tries := 0
var lookup := -1
var target: Array = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=", true, 1)
		args[p[0]] = p[1] if p.size() > 1 else ""
	dedicated = args.has("server") or OS.has_feature("dedicated_server")
	preview_server = dedicated and args.has("preview-server")
	preview_client = not dedicated and args.has("preview-client")
	if args.has("config"):
		_load_config(args["config"])
	port = int(args.get("port", port))
	password = args.get("password", password)
	status_file = args.get("status-file", status_file)
	if args.has("password"):
		Cfg.server_password = password
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_miss)
	multiplayer.server_disconnected.connect(func():
		if seeking:
			_miss()
		else:
			_close()
			lost.emit("Die Verbindung zum Server ist abgebrochen."))

## Serverdatei data/server.cfg. Einen Abschnitt [match] aus der Zeit von „Destroy All“ darf sie behalten, er zählt nicht mehr.
func _load_config(path: String) -> void:
	var f := ConfigFile.new()
	var err := f.load(path)
	if err != OK:
		printerr("Konfiguration %s nicht lesbar: %s" % [path, error_string(err)])
		get_tree().quit(2)
		return
	port = int(f.get_value("server", "port", port))
	server_name = str(f.get_value("server", "name", server_name))
	if server_name == "Destroy All":
		server_name = "Hijacked Ship"
	password = str(f.get_value("server", "password", password))
	# Ältere Vorlagen trugen hier die Größe des einzigen Bündnisses ein
	if not f.has_section("match") and not "Ein Bündnis hat höchstens" in FileAccess.get_file_as_string(path):
		max_players = clampi(int(f.get_value("server", "max_players", max_players)), 1, 48)
	status_file = str(f.get_value("server", "status_file", status_file))
	forum = str(f.get_value("server", "forum", forum))

func solo() -> void:
	seeking = false
	_close()

func host(p: int) -> Error:
	seeking = false
	_close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p, max_players + 24)   # auch wer noch im Menü ist, hält eine Verbindung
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

func server_address() -> String:
	if args.has("join"):
		return args["join"]
	if args.has("adresse"):   # nur für Tests: anderer Server, ohne gleich beizutreten
		return args["adresse"]
	for l in FileAccess.get_file_as_string("res://ui/server.txt").split("\n"):
		if l.strip_edges() != "" and not l.begins_with("#"):
			if preview_client:
				var target_ := parse_address(l.strip_edges())
				return "[%s]:%d" % [target_[0], int(target_[1]) + 1] if ":" in target_[0] else "%s:%d" % [target_[0], int(target_[1]) + 1]
			return l.strip_edges()
	return ""

## Im Menü: Server suchen und verbunden bleiben.
func seek() -> void:
	seeking = true
	info = {}
	tries = 0
	_search()

func _process(dt: float) -> void:
	if not seeking:
		return
	link_t -= dt
	match link:
		SEARCH:
			if lookup >= 0 and IP.get_resolve_item_status(lookup) != IP.RESOLVER_STATUS_WAITING:
				var ip := IP.get_resolve_item_address(lookup)
				IP.erase_resolve_item(lookup)
				lookup = -1
				_dial(ip)
			elif link_t <= 0.0:
				_miss()
		WAIT:
			if link_t <= 0.0:
				_search()
		ON:
			if link_t <= 0.0:
				link_t = 3.0
				ask.rpc_id(1)

func _search() -> void:
	_close()
	link = SEARCH
	link_t = PATIENCE
	target = parse_address(server_address())
	if target[0] == "" or target[1] < 1 or target[1] > 65535:
		_miss()
	elif target[0].is_valid_ip_address():
		_dial(target[0])
	else:
		# Jedes Mal neu auflösen, die IP eines Heimanschlusses wechselt. Abwechselnd IPv4 und IPv6
		IP.clear_cache(target[0])
		lookup = IP.resolve_hostname_queue_item(target[0], IP.TYPE_IPV4 if tries % 2 == 0 else IP.TYPE_IPV6)
		if lookup == IP.RESOLVER_INVALID_ID:
			_miss()

func _dial(ip: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	if ip == "" or peer.create_client(ip, target[1]) != OK:
		_miss()
		return
	multiplayer.multiplayer_peer = peer
	online = true

func _miss() -> void:
	_close()
	info = {}
	tries += 1
	link = WAIT
	# Nach dem ersten Fehlschlag gleich über den anderen Weg (IPv6) versuchen
	link_t = 0.2 if tries == 1 else RETRY

## Bricht die Gegenseite weg, soll es bald auffallen. ENet verdoppelt die Wartezeit nach jedem Versuch, mit den üblichen
## Werten dauerte es bis zu einer Minute: So lange stand jemand nach einem Absturz herum und hielt Updates auf
func impatient(id: int) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.get_peer(id):
		enet.get_peer(id).set_timeout(4, 10000, 20000)

func _connected() -> void:
	impatient(1)
	link = ON
	link_t = 3.0
	tries = 0
	ask.rpc_id(1)

@rpc("any_peer", "reliable")
func ask() -> void:
	var game: Game = get_node("/root/Main").game
	if game == null or not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	asked[id] = Time.get_ticks_msec()
	tell.rpc_id(id, game.about())

@rpc("authority", "reliable")
func tell(d: Dictionary) -> void:
	if not seeking:
		return
	info = d
	if wanted:
		enter()

func fits() -> bool:
	return info.get("version", "") == version

## Mitspielen: sofort, wenn der Server da ist, sonst sobald er antwortet.
func enter() -> void:
	wanted = true
	if link != ON or info.is_empty():
		return
	wanted = false
	if fits() and info.get("account", false) and not Account.on():
		no_account.emit()
	elif fits():
		seeking = false
		password = Cfg.server_password
		joined.emit()

func leave() -> void:
	wanted = false
	_close()

func _close() -> void:
	if lookup >= 0:
		IP.erase_resolve_item(lookup)
		lookup = -1
	link = OFF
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
