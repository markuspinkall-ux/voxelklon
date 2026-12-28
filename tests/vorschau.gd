extends Node
## Vorschaubilder für Konten, Charaktere, Forum und Verwaltung. Reiner Entwurf: Die Knöpfe tun nichts, es wird nichts
## gespeichert und nichts gesendet. Echt sind Startmenü, Figuren, Hüte, Hautton und die Spielwelt.
## Menüs:     xvfb-run godot --path . --resolution 1920x1080 --rendering-method gl_compatibility --fixed-fps 60 -- --bot=res://tests/vorschau.gd --out=/tmp/vorschau
## Im Spiel:  dasselbe mit --solo --frisch --seed=7 --view=name,forum,melden

const LOOKS := [
	{"model": "pirate", "tone": 2, "hat": "hat_tricorn", "vest": 1},
	{"model": "pirate_b", "tone": 1, "hat": "hat_captain"},
	{"model": "pirate", "tone": 6, "hat": "hat_captain", "vest": 2},
	{"model": "pirate_b", "tone": 5, "hat": "hat_tricorn"}]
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
	for v in Net.args.get("view", "registrieren,einloggen,angemeldet,charakter,verwaltung").split(","):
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
	menu.name_edit.get_parent().visible = false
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

func _wrap(v: Control, text: String, size := 15, c := Style.MUTED) -> Label:
	var l := Style.label(text, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return l

func v_registrieren() -> void:
	_left(["einloggen", "registrieren", "solospiel", "beenden", ["einstellungen", "lizenzen"]])
	var v := _panel(520, "registrieren")
	_field(v, "E-Mail", "anna@beispiel.de", false, "Sieht niemand außer dir. Nur für die Anmeldung und ein vergessenes Passwort.")
	_field(v, "Benutzername", "Anna", false, "Frei. So heißt du im Forum.")
	_field(v, "Passwort (mindestens 8 Zeichen)", "zwoelfzeichen", true)
	_field(v, "Passwort wiederholen", "zwoelfzeichen", true)
	v.add_child(Style.button("Konto anlegen", Callable(), true))
	_wrap(v, "Du bekommst eine E-Mail mit einem Code zur Bestätigung.", 14).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func v_einloggen() -> void:
	_left(["einloggen", "registrieren", "solospiel", "beenden", ["einstellungen", "lizenzen"]])
	var v := _panel(520, "einloggen")
	_field(v, "E-Mail oder Benutzername", "Anna")
	_field(v, "Passwort", "zwoelfzeichen", true)
	v.add_child(Style.button("Einloggen", Callable(), true))
	_wrap(v, "Du bleibst auf diesem Rechner angemeldet, bis du dich abmeldest.", 15, Style.INK)
	v.add_child(Style.button("Passwort vergessen", Callable()))
	v.add_child(Style.button("Noch kein Konto? Registrieren", Callable()))

func v_angemeldet() -> void:
	var card := PanelContainer.new()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	h.add_child(_stage(LOOKS[0], Vector2(84, 84), true))
	var t := VBoxContainer.new()
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_child(Style.label("Käpt'n Markus", 21, Style.GLOW))
	t.add_child(Style.label("Angemeldet als Markus, Admin", 14, Style.MUTED))
	h.add_child(t)
	_left(["beitreten", "solospiel", "charakter", ["forum", "verwaltung"], ["einstellungen", "lizenzen"], ["abmelden", "beenden"]], [card])

# --- Charakter --------------------------------------------------------------------------

## Figur auf einem Holzpodest, durchsichtiger Hintergrund. face zeigt nur den Kopf
func _stage(look: Dictionary, size: Vector2, face := false, turn := 180.0) -> Control:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.custom_minimum_size = size
	var view := SubViewport.new()
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	box.add_child(view)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.8, 0.8, 0.95)
	we.environment.ambient_light_energy = 0.6
	view.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1, 0.9, 0.78)
	sun.light_energy = 1.0
	sun.rotation_degrees = Vector3(-35, 35, 0)
	sun.shadow_enabled = not face
	view.add_child(sun)
	var f := Figure.build(look)
	f.rotation_degrees.y = turn
	view.add_child(f)
	var cam := Camera3D.new()
	view.add_child(cam)
	if face:
		cam.fov = 20
		var head: Vector3 = f.basis * Figure.MODELS[look.model].head
		cam.position = head + Vector3(-0.35, 0.0, 1.7)
		cam.look_at_from_position(cam.position, head - Vector3(0, 0.02, 0))
	else:
		cam.fov = 32
		cam.look_at_from_position(Vector3(0, 1.45, 5.3), Vector3(0, 1.02, 0))
		var base := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.95
		c.bottom_radius = 1.0
		c.height = 0.16
		c.radial_segments = 48
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://textures/ship_deck.jpg")
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.6
		c.material = m
		base.mesh = c
		base.position.y = -0.08
		view.add_child(base)
	return box

