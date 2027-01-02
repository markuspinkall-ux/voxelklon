class_name Menu
extends CanvasLayer

var main: Node
var notice := ""
var status: Label
var root: Control
var loading_view: TitleLoading
var who: PanelContainer      # eigene Figur und ihr Name
var pass_edit: LineEdit
var pass_box: VBoxContainer
var skull: Node3D
var skull_light: OmniLight3D
var play: TextureButton
var pop: PanelContainer      # Einstellungen oder Lizenzen, rechts neben den Schildern
var pop_box: VBoxContainer
var load_new: Button
var up_box: PanelContainer
var up_text: Label
var up_bar: ProgressBar
var up_btn: Button
var foot: Label
var enter_box: Control        # Einloggen und Registrieren
var join_box: Control
var guest_signs: HBoxContainer
var member_signs: HBoxContainer   # Forum, für Moderatoren auch die Verwaltung
var staff_sign: TextureButton
const SIDE := 400
const DOWNLOAD := "https://github.com/markuspinkall-ux/voxelklon/releases/tag/v"
const PATREON_URL := "https://www.patreon.com/cw/HijackedShip/membership"

func _ready() -> void:
	root = Control.new()
	root.theme = Style.menu_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bg := TextureRect.new()
	bg.name = "TitleBackground"
	bg.texture = load("res://ui/titel.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.self_modulate = Color(0.62, 0.6, 0.68)   # abgedunkelt, damit Totenkopf und Logo leuchten
	root.add_child(bg)
	root.add_child(_skull())
	var logo := TextureRect.new()
	logo.texture = load("res://ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	logo.offset_left = SIDE + 110
	logo.offset_right = -90
	logo.offset_top = 285
	logo.offset_bottom = -8
	root.add_child(logo)
	var sc := ScrollContainer.new()
	sc.name = "TitleOptions"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	sc.offset_left = 36
	sc.offset_right = SIDE
	sc.offset_top = 16
	sc.offset_bottom = -86
	root.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	sc.add_child(v)
	if notice != "":
		_line(v, notice, 16, Color(1, 0.7, 0.55))
	_update_box(v)
	who = PanelContainer.new()
	who.name = "PlayerSummary"
	who.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	v.add_child(who)
	_show_who()
	pass_box = VBoxContainer.new()
	v.add_child(pass_box)
	pass_edit = _field(pass_box, "Passwort des Servers", Cfg.server_password, 60)
	pass_edit.secret = true
	play = _sign(v, "beitreten", _play)
	load_new = _btn(v, "Neue Version laden", func(): OS.shell_open(DOWNLOAD + str(Net.info.get("version", ""))), true)
	status = _line(v, "", 15)
	status.custom_minimum_size.y = 36
	status.max_lines_visible = 3
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var old := Game.saved()
	_sign(v, "solospiel", func(): _save(); _own(); main.play_solo())
	if not old.is_empty():
		_line(v, "Tag %d" % (int(old.clock / Catalog.DAY) + 1), 15)
		var sure := [false]
		var ask: Label
		var again := _sign(v, "neue_insel", Callable())
		ask = _line(v, "Alte Insel wirklich verwerfen? Dann klick noch einmal.", 15, Color(1, 0.75, 0.4))
		ask.visible = false
		again.pressed.connect(func():
			if sure[0]:
				_save()
				_own()
				main.play_solo(true)
			else:
				sure[0] = true
				ask.visible = true)
	guest_signs = _pair(v)
	member_signs = _pair(v)
	_sign(member_signs, "forum", func(): _cover(ForumPanel.new()), Vector2(166, 50))
	staff_sign = _sign(member_signs, "verwaltung", func(): _cover(StaffPanel.new()), Vector2(166, 50))
	var pair := _pair(v)
	_sign(pair, "charakter", _character, Vector2(166, 50))
	_sign(pair, "beenden", func(): get_tree().quit(), Vector2(166, 50))
	_popup(root)
	var links := _pair(v)
	var set_box := _settings()
	set_box.name = "SettingsPage"
	var cred := Style.label(FileAccess.get_file_as_string("res://ui/lizenzen.txt"), 13, Style.MUTED)
	cred.name = "LicensesPage"
	cred.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	enter_box = _login()
	join_box = _register()
	for e in [["einloggen", enter_box, guest_signs], ["registrieren", join_box, guest_signs], ["einstellungen", set_box, links], ["lizenzen", cred, links]]:
		e[1].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		e[1].visible = false
		pop_box.add_child(e[1])
		_sign(e[2], e[0], func(): _open(null if e[1].visible else e[1]), Vector2(166, 50))
	foot = _line(v, "", 13, Style.MUTED)
	# Feste Schaltfläche unter dem scrollbaren Menü, auch ohne Konto sichtbar.
	var support := _sign(root, "patreon", Callable(), Vector2(260, 70))
	support.name = "PatreonSupport"
	support.tooltip_text = "Unterstütze die Entwicklung von Hijacked Ship mit einer Patreon-Mitgliedschaft. Öffnet die Seite im Browser."
	support.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	support.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	support.offset_left = 36
	support.offset_right = SIDE
	support.offset_top = -82
	support.offset_bottom = -12
	support.pressed.connect(func():
		if OS.shell_open(PATREON_URL) != OK:
			DisplayServer.clipboard_set(PATREON_URL)
			support.tooltip_text = "Patreon-Link kopiert")
	_account_changed()
	Account.changed.connect(_account_changed)
	Net.no_account.connect(_ask_account)
	Account.refresh()

func _pair(v: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	return h

## Zeigt eine Seite rechts neben den Schildern, null schließt sie
func _open(page: Control) -> void:
	for c in pop_box.get_children():
		c.visible = c == page
	pop.visible = page != null
	var brown := page != null and page.name in ["SettingsPage", "LicensesPage"]
	pop.theme = Style.forum_theme() if brown else null
	pop.add_theme_stylebox_override("panel", Style.forum_panel(24) if brown else Style.box(Color(Style.SEA, 0.93), 10, 24))

# --- Konto -------------------------------------------------------------------------

func _account_changed() -> void:
	guest_signs.visible = not Account.on() and Account.address() != ""
	member_signs.visible = Account.on()
	staff_sign.visible = Account.staff()
	if Account.on() and (enter_box.visible or join_box.visible):
		_open(null)
	_show_who()

func _ask_account() -> void:
	enter_box.get_node("info").text = "Zum Mitspielen auf diesem Server brauchst du ein Konto. Das Solospiel geht ohne."
	_open(enter_box)

func _form(picture: String, info: String) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 9)
	_sign(b, picture, Callable(), Vector2(300, 84)).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.get_child(0).focus_mode = Control.FOCUS_NONE
	b.get_child(0).name = "titel"
	var l := _line(b, info, 15)
	l.name = "info"
	return b

## Fehler unter dem Formular und der Knopf dazu, der während der Anfrage gesperrt ist. work gibt den Fehlertext zurück
func _submit(b: Control, title: String, fields: Array, work: Callable) -> void:
	var err := _line(b, "", 16, Color(1, 0.7, 0.55))
	err.name = "fehler"
	err.visible = false
	var btn := Style.button(title, Callable(), true)
	btn.name = "los"
	var go := func(_t = ""):
		if btn.disabled:
			return
		btn.disabled = true
		btn.text = "Einen Moment …"
		var why: String = await work.call()
		if not is_instance_valid(btn):
			return   # inzwischen im Spiel
		btn.disabled = false
		btn.text = title
		err.text = why
		err.visible = why != ""
	btn.pressed.connect(go)
	for f in fields:
		f.text_submitted.connect(go)
	b.add_child(btn)

## Nur eine öffentliche Info-Anfrage, ohne Anmeldedaten.
func _diagnostic(b: Control) -> void:
	var result := _line(b, "", 15)
	result.visible = false
	var button := Style.button("Kontoserver prüfen", Callable())
	button.pressed.connect(func():
		button.disabled = true
		result.visible = true
		result.text = "Verbindung wird geprüft …"
		var why: String = await Account.diagnose()
		if is_instance_valid(button) and is_instance_valid(result):
			button.disabled = false
			result.text = why)
	b.add_child(button)

func _login() -> Control:
	var b := _form("einloggen", "Das Konto gilt im Spiel und im Forum von Hijacked Ship. Du bleibst angemeldet, bis du dich abmeldest.")
	var n := _field(b, "Benutzername oder E-Mail", "", 190)
	var p := _field(b, "Passwort", "", 200)
	n.name = "name"
	p.name = "passwort"
	p.secret = true
	_submit(b, "Einloggen", [n, p], func():
		var why: String = await Account.login(n.text.strip_edges(), p.text)
		if why == "" and is_instance_valid(p):
			p.text = ""
		return why)
	_diagnostic(b)
	b.add_child(Style.button("Noch kein Konto? Registrieren", func(): _open(join_box)))
	return b

func _register() -> Control:
	var b := _form("registrieren", "Das Konto gilt im Spiel und im Forum von Hijacked Ship. Danach gestaltest du deinen Charakter.")
	var m := _field(b, "E-Mail, sieht niemand außer dir und der Verwaltung", "", 190)
	var n := _field(b, "Benutzername, sichtbar für alle", "", 32)
	var p := _field(b, "Passwort, mindestens 8 Zeichen", "", 200)
	var again := _field(b, "Passwort wiederholen", "", 200)
	m.name = "email"
	n.name = "name"
	p.name = "passwort"
	again.name = "noch_einmal"
	p.secret = true
	again.secret = true
	var terms := CheckButton.new()
	terms.name = "zustimmung"
	terms.text = "Ich bin mit der Datenschutzerklärung einverstanden."
	b.add_child(terms)
	var read := LinkButton.new()
	read.text = "Datenschutzerklärung lesen"
	read.pressed.connect(func(): OS.shell_open(Account.address().get_base_dir() + "/datenschutz.html"))
	b.add_child(read)
	_submit(b, "Konto anlegen", [m, n, p, again], func():
		if p.text != again.text:
			return "Die beiden Passwörter stimmen nicht überein."
		if not terms.button_pressed:
			return "Ohne Zustimmung zur Datenschutzerklärung geht es nicht."
		var why: String = await Account.register(n.text.strip_edges(), m.text.strip_edges(), p.text)
		if why == "" and is_instance_valid(self):
			p.text = ""
			again.text = ""
			_character()   # gleich Name und Aussehen im Spiel festlegen
		return why)
	_diagnostic(b)
	return b

func _show_who() -> void:
	for c in who.get_children():
		who.remove_child(c)
		c.queue_free()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	who.add_child(h)
	if not Cfg.look.is_empty():
		var portrait := TextureRect.new()
		portrait.name = "PlayerPortrait"
		portrait.texture = preload("res://ui/portrait_frame.webp")
		portrait.custom_minimum_size = Vector2(88, 88)
		portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(portrait)
		var face := CharPanel.stage(Figure.clean(Cfg.look), Vector2(54, 54), true, true)
		portrait.add_child(face)
		face.position = Vector2(17, 15)
		face.size = Vector2(54, 54)
	var t := VBoxContainer.new()
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_child(Style.label(Cfg.player_name, 19, Style.GLOW))
	if Account.on():
		var l := Style.label(Account.title(), 14, Style.MUTED)
		for c in [l, t.get_child(0)]:   # lange Namen schieben die Karte nicht breiter
			c.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t.add_child(l)
	elif Cfg.look.is_empty():
		t.add_child(Style.label("Name und Aussehen unter „Charakter“", 14, Style.MUTED))
	h.add_child(t)
	if Account.on():
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sign(h, "abmelden", Account.logout, Vector2(108, 38))

func _character() -> void:
	_cover(CharPanel.new())

## Forum, Verwaltung oder Charakter über dem ganzen Menü
func _cover(c: Control) -> void:
	root.visible = false
	c.closed.connect(func():
		root.visible = true
		if c is Board:
			c.queue_free()
		_show_who())
	add_child(c)

## Zeile direkt auf dem Bild, mittig unter dem Schild
func _line(v: Control, text: String, size: int, color := Style.INK) -> Label:
	var l := Style.label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return l

## Holzschild als Knopf
func _sign(v: Control, picture: String, f: Callable, size := Vector2(SIDE - 36, 68)) -> TextureButton:
	var b := TextureButton.new()
	b.name = picture
	b.texture_normal = load("res://ui/menu_buttons/%s.webp" % picture)
	b.tooltip_text = picture.replace("_", " ").capitalize()
	if picture == "patreon":
		b.tooltip_text = "Auf Patreon unterstützen"
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.custom_minimum_size = size
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # kleine Schilder bleiben lesbar
	b.pivot_offset = b.custom_minimum_size / 2.0
	b.resized.connect(func(): b.pivot_offset = b.size * 0.5)
	var show := func():
		var on := b.is_hovered() or b.has_focus()
		b.self_modulate = Color(1.22, 1.18, 1.1) if on else Color.WHITE
		b.scale = Vector2.ONE * (0.97 if b.button_pressed else (1.03 if on else 1.0))
	for s in [b.mouse_entered, b.mouse_exited, b.focus_entered, b.focus_exited, b.button_down, b.button_up]:
		s.connect(show)
	if f.is_valid():
		b.pressed.connect(f)
	v.add_child(b)
	return b

func _popup(root: Control) -> void:
	pop = PanelContainer.new()
	pop.set_anchors_preset(Control.PRESET_FULL_RECT)
	pop.offset_left = SIDE + 40
	pop.offset_right = -40
	pop.offset_top = 40
	pop.offset_bottom = -40
	pop.add_theme_stylebox_override("panel", Style.box(Color(Style.SEA, 0.93), 10, 24))
	pop.visible = false
	root.add_child(pop)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pop.add_child(sc)
	pop_box = VBoxContainer.new()
	pop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(pop_box)

func _settings() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.add_child(Style.settings())
	if Startmenu.possible():
		var entry := CheckButton.new()
		entry.text = "Im Startmenü anzeigen"
		entry.button_pressed = Cfg.menu_entry
		entry.toggled.connect(func(on): Cfg.menu_entry = on; Cfg.save(); Startmenu.update())
		box.add_child(entry)
	return box

func _field(v: Control, title: String, value: String, n: int) -> LineEdit:
	v.add_child(Style.label(title, 14, Style.MUTED))
	var e := LineEdit.new()
	e.text = value
	e.max_length = n
	v.add_child(e)
	return e

## Hinweis auf eine neue Version, nur sichtbar, wenn es eine gibt
func _update_box(v: Control) -> void:
	up_box = PanelContainer.new()
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 8)
	up_box.add_child(b)
	up_text = Style.label("", 17, Style.GLOW)
	up_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_child(up_text)
	up_bar = ProgressBar.new()
	up_bar.max_value = 1.0
	up_bar.custom_minimum_size.y = 22
	b.add_child(up_bar)
	up_btn = _btn(b, "", _update, true)
	v.add_child(up_box)

func _update() -> void:
	if main.updater.state == Updater.READY:
		_save()
		main.updater.restart()
	else:
		Net.wanted = false   # nicht mitten im Laden ins Spiel springen
		main.updater.start()

func _show_update() -> void:
	var u: Updater = main.updater
	up_box.visible = u.state != Updater.NONE
	up_bar.visible = u.state == Updater.LOADING
	up_btn.visible = u.state != Updater.LOADING
	foot.text = "Version %s%s" % [Net.version, ", die neueste" if u.current else ""]
	match u.state:
		Updater.FOUND:
			up_text.text = "Update %s ist da, du hast %s.%s" % [u.version, Net.version, "\n" + u.error if u.error != "" else ""]
			up_btn.text = "Jetzt aktualisieren" if u.error == "" else "Noch einmal versuchen"
		Updater.LOADING:
			up_bar.value = u.progress()
			up_text.text = "Update %s wird %s …" % [u.version, "geladen" if up_bar.value < 1.0 else "eingesetzt"]
		Updater.READY:
			up_text.text = "Update %s ist fertig." % u.version
			up_btn.text = "Spiel neu starten"

func _btn(v: Control, text: String, f: Callable, primary := false) -> Button:
	var b := Style.button(text, f, primary)
	v.add_child(b)
	return b

## Grosser Totenkopf als 3D-Modell hinter dem Logo
func _skull() -> Control:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = SIDE
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := SubViewport.new()
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	box.add_child(view)
	var cam := Camera3D.new()
	cam.position = Vector3(0, -0.24, 2.95)
	cam.fov = 40
	view.add_child(cam)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.55, 0.55, 0.75)
	we.environment.ambient_light_energy = 0.55
	view.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1, 0.86, 0.72)
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-28, -55, 0)
	view.add_child(sun)
	skull_light = OmniLight3D.new()   # flackert wie eine Fackel von unten
	skull_light.light_color = Color(1, 0.6, 0.25)
	skull_light.position = Vector3(1.2, -1.1, 1.3)
	skull_light.omni_range = 5
	view.add_child(skull_light)
	skull = Node3D.new()
	var m := Catalog.scene("skull_big")
	m.position.y = -1.0
	skull.add_child(m)
	view.add_child(skull)
	return box

