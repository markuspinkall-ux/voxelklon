class_name ForumPanel
extends Board
## Das Forum im Spiel: Bereiche, Themen lesen, antworten, Fehler melden und Vorschläge schreiben. Alles steht auch auf der Webseite.

const STATES := {"": "Kein Stand", "geplant": "Geplant", "in_arbeit": "In Arbeit", "behoben": "Behoben", "abgelehnt": "Kommt nicht"}
const TINT := {"behoben": Color(0.55, 0.9, 0.5), "in_arbeit": Style.GLOW, "geplant": Style.ACCENT, "abgelehnt": Style.MUTED}
var shot: Image            # Bild vom Spiel, kurz bevor sich das Forum geöffnet hat
var forums := []
var news := {}             # die neueste Ankündigung: id, titel, zeit
var at := {}               # der offene Bereich
var page := 1
var lost_shot := false      # das Forum hat das Bild nicht angenommen
var inside := false        # in einem Thema oder beim Schreiben

func sign_name() -> String:
	return "forum"

func start() -> void:
	text(box, "Das Forum wird geladen …", 17, Style.MUTED)
	ask("foren", {}, func(d):
		forums = d.foren
		if d.get("neu") is Dictionary:
			news = d.neu
		if forums.is_empty():
			tell("Im Forum gibt es noch keine Bereiche.")
			return
		for f in forums:   # Fehler melden zuerst, dafür kommen die meisten
			if f.fehler or at.is_empty():
				at = f
		show_list(1))

func back() -> void:
	if inside:
		show_list(page)
	else:
		super.back()

# --- Themen ------------------------------------------------------------------------

