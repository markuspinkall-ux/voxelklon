class_name CrewPanel
extends PanelContainer
## Bündnis wählen: ein neues gründen oder bei einem bestehenden anfragen. Erscheint, bevor man zum ersten Mal
## strandet, und später über das Pausenmenü.

var game: Game
var hud: Hud
var head: Label
var note: Label
var own: HBoxContainer
var own_name: LineEdit
var list: VBoxContainer
var scroll: ScrollContainer
var new_name: LineEdit
var back: Button
var shown := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size.x = 560
	add_child(v)
	head = Style.label("", 26, Style.GLOW)
	v.add_child(head)
	var info := Style.label("Jedes Bündnis hat eine eigene Insel und bis zu %d Mitglieder. Andere trefft ihr auf See oder beim Plündern." % Game.CREW_MAX, 16, Style.MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	own = _row(v)
	own_name = _field(own, "Name eures Bündnisses")
	own.add_child(Style.button("Umbenennen", func(): game.srv_rename.rpc_id(1, own_name.text)))
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	v.add_child(scroll)
	var fresh := _row(v)
	new_name = _field(fresh, "Name für ein neues Bündnis")
	fresh.add_child(Style.button("Gründen", func(): game.srv_found.rpc_id(1, new_name.text), true))
	note = Style.label("", 16, Style.GLOW)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	back = Style.button("Zurück", func(): hud.show_crews(false))
	v.add_child(back)
	v.add_child(Style.button("Zum Hauptmenü", func(): hud.main.leave()))
	game.answered.connect(func(t): note.text = t)
	visible = false

func _row(v: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	return h

func _field(h: Control, hint: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.max_length = 24
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(e)
	return e

func open() -> void:
	visible = true
	note.text = ""
	shown = 0
	var c: Dictionary = game.crews.get(game.crew_of(game.me), {})
	own_name.text = c.get("name", "")

func _process(_dt: float) -> void:
	if not visible:
		return
	var key := hash([game.crews, game.crew_of(game.me)])
	if key != shown:
		shown = key
		_fill()

func _fill() -> void:
	var me := game.crew_of(game.me)
	head.text = "Bündnis" if me != 0 else "Zu wem gehörst du?"
	own.visible = me != 0
	back.visible = me != 0
	for c in list.get_children():
		c.queue_free()
	var all := game.crew_list()
	scroll.custom_minimum_size.y = mini(all.size() * 60, 240)   # acht Bündnisse passen nicht auf kleine Bildschirme
	for c in all:
		var h := _row(list)
		var e: Dictionary = all[c]
		var l := Style.label("%s%s\n%d von %d Mitgliedern, %s" % [e.name, " (ihr)" if c == me else "", e.count, Game.CREW_MAX, "%d gerade da" % e.on if e.on > 0 else "niemand da"], 17)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		if c != me:
			var b := Style.button("Anfragen", func(): game.srv_ask.rpc_id(1, c))
			b.disabled = e.on == 0 or e.count >= Game.CREW_MAX
			h.add_child(b)
