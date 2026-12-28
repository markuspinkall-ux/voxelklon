extends Node
## Vorschaubilder für Konten, Charaktere, Forum und Verwaltung aus dem echten Spiel. Entwürfe sind nur noch die Schilder in _left.
## Menüs:     xvfb-run godot --path . --resolution 1920x1080 --rendering-method gl_compatibility --fixed-fps 60 -- --bot=res://tests/vorschau.gd --out=/tmp/vorschau
## Im Spiel:  dasselbe mit --solo --frisch --seed=7 --view=name,pause,forum,melden,thema

const LOOKS := [
	{"model": "pirate", "tone": 2, "hat": "hat_tricorn", "vest": 1},
	{"model": "captain", "tone": 5, "hat": "hat_captain"},
	{"model": "pirate", "tone": 6, "hat": "hat_captain", "vest": 2},
	{"model": "captain", "tone": 0, "hat": "own"}]
var out: String
var ui: Control            # alles, was zum Entwurf gehört
var menu: Menu

func _ready() -> void:
	out = Net.args.get("out", "/tmp/vorschau")
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(0.3).timeout
	menu = get_node("/root/Main").menu
	# Zeichnen nur kurz vor jedem Bild, wie in bilder.gd. Braucht --fixed-fps 60 und entfällt bei GPU-Partikeln
	RenderingServer.render_loop_enabled = false
	for v in Net.args.get("view", "registrieren,einloggen,angemeldet,charakter").split(","):
		await call("v_" + v)
		RenderingServer.render_loop_enabled = true
		for i in 5:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, v], 0.92)
		RenderingServer.render_loop_enabled = false
		print("Bild ", v)
	get_tree().quit()

# --- Startmenü ------------------------------------------------------------------------

## Leert die linke Spalte des echten Startmenüs und füllt sie mit den neuen Schildern
func _left(signs: Array, above := []) -> void:
	menu.who.get_parent().visible = false
	menu.set_process(false)
	menu.skull.rotation = Vector3(0, -0.12, 0)
	if ui:
		ui.queue_free()
	ui = Control.new()
	ui.theme = Style.menu_theme()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(ui)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = 36
	v.offset_right = Menu.SIDE
	v.offset_top = 16
	v.offset_bottom = -12
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	ui.add_child(v)
	for c in above:
		v.add_child(c)
	for s in signs:
		if s is Array:
			var h := HBoxContainer.new()
			h.alignment = BoxContainer.ALIGNMENT_CENTER
			h.add_theme_constant_override("separation", 8)
			v.add_child(h)
			for e in s:
				menu._sign(h, e, Callable(), Vector2(178, 50))
		else:
			menu._sign(v, s, Callable())
	menu._line(v, "Version %s" % Net.version, 13, Style.MUTED)

func _panel(width: float, sign_ := "", tall := false) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Color(Style.SEA, 0.93), 10, 26))
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.offset_left = 220 - width / 2
	p.offset_right = 220 + width / 2
	p.offset_top = 30
	p.offset_bottom = -30
	if not tall:
		p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		p.anchor_top = 0.5
		p.anchor_bottom = 0.5
		p.offset_top = 0
		p.offset_bottom = 0
		p.grow_vertical = Control.GROW_DIRECTION_BOTH
	ui.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	p.add_child(v)
	if sign_ != "":
		menu._sign(v, sign_, Callable(), Vector2(300, 84))
	return v

func _field(v: Control, title: String, value: String, secret := false, hint := "") -> void:
	var e := menu._field(v, title, value, 60)
	e.custom_minimum_size.y = 42
	e.secret = secret
	if hint != "":
		v.add_child(Style.label(hint, 13, Style.MUTED))

func v_registrieren() -> void:
	menu._open(menu.join_box)

func v_einloggen() -> void:
	menu._open(menu.enter_box)

func v_konto() -> void:
	menu._open(null)
	Cfg.look = LOOKS[0]
	Cfg.player_name = "Käpt'n Rotbart"
	Account.token = "-"
	Account.user = "Rotbart"
	Account.role = "admin"
	menu._account_changed()

func v_angemeldet() -> void:
	var card := PanelContainer.new()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	h.add_child(CharPanel.stage(LOOKS[0], Vector2(84, 84), true))
	var t := VBoxContainer.new()
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_child(Style.label("Käpt'n Rotbart", 21, Style.GLOW))
	t.add_child(Style.label("Angemeldet als Rotbart, Admin", 14, Style.MUTED))
	h.add_child(t)
	_left(["beitreten", "solospiel", "charakter", ["forum", "verwaltung"], ["einstellungen", "lizenzen"], ["abmelden", "beenden"]], [card])

# --- Charakter: die echte Seite ------------------------------------------------------------

func v_charakter() -> void:
	_page(LOOKS[0])

func v_kapitaen() -> void:
	_page(LOOKS[3])

func v_barbar() -> void:
	_page({"model": "barbarian", "tone": 0, "hat": "", "vest": 0})

func v_zwerg() -> void:
	_page({"model": "dwarf", "tone": 0, "hat": "", "vest": 0})