func show_list(nr: int) -> void:
	ask("themen", {"forum": at.id, "seite": nr}, func(d):
		fresh()
		inside = false
		page = int(d.seite)
		var top := row(box)
		var tabs := HFlowContainer.new()
		tabs.add_theme_constant_override("h_separation", 8)
		tabs.add_theme_constant_override("v_separation", 8)
		tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(tabs)
		for f in forums:
			tabs.add_child(Style.button(f.titel, func(): at = f; show_list(1), f.id == at.id))
		var h := row(box)
		text(h, at.text, 15, Style.MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if at.schreiben:
			var b := Style.button("Fehler melden" if at.fehler else "Neuer Beitrag", show_write, true)
			b.name = "neu"
			h.add_child(b)
		if not news.is_empty() and at.titel != "Ankündigungen":
			var b := Style.button("Neu: %s  (%s)" % [news.titel, when(news.zeit)], func(): show_topic(int(news.id), 1))
			b.name = "neuigkeit"
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			box.add_child(b)
		var list := scroll()
		list.name = "themen"
		for t in d.themen:
			_topic(list, t)
		if d.themen.is_empty():
			text(list, "Hier steht noch nichts.", 17, Style.MUTED)
		foot("Angemeldet als %s. Alles steht auch auf der Webseite." % Account.user, d, show_list))

func _topic(v: Control, t: Dictionary) -> void:
	var p := card(v)
	var h := row(p)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := stack(h)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell(s, t.titel, 0, 18)
	cell(s, "%s, %s%s%s" % [t.von, when(t.zeit), ", angepinnt" if t.fest else "", ", geschlossen" if t.zu else ""], 0, 14, Style.MUTED)
	cell(h, "1 Antwort" if t.antworten == 1 else "%d Antworten" % t.antworten, 120, 15, Style.MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell(h, STATES.get(t.stand, "") if t.stand != "" else "", 100, 16, TINT.get(t.stand, Style.INK)).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var b := Button.new()   # die ganze Zeile
	b.flat = true
	b.tooltip_text = t.titel
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("hover", Style.box(Color(1, 0.8, 0.4, 0.1), 8, 0))
	b.pressed.connect(func(): show_topic(int(t.id), 1))
	p.add_child(b)

# --- Lesen und antworten -----------------------------------------------------------

func show_topic(id: int, nr: int) -> void:
	ask("thema", {"thema": id, "seite": nr}, func(d):
		fresh()
		inside = true
		var t: Dictionary = d.thema
		var h := row(box)
		h.add_child(Style.button("Zurück", back))
		var title := text(h, t.titel, 22, Style.GLOW)
		title.max_lines_visible = 2
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if t.moderieren:
			var o := OptionButton.new()
			o.name = "stand"
			for k in STATES:
				o.add_item(STATES[k])
			o.selected = STATES.keys().find(t.stand)
			o.item_selected.connect(func(i): ask("stand", {"thema": id, "stand": STATES.keys()[i]}, func(_d): tell("Stand gespeichert.", Style.MUTED)))
			h.add_child(o)
			var shut := Style.button("Thema öffnen" if t.zu else "Thema schließen", Callable())
			shut.tooltip_text = "Auf geschlossene Themen kann niemand mehr antworten."
			shut.pressed.connect(func(): ask("stand", {"thema": id, "zu": not t.zu}, func(_d): show_topic(id, int(d.seite)), shut))
			h.add_child(shut)
		elif t.stand != "":
			cell(h, STATES.get(t.stand, ""), 0, 17, TINT.get(t.stand, Style.INK)).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var list := scroll()
		list.name = "beitraege"
		for p in d.beitraege:
			_post(list, p, t, p == d.beitraege[0] and int(d.seite) == 1)
		if t.zu:
			text(list, "Dieses Thema ist geschlossen.", 15, Style.MUTED)
		if t.schreiben:
			var e := area(list, "Deine Antwort", 90)
			e.name = "antwort"
			var send := Style.button("Antworten", Callable(), true)
			send.name = "senden"
			send.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			send.pressed.connect(func(): ask("antworten", {"thema": id, "text": e.text}, func(_d): show_topic(id, 0), send))
			list.add_child(send)
		foot("", d, func(n): show_topic(id, n))
		if lost_shot:
			lost_shot = false
			tell("Dein Beitrag steht im Forum, aber ohne das Bild. Das Forum konnte es nicht speichern."))

func _post(v: Control, p: Dictionary, t: Dictionary, first: bool) -> void:
	var s := VBoxContainer.new()
	s.add_theme_constant_override("separation", 4)
	card(v).add_child(s)
	var h := row(s)
	cell(h, p.von, 0, 16, {"admin": Style.GLOW, "moderator": Style.ACCENT}.get(p.rolle, Style.INK))
	cell(h, {"admin": "Admin, ", "moderator": "Moderator, "}.get(p.rolle, "") + when(p.zeit) + (", wartet auf Freigabe" if p.wartet else ""), 0, 14, Style.MUTED).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	space(h)
	if t.loeschen:
		var b := twice("Löschen", "Ganzes Thema löschen?" if first else "Wirklich löschen?", func(): ask("loeschen", {"beitrag": p.id}, func(d): show_list(page) if d.ganz else show_topic(int(t.id), 1)))
		b.custom_minimum_size.y = 34
		h.add_child(b)
	text(s, p.text)
	if p.bild:
		var pic := TextureRect.new()
		pic.name = "bild"
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		pic.custom_minimum_size.y = 300
		s.add_child(pic)
		var now := turn
		Account.ask("bild", {"beitrag": p.id}, func(d):   # ohne Meldung, der Text ist schon da
			if turn != now or not d.ok:
				return
			var i := Image.new()
			if i.load_jpg_from_buffer(Marshalls.base64_to_raw(str(d.bild))) == OK:
				pic.texture = ImageTexture.create_from_image(i))

# --- Schreiben ---------------------------------------------------------------------

func show_write() -> void:
	fresh()
	inside = true
	text(box, "Fehler melden" if at.fehler else "Neuer Beitrag in „%s“" % at.titel, 24, Style.GLOW)
	var v := scroll()
	var title := field(v, "Worum geht es?", 160)
	title.name = "titel"
	var body := area(v, "Was ist passiert, und was hättest du erwartet?" if at.fehler else "Dein Beitrag", 150)
	body.name = "text"
	var with_shot: CheckBox
	var with_facts: CheckBox
	if shot and at.fehler:
		var h := row(v)
		var pic := TextureRect.new()
		pic.texture = ImageTexture.create_from_image(shot)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		pic.custom_minimum_size = Vector2(160, 90)
		h.add_child(pic)
		with_shot = tick(h, "Dieses Bild vom Spiel mitschicken")
		with_shot.name = "mit_bild"
	if at.fehler:
		with_facts = tick(v, "Spielversion, Betriebssystem%s mitschicken" % (", Grafikkarte und Ort auf der Karte" if game else " und Grafikkarte"))
	text(v, "Dein Beitrag ist für alle sichtbar, auch auf der Webseite. Deine E-Mail-Adresse steht nie dabei.", 14, Style.MUTED)
	var b := row(box)
	var send := Style.button("Absenden", Callable(), true)
	send.name = "senden"
	send.pressed.connect(func():
		var data := {"forum": at.id, "titel": title.text, "text": body.text.strip_edges()}
		if with_facts and with_facts.button_pressed and data.text != "":
			data.text += "\n\n[code]%s[/code]" % facts()
		if with_shot and with_shot.button_pressed:
			data.bild = Marshalls.raw_to_base64(shot.save_jpg_to_buffer(0.8))
		lost_shot = data.has("bild")
		ask("schreiben", data, func(d):
			lost_shot = lost_shot and not d.get("bild", false)
			show_topic(int(d.thema), 1), send))
	b.add_child(send)
	b.add_child(Style.button("Zurück", back))
	title.grab_focus()

## Was beim Suchen eines Fehlers hilft. Nichts davon sagt, wer man ist
func facts() -> String:
	var out := "Version %s, %s, %s" % [Net.version, OS.get_name(), RenderingServer.get_video_adapter_name()]
	if game and game.players.has(game.me):
		var p: Vector3 = game.players[game.me].position
		out += "\n%s, %s, Tag %d, Ort %d / %d / %d" % ["Server" if Net.online else "Solospiel", game.isle_name(game.isle_of(p)), game.day(), roundi(p.x), roundi(p.y), roundi(p.z)]
	return out

## Verkleinert das aktuelle Bild auf das, was das Forum ohnehin speichert
static func take_shot(from: Viewport) -> Image:
	var i := from.get_texture().get_image() if DisplayServer.get_name() != "headless" else null
	if i == null or i.is_empty():
		return null
	if i.get_width() > 1280:
		i.resize(1280, roundi(1280.0 * i.get_height() / i.get_width()), Image.INTERPOLATE_BILINEAR)
	i.convert(Image.FORMAT_RGB8)
	return i
