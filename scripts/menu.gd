class_name Menu
extends CanvasLayer

var main: Node
var notice := ""
var status: Label
var name_edit: LineEdit
var addr: LineEdit
var pass_edit: LineEdit
var minutes: SpinBox
var buttons: Array = []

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
	status = Style.label(notice, 16, Color(1, 0.6, 0.45))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.visible = notice != ""
	v.add_child(status)
	name_edit = _field(v, "Dein Name", Cfg.player_name, 16)
	addr = _field(v, "Server-Adresse", Cfg.last_address, 100)
	addr.placeholder_text = "z. B. gibeon-server.local oder 1.2.3.4"
	pass_edit = _field(v, "Passwort (falls nötig)", "", 60)
	pass_edit.secret = true
	addr.text_submitted.connect(func(_t): _join())
	_btn(v, "Server beitreten", _join, true)
	var h := HSeparator.new()
	v.add_child(h)
	var row := HBoxContainer.new()
	row.add_child(Style.label("Vorbereitung in Minuten", 16, Style.MUTED))
	minutes = SpinBox.new()
	minutes.min_value = 1
	minutes.max_value = 60
	minutes.value = Net.settings.prep / 60.0
	row.add_child(minutes)
	v.add_child(row)
	var two := HBoxContainer.new()
	v.add_child(two)
	_btn(two, "Allein spielen", func(): _save(); _own(); main.play_solo())
	_btn(two, "Selbst hosten", func(): _save(); _own(); main.play_host(Net.PORT))
	for b in two.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var more := FoldableContainer.new()
	more.title = "Einstellungen"
	more.folded = true
	more.add_child(Style.settings())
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

func _btn(v: Control, text: String, f: Callable, primary := false) -> void:
	var b := Style.button(text, f, primary)
	buttons.append(b)
	v.add_child(b)

func _save() -> void:
	Cfg.player_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Spieler"
	Cfg.last_address = addr.text.strip_edges()
	Cfg.save()

func _own() -> void:
	Net.settings.prep = minutes.value * 60.0

func _join() -> void:
	_save()
	if addr.text.strip_edges() == "":
		busy("Bitte die Adresse des Servers eintragen.")
		return
	main.join(addr.text, pass_edit.text)

func busy(t: String) -> void:
	status.text = t
	status.visible = true