func _swatches(v: Control, list: Array, chosen: int, first: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	for i in list.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(44, 44)
		var s := Style.box(list[i] if i > 0 else Style.SEA, 22, 4)
		s.border_color = Style.GLOW if i == chosen else Color(Style.ACCENT, 0.35)
		s.set_border_width_all(4 if i == chosen else 1)
		b.add_theme_stylebox_override("normal", s)
		if i == 0:
			b.text = first
			b.add_theme_font_size_override("font_size", 12)
		h.add_child(b)

## Kacheln mit echten kleinen Ansichten
func _tiles(v: Control, looks: Array, names: Array, chosen: int, size: Vector2, face: bool) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	for i in looks.size():
		var p := PanelContainer.new()
		var s := Style.box(Color(0.1, 0.2, 0.26, 0.9), 8, 6)
		s.border_color = Style.GLOW if i == chosen else Color(Style.ACCENT, 0.3)
		s.set_border_width_all(3 if i == chosen else 1)
		p.add_theme_stylebox_override("panel", s)
		var b := VBoxContainer.new()
		b.add_theme_constant_override("separation", 2)
		p.add_child(b)
		if looks[i].is_empty():
			var q := Style.label("?", 40, Style.MUTED)
			q.custom_minimum_size = size
			q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			b.add_child(q)
		else:
			b.add_child(_stage(looks[i], size, face))
		var l := Style.label(names[i], 12, Style.GLOW if i == chosen else Style.INK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(l)
		h.add_child(p)

func v_charakter() -> void:
	_left([])
	ui.get_child(0).visible = false
	menu.skull.get_parent().get_parent().visible = false
	for c in menu.get_child(0).get_children():   # Logo macht der Figur Platz
		if c is TextureRect and c.texture.resource_path.ends_with("logo.png"):
			c.visible = false
	var look: Dictionary = LOOKS[0]
	var big := _stage(look, Vector2.ZERO)
	big.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	big.offset_left = 10
	big.offset_right = 610
	big.offset_top = 70
	big.offset_bottom = -50
	ui.add_child(big)
	var tag := Style.label("Käpt'n Markus", 28)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.position = Vector2(10, 32)
	tag.custom_minimum_size.x = 600
	ui.add_child(tag)
	var turn := Style.label("Mit der Maus ziehen, um die Figur zu drehen", 14, Style.INK)
	turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn.position = Vector2(10, 680)
	turn.custom_minimum_size.x = 600
	ui.add_child(turn)
	var v := _panel(600, "", true)
	v.get_parent().offset_left = -20
	v.get_parent().offset_right = 610
	v.add_theme_constant_override("separation", 7)
	v.get_parent().offset_top = 14
	v.get_parent().offset_bottom = -14
	_field(v, "Name deines Charakters, steht im Spiel über dir", "Käpt'n Markus")
	v.add_child(Style.label("Figur", 14, Style.MUTED))
	var with := func(d: Dictionary) -> Dictionary:
		var l := look.duplicate()
		l.merge(d, true)
		return l
	_tiles(v, [with.call({}), with.call({"model": "pirate_b"}), {}, {}], ["Seebär", "Schwertkämpfer", "kommt später", "kommt später"], 0, Vector2(120, 92), true)
	v.add_child(Style.label("Hautton", 14, Style.MUTED))
	_swatches(v, Figure.TONES, look.tone, "wie\nModell")
	v.add_child(Style.label("Hut", 14, Style.MUTED))
	var hats: Array = Figure.HATS.keys()
	_tiles(v, hats.map(func(k): return with.call({"hat": k})), Figure.HATS.values(), hats.find(look.hat), Vector2(120, 92), true)
	v.add_child(Style.label("Jacke oder Weste", 14, Style.MUTED))
	_swatches(v, Figure.VESTS, look.vest, "keine")
	v.add_child(Style.button("Speichern", Callable(), true))

# --- Verwaltung -------------------------------------------------------------------------

func _cell(h: Control, text: String, wide: float, c := Style.INK, size := 16) -> void:
	var l := Style.label(text, size, c)
	l.custom_minimum_size.x = wide
	l.clip_text = true
	h.add_child(l)

func v_verwaltung() -> void:
	menu.skull.get_parent().get_parent().visible = true
	_left(["beitreten", "solospiel", "charakter", ["forum", "verwaltung"], ["abmelden", "beenden"]])
	var v := _panel(800, "verwaltung", true)
	v.get_parent().offset_left = -215
	v.get_parent().offset_right = 615
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	var find := LineEdit.new()
	find.placeholder_text = "Spieler suchen"
	find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(find)
	for t in ["Alle", "Moderatoren", "Gesperrt", "Protokoll"]:
		top.add_child(Style.button(t, Callable(), t == "Alle"))
	for e in [["Markus", "Käpt'n Markus", "Admin", "gerade im Spiel"], ["Anna", "Rote Anna", "Moderator", "gerade im Spiel"],
			["Ben", "Einauge Ben", "Spieler", "vor 2 Stunden"], ["Clara", "Clara Klippe", "Spieler", "gestern"],
			["Stinkstiefel", "Der Plünderer", "Gesperrt", "bis 4. Januar, Grund: Beleidigung"]]:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Style.box(Color(0.1, 0.2, 0.26, 0.75), 8, 9))
		v.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		p.add_child(h)
		var who := VBoxContainer.new()
		who.add_theme_constant_override("separation", 0)
		who.custom_minimum_size.x = 285
		h.add_child(who)
		_cell(who, "%s  (%s)" % [e[0], e[1]], 285, Style.INK, 17)
		_cell(who, e[3], 285, Style.MUTED, 13)
		var c: Color = {"Admin": Style.GLOW, "Moderator": Style.ACCENT, "Gesperrt": Color(1, 0.5, 0.4)}.get(e[2], Style.MUTED)
		_cell(h, e[2], 100, c)
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(gap)
		for t in {"Admin": [], "Moderator": ["Rang entziehen", "Sperren"], "Spieler": ["Zum Moderator", "Sperren"], "Gesperrt": ["Entsperren"]}[e[2]]:
			var b := Style.button(t, Callable(), t == "Entsperren")
			b.custom_minimum_size.y = 40
			h.add_child(b)
	_wrap(v, "Eine Sperre gilt für das Konto, im Spiel und im Forum. Jede Änderung steht mit Name und Zeit im Protokoll.", 14)

# --- Im Spiel -----------------------------------------------------------------------------

var g: Game

func _world() -> void:
	if g:
		return
	g = get_node("/root/Main").game
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _shore(turn: float, inland: float) -> Vector3:
	var a := Vector2(g.camp.x, g.camp.z).angle() + turn
	var d := Vector2.from_angle(a) * (g.terrain.shore(a) - inland)
	return g.terrain.at(d.x, d.y)

func v_name() -> void:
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
		g.roster[i + 2] = {"name": names[i], "skin": 0, "crew": g.crew_of(1)}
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
		p.model.queue_free()
		p.model = Figure.build(LOOKS[[1, 2, 3][i]])
		p.walk_mats = []
		p.add_child(p.model)
		p.set_label(names[i], "Schwarze Möwen" if i == 2 else "")
	var me: Player = g.players[1]
	me.position = g.terrain.at(eye.x, eye.z) + Vector3.UP * 0.1
	var to := at + Vector3.UP * 1.5 - (me.position + Vector3.UP * Player.EYE)
	me.rotation.y = atan2(-to.x, -to.z)
	me.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	for i in 40:
		await get_tree().physics_frame

func _board() -> VBoxContainer:
	_world()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if ui:
		ui.queue_free()
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	ui = Control.new()
	ui.theme = Style.theme()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(ui)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Color(Style.PANEL, 0.95), 10, 22))
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 130
	p.offset_right = -130
	p.offset_top = 66
	p.offset_bottom = -30
	ui.add_child(p)
	var pic := TextureRect.new()
	pic.texture = load("res://ui/schild_forum.png")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pic.offset_left = -180
	pic.offset_right = 180
	pic.offset_top = 6
	pic.offset_bottom = 106
	ui.add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	v.add_child(gap)
	return v