func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	skull.rotation = Vector3(sin(t * 0.43) * 0.06, sin(t * 0.31) * 0.28, sin(t * 0.5) * 0.03)
	skull_light.light_energy = 1.5 + sin(t * 9.0) * 0.2 + sin(t * 23.0) * 0.15
	var i := Net.info
	var ready := Net.link == Net.ON and not i.is_empty()
	var old := ready and not Net.fits()
	var c := Style.MUTED
	if Net.server_address() == "":
		status.text = "Es ist kein Server eingetragen."
	elif old:
		c = Color(1, 0.75, 0.4)
		status.text = "Der Server hat Version %s, du hast %s. Beide müssen gleich sein." % [str(i.version).left(20), Net.version]
	elif ready:
		c = Style.GLOW
		status.text = "Mit dem Server verbunden. "
		if i.count == 0:
			status.text += "Gerade spielt niemand."
		else:
			status.text += "%d von %d spielen%s\n%s" % [i.count, i.max, ": " + ", ".join(i.names) if i.names else "",
				"Tag %d, Schiff %d von %d Teilen" % [i.get("day", 1), i.get("stage", 0), Catalog.SHIP.size()]]
	elif Net.tries < 2:
		status.text = "Verbinde mit dem Server …"
	else:
		c = Color(1, 0.75, 0.4)
		status.text = "Der Server ist gerade nicht erreichbar. "
		status.text += "Neuer Versuch läuft …" if Net.link == Net.SEARCH else "Neuer Versuch in %d s." % ceili(Net.link_t)
	if Net.wanted and not ready:
		status.text += "\nDu kommst automatisch ins Spiel, sobald er antwortet. Noch ein Klick bricht das ab."
	status.add_theme_color_override("font_color", c)
	_show_update()
	play.visible = not old and not main.updater.state in [Updater.LOADING, Updater.READY]
	load_new.visible = old and main.updater.state == Updater.NONE
	pass_box.visible = i.get("locked", false)

func _play() -> void:
	_save()
	if Net.wanted:
		Net.wanted = false
	else:
		Net.enter()

func _save() -> void:
	Cfg.server_password = pass_edit.text
	Cfg.save()

func _own() -> void:
	Net.password = ""

## Keep the title background visible, but do not let the start buttons receive input during entry.
func show_loading() -> TitleLoading:
	if loading_view:
		return loading_view
	layer = 10
	for c in root.get_children():
		if c.name != "TitleBackground":
			c.hide()
	set_process(false)
	var focus := get_viewport().gui_get_focus_owner()
	if focus:
		focus.release_focus()
	loading_view = TitleLoading.new()
	loading_view.name = "WorldLoading"
	root.add_child(loading_view)
	return loading_view
