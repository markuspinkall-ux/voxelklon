class_name StaffPanel
extends Board
## Verwaltung für Admin und Moderatoren: Ränge vergeben, sperren, entsperren, aus dem Spiel werfen. Was jemand darf, prüft immer
## das Forum oder der Spielserver, hier fehlen nur die Knöpfe.

const FILTERS := {"alle": "Alle", "moderatoren": "Moderatoren", "gesperrt": "Gesperrt", "protokoll": "Protokoll"}
const DAYS := {1: "1 Tag", 3: "3 Tage", 7: "7 Tage", 30: "30 Tage", 0: "Dauerhaft"}
var filter := "alle"
var wanted := ""
var page := 1
var most := 0              # so viele Tage darf man höchstens sperren, 0 heißt beliebig
var inside := false

func sign_name() -> String:
	return "verwaltung"

func start() -> void:
	if game:
		game.staff_changed.connect(func(): if not inside: show_list(page))
	if game and Net.online:
		game.srv_who.rpc_id(1)
	text(box, "Einen Moment …", 17, Style.MUTED)
	show_list(1)

func back() -> void:
	if inside:
		show_list(page)
	else:
		super.back()

## Charakter zu einem Konto, wenn man auf dem Server spielt: [Name, spielt gerade]
func figure(id: int) -> Array:
	return game.staff_list.get(id, ["", false]) if game else ["", false]

func show_list(nr: int) -> void:
	var data := {"seite": nr}
	if filter != "protokoll":
		data.merge({"filter": filter, "suche": wanted, "ids": []})
		if game and wanted != "":
			data.ids = game.staff_list.keys().filter(func(k): return wanted.to_lower() in str(game.staff_list[k][0]).to_lower())
	ask("protokoll" if filter == "protokoll" else "mitglieder", data, func(d):
		fresh()
		inside = false
		page = int(d.seite)
		var top := row(box)
		var find := field(top, "", 32)
		find.name = "suche"
		find.placeholder_text = "Spieler suchen, dann Enter"
		find.text = wanted
		find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		find.text_submitted.connect(func(t):
			wanted = t.strip_edges()
			if filter == "protokoll":
				filter = "alle"
			show_list(1))
		for k in FILTERS:
			top.add_child(Style.button(FILTERS[k], func(): filter = k; show_list(1), k == filter))
		var list := scroll()
		if filter == "protokoll":
			for e in d.eintraege:
				var h := row(card(list))
				text(h, e.was)
				cell(h, "%s, %s" % [e.von, when(e.zeit)], 0, 14, Style.MUTED)
			if d.eintraege.is_empty():
				text(list, "Noch keine Änderungen.", 17, Style.MUTED)
		else:
			most = int(d.tage)
			if most == 0 and d.mitglieder.any(func(m): return not m.has("darf_loeschen")):
				text(list, "Konten löschen fehlt in dieser Forum-Version. Aktualisiere das Forum auf dem Server mit server_forum.py. Die Spiel-Aktualisierung allein reicht nicht.", 16, Style.GLOW)
			for m in d.mitglieder:
				_member(list, m)
			if d.mitglieder.is_empty():
				text(list, "Niemand gefunden.", 17, Style.MUTED)
		foot("Eine Sperre gilt im Spiel und im Forum. Jede Änderung steht im Protokoll.", d, show_list))