func _page(look: Dictionary) -> void:
	for c in menu.get_children():
		if c is CharPanel:
			c.queue_free()
	Cfg.look = look
	Cfg.player_name = "Käpt'n Rotbart"
	menu._character()
	menu.get_child(-1).tag.text = Cfg.player_name

# --- Verwaltung -------------------------------------------------------------------------

## Forum und Verwaltung sind echt und brauchen ein Test-Forum: --forum=http://127.0.0.1:8099 --name=… --passwort=…
func _board(b: Board) -> void:
	if not Account.on():
		print(await Account.login(Net.args.name, Net.args.passwort))
	if hud:
		hud.close_board()
		RenderingServer.render_loop_enabled = true   # das Forum macht zuerst ein Bild vom Spiel
		await hud._open_board(b)
		RenderingServer.render_loop_enabled = false
	else:
		for c in menu.get_children():
			if c is Board:
				c.closed.emit()
		menu._cover(b)
	await _calm()

func _calm() -> void:
	var t := Time.get_ticks_msec() + 1200   # echte Zeit, das Forum kennt --fixed-fps nicht
	while Time.get_ticks_msec() < t:
		await get_tree().process_frame

func v_menue() -> void:
	print(await Account.login(Net.args.name, Net.args.passwort))
	await _calm()

func v_verwaltung() -> void:
	await _board(StaffPanel.new())

func v_protokoll() -> void:
	var b := StaffPanel.new()
	b.filter = "protokoll"
	await _board(b)

func v_sperren() -> void:
	var b := StaffPanel.new()
	await _board(b)
	b.find_child("Sperren", true, false).pressed.emit()
	b.find_child("grund", true, false).text = "Beleidigung im Chat"
	await _calm()

# --- Im Spiel -----------------------------------------------------------------------------

var g: Game
var hud: Hud

func _world() -> void:
	if hud:
		return
	g = get_node("/root/Main").game
	hud = get_node("/root/Main").hud
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _shore(turn: float, inland: float) -> Vector3:
	var a := Vector2(g.camp.x, g.camp.z).angle() + turn
	var d := Vector2.from_angle(a) * (g.terrain.shore(a) - inland)
	return g.terrain.at(d.x, d.y)

func v_neue() -> void:
	v_name([{"model": "barbarian", "hat": ""}, {"model": "dwarf", "hat": ""}, {"model": "barbarian", "hat": "hat_captain", "tone": 6}])

func v_name(looks := LOOKS.slice(1)) -> void:
	_world()
	var at := _shore(0.35, 7.0)
	var sea := (_shore(0.35, 0.0) - at) * Vector3(1, 0, 1)
	sea = sea.normalized()
	var right := sea.cross(Vector3.UP)
	for t in g.things.values():
		if t.def.kind in ["node", "pickup", "deco", "chest"] and t.position.distance_to(at) < 5.0:
			g.cl_gone(t.id, false)
	var names := ["Rote Anna", "Einauge Ben", "Clara Klippe"]
	for i in 3:
		g.roster[i + 2] = {"name": names[i], "skin": 0, "look": Figure.clean(looks[i]), "crew": g.crew_of(1)}
	g.cl_roster(g.roster)
	var eye := at - sea * 3.5
	for i in 3:
		var p: Player = g.players[i + 2]
		var q: Vector3 = at + right * (i - 1) * 1.9 + sea * [0.2, 0.9, 0.0][i]
		q = g.terrain.at(q.x, q.z)
		p.position = q
		p.net_pos = q
		p.last = q
		var d: Vector3 = eye - q
		p.net_yaw = atan2(-d.x, -d.z)
		p.rotation.y = p.net_yaw
		p.set_label(names[i], "Schwarze Möwen" if i == 2 else "")
	var me: Player = g.players[1]
	me.position = g.terrain.at(eye.x, eye.z) + Vector3.UP * 0.1
	var to := at + Vector3.UP * 1.5 - (me.position + Vector3.UP * Player.EYE)
	me.rotation.y = atan2(-to.x, -to.z)
	me.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	for i in 40:
		await get_tree().physics_frame

func v_forum() -> void:
	_world()
	await _board(ForumPanel.new())

func v_thema() -> void:
	var b := ForumPanel.new()
	_world()
	await _board(b)
	b.show_topic(int(Net.args.get("thema", "2")), 1)
	await _calm()

func v_melden() -> void:
	var b := ForumPanel.new()
	_world()
	await _board(b)
	b.show_write()
	b.find_child("titel", true, false).text = "Krokodil steckt im Felsen fest"
	b.find_child("text", true, false).text = "Das Krokodil kam vom Strand auf mich zu und blieb in dem großen Felsen stecken. Es hat sich nicht mehr bewegt, konnte mich aber noch beißen."
	await _calm()
	if Net.args.has("senden"):
		b.find_child("senden", true, false).pressed.emit()
		await _calm()

func v_pause() -> void:
	_world()
	hud.close_board()
	hud._show_pause(true)
