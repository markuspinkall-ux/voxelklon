extends Node
## Startpunkt: Menü zeigen, Spiel anlegen, Server ohne Grafik starten.

var game: Game
var hud: Hud
var menu: Menu
var updater: Updater

func _ready() -> void:
	Net.joined.connect(_begin)
	Net.lost.connect(func(why):
		_to_menu(why + " Sobald der Server wieder da ist, geht es automatisch weiter.")
		Net.enter())
	if Net.dedicated:
		# Halbe Schrittzahl genügt für die Gegner und schont kleine Server
		Engine.physics_ticks_per_second = 30
		Engine.max_fps = 30
		var err := Net.host(Net.port)
		if err != OK:
			printerr("UDP-Port %d lässt sich nicht öffnen: %s" % [Net.port, error_string(err)])
			get_tree().quit(1)
			return
		_begin()
		_bot()
		return
	if Net.args.has("startmenu"):   # nur eintragen oder entfernen, ohne zu spielen
		Cfg.menu_entry = Net.args["startmenu"] != "aus"
		Cfg.save()
		Startmenu.update(true)
		get_tree().quit()
		return
	updater = Updater.new()
	add_child(updater)
	if Net.args.has("update-jetzt"):
		updater.run_now()
		return
	if DisplayServer.get_name() != "headless" and not Net.preview_client:
		Startmenu.update()
	if Net.args.has("name"):
		Cfg.player_name = Net.args["name"]
	if not Net.preview_client:
		adopt()
	_to_menu("")
	if Net.args.has("solo"):
		play_solo()
	elif Net.args.has("join"):
		Net.enter()
	_bot()

## Automatische Prüfungen aus tests/
func _bot() -> void:
	if Net.args.has("bot") and ResourceLoader.exists(Net.args["bot"]):
		add_child(load(Net.args["bot"]).new())

func _process(_dt: float) -> void:
	if not Net.dedicated:
		var on := game != null and hud != null and game.ready_to_play
		Sfx.accompany(on, on and (Weather.kind(game.world, game.clock) == Weather.STORM or not game.battle.raiders.is_empty() or not game.zones.beasts.is_empty()))

func play_solo(fresh := false) -> void:
	Net.solo()
	if fresh and FileAccess.file_exists(Game.solo_save_path()):   # der alte Stand wird nie gelöscht
		DirAccess.rename_absolute(Game.solo_save_path(), Game.solo_save_path().trim_suffix(".dat") + "_%s.dat" % Time.get_datetime_string_from_system().replace(":", "-"))
	_begin()

## Bis 0.5.0 konnte man selbst hosten. Wer nur so gespielt hat, spielt seine Welt allein weiter, die alte Datei bleibt liegen.
static func adopt() -> void:
	if FileAccess.file_exists("user://insel_server.dat") and not FileAccess.file_exists("user://insel_allein.dat"):
		DirAccess.copy_absolute("user://insel_server.dat", "user://insel_allein.dat")

func _begin() -> void:
	if menu:
		menu.queue_free()
		menu = null
	game = Game.new()
	game.name = "Game"
	add_child(game)
	if game.visual:
		game.ended.connect(func(why): leave(why))
		hud = Hud.new()
		hud.game = game
		hud.main = self
		add_child(hud)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Sfx.music(false)
		Sfx.surf(true)

func leave(why := "") -> void:
	Net.leave()
	_to_menu(why)

func _to_menu(why: String) -> void:
	for n in [game, hud, menu]:
		if n:
			n.queue_free()
			if n == game:
				remove_child(n)
	game = null
	hud = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu = Menu.new()
	menu.main = self
	menu.notice = why
	add_child(menu)
	Sfx.surf(false)
	Sfx.muffle(false)
	Sfx.music(true)
	Net.seek()
