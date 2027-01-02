extends Node
## Startpunkt: Menü zeigen, Spiel anlegen, Server ohne Grafik starten.

var game: Game
var hud: Hud
var menu: Menu
var updater: Updater
var entering := false
var loading_view: TitleLoading
var entry_started := 0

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
	if DisplayServer.get_name() != "headless":
		Startmenu.update()
	if Net.args.has("name"):
		Cfg.player_name = Net.args["name"]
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
	if entering and loading_view and game:
		_entry_tick()
	if not Net.dedicated:
		var on := game != null and hud != null and game.ready_to_play
		Sfx.accompany(on, on and (Weather.kind(game.world, game.clock) == Weather.STORM or not game.battle.raiders.is_empty() or not game.zones.beasts.is_empty()))

func play_solo(fresh := false) -> void:
	Net.solo()
	if fresh and FileAccess.file_exists("user://insel_allein.dat"):   # der alte Stand wird nie gelöscht
		DirAccess.rename_absolute("user://insel_allein.dat", "user://insel_allein_%s.dat" % Time.get_datetime_string_from_system().replace(":", "-"))
	_begin()

## Bis 0.5.0 konnte man selbst hosten. Wer nur so gespielt hat, spielt seine Welt allein weiter, die alte Datei bleibt liegen.
static func adopt() -> void:
	if FileAccess.file_exists("user://insel_server.dat") and not FileAccess.file_exists("user://insel_allein.dat"):
		DirAccess.copy_absolute("user://insel_server.dat", "user://insel_allein.dat")

func _begin() -> void:
	if entering or game:
		return
	# Dedicated and existing headless gameplay tests have no title loading UI.
	var show := menu != null and (DisplayServer.get_name() != "headless" or Net.args.has("test-loading"))
	if show:
		entering = true
		entry_started = Time.get_ticks_msec()
		var old_menu := menu
		loading_view = menu.show_loading()
		loading_view.advance(0.1, "Spiel wird vorbereitet …")
		# Give the title screen a rendered frame before the expensive world construction.
		await get_tree().process_frame
		await get_tree().process_frame
		if not entering or menu != old_menu:
			return
	elif menu:
		menu.queue_free()
		menu = null
	game = Game.new()
	game.name = "Game"
	game.entry_pending = show
	add_child(game)
	if game.visual:
		game.ended.connect(func(why): leave(why))
		hud = Hud.new()
		hud.game = game
		hud.main = self
		add_child(hud)
		if show:
			hud.hide()
			hud.set_process_input(false)
		else:
			_finish_entry()

func _entry_tick() -> void:
	if Time.get_ticks_msec() - entry_started > 90000 and loading_view.target < 1.0:
		leave("Die Spielwelt konnte nicht vollständig geladen werden. Bitte versuche es erneut.")
		return
	if game.terrain == null:
		loading_view.advance(0.30, "Warte auf die Spielwelt …")
		return
	loading_view.advance(0.65, "Spielwelt geladen …")
	if not game.entry_synced or not game.players.has(game.me):
		loading_view.advance(0.70, "Charakter und Inventar werden geladen …")
		return
	loading_view.advance(0.85, "Umgebung wird vorbereitet …")
	var p: Player = game.players[game.me]
	var here := game.isle_of(p.position)
	# Near an island, wait for its actual terrain/collisions, not just the snapshot.
	if here.from_mid(p.position) < Isles.WAKE and here.state != Terrain.AWAKE:
		return
	loading_view.advance(1.0, "Bereit")
	if loading_view.finished():
		_finish_entry()

func _finish_entry() -> void:
	if game.entry_pending:
		game.entry_pending = false
		game.ready_to_play = true
	entering = false
	loading_view = null
	if menu:
		menu.queue_free()
		menu = null
	hud.show()
	hud.set_process_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.music(false)
	Sfx.surf(true)

func leave(why := "") -> void:
	Net.leave()
	_to_menu(why)

func _to_menu(why: String) -> void:
	entering = false
	loading_view = null
	for n in [hud, menu, game]:
		if n:
			remove_child(n)
			n.queue_free()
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
