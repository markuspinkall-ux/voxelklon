class_name CrewPanel
extends PanelContainer
## Bündnis im Pausenmenü: einen Mitspieler auswählen, der gerade online ist, einen Namen vorschlagen und einladen.
## Wer eingeladen ist, sieht hier, was sich ändert, und nimmt an oder lehnt ab.

var game: Game
var hud: Hud
var head: Label
var state: Label              # allein oder im Bündnis, mit wem
var call_box: VBoxContainer   # Einladung, die man selbst bekommen hat
var call_text: Label
var ask_box: VBoxContainer    # jemanden einladen
var nobody: Label
var list: ItemList
var name_row: VBoxContainer
var new_name: LineEdit
var invite: Button
var own: VBoxContainer        # Name ändern und verlassen, nur im Bündnis
var own_name: LineEdit
var quit: Button
var quit_text: Label
var note: Label
var shown := 0
var sure := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := _column(null)
	v.add_theme_constant_override("separation", 12)
	v.custom_minimum_size.x = 560
	add_child(v)
	head = Style.label("Bündnis", 26, Style.GLOW)
	v.add_child(head)
	state = _text(v, 17)
	call_box = _column(v)
	call_text = _text(call_box, 17)
	var answers := HBoxContainer.new()
	answers.add_theme_constant_override("separation", 8)
	call_box.add_child(answers)
	for e in [["Annehmen und umziehen", true], ["Ablehnen", false]]:
		var b := Style.button(e[0], func(): game.srv_accept.rpc_id(1, e[1]), e[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		answers.add_child(b)
	ask_box = _column(v)
	ask_box.add_child(Style.label("Mitspieler einladen", 19, Style.GLOW))
	nobody = _text(ask_box, 17, Style.MUTED)
	list = ItemList.new()
	list.add_theme_stylebox_override("panel", Style.box(Color(0.06, 0.04, 0.025), 6, 6))
	list.add_theme_stylebox_override("selected", Style.box(Color(0.42, 0.29, 0.13), 4, 4))
	list.add_theme_stylebox_override("selected_focus", Style.box(Color(0.42, 0.29, 0.13), 4, 4))
	list.add_theme_constant_override("v_separation", 10)
	list.add_theme_color_override("font_color", Style.INK)
	list.add_theme_color_override("font_selected_color", Color.WHITE)
	list.item_selected.connect(func(_i): _ready_to_ask())
	ask_box.add_child(list)
	name_row = _column(ask_box)
	name_row.add_child(Style.label("Name, den du für euer Bündnis vorschlägst", 15, Style.MUTED))
	new_name = _field(name_row, "Zum Beispiel: Die Rumpiraten")
	invite = Style.button("Einladen", _invite, true)
	ask_box.add_child(invite)
	own = _column(v)
	own.add_child(HSeparator.new())
	own.add_child(Style.label("Euer Bündnis verwalten", 19, Style.GLOW))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	own.add_child(row)
	own_name = _field(row, "Name eures Bündnisses")
	row.add_child(Style.button("Namen ändern", func(): game.srv_rename.rpc_id(1, own_name.text)))
	own.add_child(Style.button("Flagge gestalten", func(): hud.show_flag(true)))
	quit_text = _text(own, 15, Style.MUTED)
	quit = Style.button("", _quit)
	own.add_child(quit)
	note = _text(v, 16, Style.GLOW)
	v.add_child(Style.button("Zurück", func(): hud.show_crews(false)))
	game.answered.connect(func(t):
		note.text = t
		if not visible:
			hud.say(t, Style.GLOW))
	visible = false

func _column(v: Control) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 8)
	if v:
		v.add_child(b)
	return b

func _text(v: Control, size_: int, c := Style.INK) -> Label:
	var l := Style.label("", size_, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return l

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
	sure = false
	own_name.text = _mine().get("name", "")
	new_name.text = own_name.text if _mine().get("titled", false) else ""

func _mine() -> Dictionary:
	return game.crew_list().get(game.crew_of(game.me), {})

func _process(_dt: float) -> void:
	if not visible:
		return
	var key := hash([game.crews, game.roster, game.invited, game.sent, sure])
	note.visible = note.text != ""
	if key != shown:
		shown = key
		_fill()

func _fill() -> void:
	var c := _mine()
	var me := game.crew_of(game.me)
	var alone: bool = c.get("count", 1) < 2
	if alone:
		state.text = ("Du spielst allein auf deiner Insel, dein Bündnis heißt „%s“." % c.name if c.get("titled", false) else "Du spielst allein auf deiner Insel.") + " Lade jemanden ein, dann gehört sie euch beiden."
	else:
		var here := game.roster.keys().filter(func(id): return id != game.me and game.crew_of(id) == me).map(func(id): return game.roster[id].name)
		state.text = "Du gehörst zum Bündnis „%s“, %d von %d Mitgliedern. %s" % [c.name, c.count, Game.CREW_MAX,
			"Gerade online: %s." % ", ".join(here) if here else "Von den anderen ist gerade niemand online."]
	call_box.visible = not game.invited.is_empty()
	state.visible = not call_box.visible
	if call_box.visible:
		call_text.text = "%s lädt dich in das Bündnis „%s“ ein.\n\nWenn du annimmst, ziehst du auf die Insel von %s um und dein Rucksack kommt mit. %s" % [game.invited.by, game.invited.name, game.invited.by,
			"Deine jetzige Insel bleibt stehen, mit allem, was du gebaut hast. Sie und dein Schiff gehören dann eurem Bündnis. Verlässt du es wieder, bekommst du beides zurück." if alone
			else "Was ihr gebaut habt, bleibt beim Bündnis „%s“." % c.name]
	# Eine Sache nach der anderen: Wer gerade eingeladen ist, lädt nicht selbst ein
	ask_box.visible = not call_box.visible
	var chosen := _chosen()
	var all := game.crew_list()
	list.clear()
	for id in game.roster:
		if id == game.me or game.crew_of(id) == me:
			continue
		var o: Dictionary = all.get(game.crew_of(id), {})
		var i := list.add_item(game.roster[id].name + (", eingeladen, noch keine Antwort" if id in game.sent else ", im Bündnis „%s“" % o.name if o.get("count", 1) > 1 else ", spielt allein"))
		list.set_item_metadata(i, id)
		if id == chosen:
			list.select(i)
	var full: bool = c.get("count", 1) >= Game.CREW_MAX
	nobody.visible = full or list.item_count == 0
	nobody.text = "Euer Bündnis ist voll." if full else "Gerade ist niemand online, den du einladen kannst."
	list.visible = not nobody.visible
	list.custom_minimum_size.y = clampi(list.item_count, 2, 5) * 36 + 12
	name_row.visible = alone and list.visible
	invite.visible = list.visible
	_ready_to_ask()
	own.visible = not alone and not call_box.visible
	if own.visible:
		var back: bool = c.get("also", {}).values().any(func(e): return e.pid == game.my_pid)
		quit_text.text = "Wenn du das Bündnis verlässt, bekommst du deine frühere Insel und dein Schiff zurück, falls es noch schwimmt." if back \
			else "Wenn du das Bündnis verlässt, beginnst du auf einer anderen Insel. Was ihr gebaut habt, bleibt beim Bündnis. Dein Rucksack kommt mit."
		quit.text = "Wirklich verlassen?" if sure else "Bündnis verlassen"

func _chosen() -> int:
	var s := list.get_selected_items()
	return list.get_item_metadata(s[0]) if not s.is_empty() else 0

func _ready_to_ask() -> void:
	var id := _chosen()
	invite.disabled = id == 0 or id in game.sent
	invite.text = "Wähle oben jemanden aus" if id == 0 else "%s einladen" % game.roster[id].name if not id in game.sent else "%s ist eingeladen" % game.roster[id].name

func _invite() -> void:
	if _chosen() != 0:
		game.srv_invite.rpc_id(1, _chosen(), new_name.text)

func _quit() -> void:
	if sure:
		game.srv_quit.rpc_id(1)
	sure = not sure