func v_forum() -> void:
	var v := _board()
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	for t in ["Fehler melden", "Verbesserungen", "Ankündigungen"]:
		top.add_child(Style.button(t, Callable(), t == "Fehler melden"))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	top.add_child(Style.button("Neuer Beitrag", Callable()))
	for e in [["Speer lässt sich nicht aufheben", "Rote Anna, heute 13:40", "In Arbeit", 4], ["Am Ende des Stollens sieht man durch die Insel", "Käpt'n Markus, heute 14:02", "Behoben", 2],
			["Krokodil steckt im Felsen fest", "Einauge Ben, gestern", "Neu", 0], ["Boot fährt rückwärts zu schnell", "Clara Klippe, gestern", "Neu", 1], ["Regen ist unter Deck zu hören", "Rote Anna, 26. Dezember", "Geplant", 6]]:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Style.box(Color(0.23, 0.155, 0.09, 0.9), 8, 11))
		v.add_child(p)
		var h := HBoxContainer.new()
		p.add_child(h)
		var t := VBoxContainer.new()
		t.add_theme_constant_override("separation", 0)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_child(Style.label(e[0], 18))
		t.add_child(Style.label(e[1], 13, Style.MUTED))
		h.add_child(t)
		_cell(h, "1 Antwort" if e[3] == 1 else "%d Antworten" % e[3], 130, Style.MUTED, 15)
		_cell(h, e[2], 90, {"Behoben": Color(0.55, 0.9, 0.5), "In Arbeit": Style.GLOW, "Geplant": Style.ACCENT}.get(e[2], Style.INK))
	var foot := Style.label("Angemeldet als Markus. Esc schließt das Forum.", 14, Style.MUTED)
	v.add_child(foot)