func _member(v: Control, m: Dictionary) -> void:
	var who := figure(int(m.id))
	var member := stack(card(v))
	var h := row(member)
	var s := stack(h)
	cell(s, m.name + ("" if who[0] == "" else "  (%s)" % who[0]), 0, 18)
	var under: String = "gerade im Spiel" if who[1] else "zuletzt " + when(m.zuletzt)
	if m.gesperrt:
		under = ("bis " + when(m.bis) if m.bis > 0 else "dauerhaft") + (", von " + m.sperrer if m.sperrer != "" else "") + (", Grund: " + m.grund if m.grund != "" else "")
	cell(s, under, 0, 14, Style.MUTED)
	var what: Array = ["Gesperrt", Color(1, 0.5, 0.4)] if m.gesperrt else {"admin": ["Admin", Style.GLOW], "moderator": ["Moderator", Style.ACCENT]}.get(m.rolle, ["Spieler", Style.MUTED])
	cell(h, what[0], 100, 16, what[1]).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var actions := HFlowContainer.new()
	actions.alignment = FlowContainer.ALIGNMENT_END
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 5)
	member.add_child(actions)
	if who[1] and m.darf_sperren:
		actions.add_child(twice("Rauswerfen", "Wirklich?", func():
			game.srv_kick.rpc_id(1, int(m.id))
			tell("%s fliegt aus dem Spiel und kann sofort wieder beitreten." % who[0], Style.MUTED)))
	if m.darf_rang:
		var up: bool = m.rolle != "moderator"
		actions.add_child(twice("Zum Moderator" if up else "Rang entziehen", "Wirklich?", func(): ask("rang", {"konto": m.id, "moderator": up}, func(_d): show_list(page))))
	if m.darf_sperren:
		actions.add_child(Style.button("Sperren", func(): show_ban(m)))
	if m.darf_entsperren:
		actions.add_child(Style.button("Entsperren", func(): ask("entsperren", {"konto": m.id}, func(_d): show_list(page)), true))
	if m.get("darf_loeschen", false) or m.get("darf_rang", false):
		var remove := Style.button("Löschen", func(): show_delete(m))
		remove.add_theme_color_override("font_color", Color(1, 0.55, 0.45))
		actions.add_child(remove)
	for b in actions.get_children():
		if b is Button:
			b.name = b.text.validate_node_name()
			b.custom_minimum_size.y = 40

func show_ban(m: Dictionary) -> void:
	fresh()
	inside = true
	var who := figure(int(m.id))
	text(box, "%s sperren" % m.name, 24, Style.GLOW)
	text(box, ("Der Charakter heißt %s. " % who[0] if who[0] != "" else "") + "Wer gerade spielt, fliegt nach wenigen Sekunden raus. Haus, Schiff und Spielstand bleiben.")
	box.add_child(Style.label("Wie lange?", 15, Style.MUTED))
	var h := row(box)
	var group := ButtonGroup.new()
	for n in DAYS:
		if most > 0 and (n == 0 or n > most):
			continue
		var b := Style.button(DAYS[n], Callable())
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = n == 1
		b.set_meta("tage", n)
		b.add_theme_stylebox_override("pressed", Style.box(Style.GLOW, 9))
		b.add_theme_stylebox_override("hover_pressed", Style.box(Style.GLOW, 9))
		b.add_theme_color_override("font_pressed_color", Color(0.15, 0.08, 0.02))
		b.add_theme_color_override("font_hover_pressed_color", Color(0.15, 0.08, 0.02))
		h.add_child(b)
	var why := field(box, "Grund, den sieht auch der Gesperrte", 200)
	why.name = "grund"
	var end := row(box)
	var go := Style.button("Sperren", Callable(), true)
	go.name = "sperren"
	go.pressed.connect(func(): ask("sperren", {"konto": m.id, "tage": group.get_pressed_button().get_meta("tage"), "grund": why.text}, func(_d): show_list(page), go))
	end.add_child(go)
	end.add_child(Style.button("Abbrechen", back))
	why.grab_focus()

## Die Löschung erfordert den exakten Kontonamen und eine bewusste Bestätigung.
func show_delete(m: Dictionary) -> void:
	fresh()
	inside = true
	text(box, "%s endgültig löschen" % m.name, 24, Color(1, 0.55, 0.45))
	text(box, "Dieses Konto wird im Spiel und Forum entfernt. Der Spieler wird abgemeldet. Zugangsdaten, Profilbild und private Nachrichten werden gelöscht. Öffentliche Beiträge bleiben anonymisiert erhalten; Häuser, Schiffe und die gespeicherte Spielwelt bleiben unverändert.")
	text(box, "Zur Bestätigung den Benutzernamen genau eingeben: %s" % m.name, 17, Style.GLOW)
	var name_field := field(box, "", 32)
	name_field.name = "loesch_name"
	var end := row(box)
	var go := Style.button("Konto endgültig löschen", Callable())
	go.name = "konto_loeschen"
	go.disabled = true
	go.add_theme_color_override("font_color", Color(1, 0.55, 0.45))
	name_field.text_changed.connect(func(t): go.disabled = t != str(m.name))
	go.pressed.connect(func(): ask("konto_loeschen", {"konto": m.id, "bestaetigung": name_field.text}, func(_d): show_list(page), go))
	end.add_child(go)
	end.add_child(Style.button("Abbrechen", back))
	name_field.grab_focus()
