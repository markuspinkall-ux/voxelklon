class_name Menu
extends CanvasLayer

var main: Node
var notice := ""
var status: Label
var name_edit: LineEdit
var addr: LineEdit
var pass_edit: LineEdit
var pass_box: VBoxContainer
var minutes: SpinBox
var play: Button
var load_new: Button
const DOWNLOAD := "https://github.com/markuspinkall-ux/voxelklon/releases/tag/v"

func _ready() -> void:
	var root := Control.new()
	root.theme = Style.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bg := TextureRect.new()
	bg.texture = load("res://ui/titel.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var logo := TextureRect.new()
	logo.texture = load("res://ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	logo.offset_left = 440 + 40
	logo.offset_right = -40
	logo.offset_top = 40
	logo.offset_bottom = -40
	root.add_child(logo)
	var side := PanelContainer.new()
	side.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	side.custom_minimum_size.x = 440
	side.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 0, 32))
	root.add_child(side)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 9)
	sc.add_child(v)
	var sub := Style.label("Baut die Ruine aus. Nachts kommen sie.", 19, Style.ACCENT)
	v.add_child(sub)
	if notice != "":
		var why := Style.label(notice, 16, Color(1, 0.6, 0.45))
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(why)
	name_edit = _field(v, "Dein Name", Cfg.player_name, 16)
	pass_box = VBoxContainer.new()
	v.add_child(pass_box)
	pass_edit = _field(pass_box, "Passwort des Servers", Cfg.server_password, 60)
	pass_edit.secret = true
	status = Style.label("", 16)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 46
	v.add_child(status)
	play = _btn(v, "Mitspielen", _play, true)
	load_new = _btn(v, "Neue Version laden", func(): OS.shell_open(DOWNLOAD + str(Net.info.get("version", ""))), true)
	v.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.add_child(Style.label("Vorbereitung in Minuten", 16, Style.MUTED))
	minutes = SpinBox.new()
	minutes.min_value = 1
	minutes.max_value = 60
	minutes.value = Net.settings.prep / 60.0
	row.add_child(minutes)
	_btn(v, "Allein üben", func(): _save(); _own(); main.play_solo())
	v.add_child(row)
	var more := FoldableContainer.new()
	more.title = "Einstellungen"
	more.folded = true
	var box := VBoxContainer.new()
	box.add_child(Style.settings())
	addr = _field(box, "Anderer Server (leer: der eingebaute)", Cfg.server, 100)
	var other := func(): _save(); Net.seek()
	addr.text_submitted.connect(func(_t): other.call())
	addr.focus_exited.connect(func():
		if addr.text.strip_edges() != Cfg.server:
			other.call())
	_btn(box, "Selbst hosten", func(): _save(); _own(); main.play_host(Net.PORT))
	if Startmenu.possible():
		var entry := CheckButton.new()
		entry.text = "Im Startmenü anzeigen"
		entry.button_pressed = Cfg.menu_entry
		entry.toggled.connect(func(on): Cfg.menu_entry = on; Cfg.save(); Startmenu.update())
		box.add_child(entry)
	more.add_child(box)
	v.add_child(more)
	var cred := FoldableContainer.new()
	cred.title = "Modelle und Lizenzen"
	cred.folded = true
	var cl := Style.label(FileAccess.get_file_as_string("res://ui/lizenzen.txt"), 13, Style.MUTED)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cred.add_child(cl)
	v.add_child(cred)
	_btn(v, "Beenden", func(): get_tree().quit())
	v.add_child(Style.label("Version " + Net.version, 13, Style.MUTED))

func _field(v: Control, title: String, value: String, n: int) -> LineEdit:
	v.add_child(Style.label(title, 14, Style.MUTED))
	var e := LineEdit.new()
	e.text = value
	e.max_length = n
	v.add_child(e)
	return e

func _btn(v: Control, text: String, f: Callable, primary := false) -> Button:
	var b := Style.button(text, f, primary)
	v.add_child(b)
	return b

func _process(_dt: float) -> void:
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
				i.phase + (" %d von %d" % [i.wave, i.waves] if i.wave > 0 else "")]
	elif Net.tries < 2:
		status.text = "Verbinde mit dem Server …"
	else:
		c = Color(1, 0.75, 0.4)
		status.text = "Der Server ist gerade nicht erreichbar. "
		status.text += "Neuer Versuch läuft …" if Net.link == Net.SEARCH else "Neuer Versuch in %d s." % ceili(Net.link_t)
	if Net.wanted and not ready:
		status.text += "\nDu kommst automatisch ins Spiel, sobald er antwortet."
	status.add_theme_color_override("font_color", c)
	play.text = "Nicht mehr warten" if Net.wanted and not ready else "Mitspielen"
	play.visible = not old
	load_new.visible = old
	pass_box.visible = i.get("locked", false)

func _play() -> void:
	_save()
	if Net.wanted:
		Net.wanted = false
	else:
		Net.enter()

func _save() -> void:
	Cfg.player_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Spieler"
	Cfg.server = addr.text.strip_edges()
	Cfg.server_password = pass_edit.text
	Cfg.save()

func _own() -> void:
	Net.settings.prep = minutes.value * 60.0
	Net.password = ""