func v_melden() -> void:
	var v := _board()
	v.add_child(Style.label("Fehler melden", 24, Style.GLOW))
	var add := func(title: String, text: String, tall: float) -> void:
		v.add_child(Style.label(title, 14, Style.MUTED))
		var e := TextEdit.new()
		e.text = text
		e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		e.custom_minimum_size.y = tall
		e.add_theme_stylebox_override("normal", Style.box(Color(0.06, 0.04, 0.025)))
		e.add_theme_color_override("font_color", Style.INK)
		v.add_child(e)
	add.call("Worum geht es?", "Krokodil steckt im Felsen fest", 46)
	add.call("Was ist passiert, und was hättest du erwartet?", "Das Krokodil kam vom Strand auf mich zu und blieb in dem großen Felsen stecken. Es hat sich nicht mehr bewegt, konnte mich aber noch beißen.", 130)
	for t in ["Bild vom Spiel anhängen", "Spielversion, Betriebssystem und Ort auf der Karte mitschicken"]:
		var c := CheckBox.new()
		c.text = t
		c.button_pressed = true
		v.add_child(c)
	_wrap(v, "Deine E-Mail-Adresse wird nie im Forum angezeigt.", 14)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	h.add_child(Style.button("Absenden", Callable(), true))
	h.add_child(Style.button("Zurück", Callable()))
