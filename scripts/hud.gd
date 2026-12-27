class_name Hud
extends CanvasLayer

var game: Game
var main: Node
var root: Control
var over: Overlay
var top: Label
var sub: Label
var res: Label
var core: ProgressBar
var health: ProgressBar
var gun: Label
var prompt: Label
var bar: HBoxContainer
var bar_info: Label
var log_box: VBoxContainer
var team: Label
var big: Label
var pause: PanelContainer
var help: PanelContainer
var chips: Array = []

class Overlay extends Control:
	var hud: Hud
	func _draw() -> void:
		var g := hud.game
		var p: Player = g.players.get(g.me)
		if p == null or p.cam == null:
			return
		var c := size / 2
		if p.alive():
			var gap := 5.0 + p.spread_heat * 10.0 + (8.0 if Catalog.WEAPONS[p.weapon()].get("pellets", 1) > 1 and not p.building else 0.0)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(c + d * gap, c + d * (gap + 7), Color(0, 0, 0, 0.5), 4)
				draw_line(c + d * gap, c + d * (gap + 7), Color(1, 1, 1, 0.9), 2)
			if p.hitmark > 0.0:
				for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
					draw_line(c + d * 8, c + d * 15, Color(1, 0.35, 0.25, p.hitmark), 3)
		if p.hurt > 0.0:
			var a := p.hurt_dir - PI / 2
			draw_arc(c, 150, a - 0.45, a + 0.45, 20, Color(1, 0.2, 0.15, p.hurt * 0.9), 12)
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.7, 0, 0, p.hurt * 0.16))
		if is_instance_valid(p.look) and p.look is Thing and p.look.def.kind == "build":
			var f: float = clampf(p.look.hp / p.look.def.hp, 0, 1)
			draw_rect(Rect2(c + Vector2(-60, 70), Vector2(120, 6)), Color(0, 0, 0, 0.55))
			draw_rect(Rect2(c + Vector2(-60, 70), Vector2(120 * f, 6)), Color(1, 0.35, 0.25).lerp(Color(0.5, 0.95, 0.55), f))
		_marker(p, Vector3.UP * 4, "Basis", Style.ACCENT, 22)
		for l in g.landing:
			_marker(p, l + Vector3.UP * 17, "Landung", Color(1, 0.4, 0.3), 10)
		for id in g.players:
			var o: Player = g.players[id]
			if o != p and not o.alive():
				_marker(p, o.position + Vector3.UP, o.label.text, Color(1, 0.5, 0.5), 5)

	func _marker(p: Player, w: Vector3, text: String, col: Color, from: float) -> void:
		var dist := p.position.distance_to(w)
		if dist < from:
			return
		var s := p.cam.unproject_position(w)
		if p.cam.is_position_behind(w):
			s = Vector2(0.0 if s.x > size.x / 2 else size.x, size.y * 0.5)
		s = s.clamp(Vector2(60, 130), size - Vector2(60, 220))
		var f := get_theme_default_font()
		var t := "%s %d m" % [text, dist]
		var wd := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_circle(s, 4, col)
		draw_string_outline(f, s + Vector2(-wd / 2, -10), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.8))
		draw_string(f, s + Vector2(-wd / 2, -10), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)

func _place(c: Control, preset: int, off: Vector2) -> void:
	root.add_child(c)
	c.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH if preset in [Control.PRESET_CENTER_TOP, Control.PRESET_CENTER_BOTTOM, Control.PRESET_CENTER] else (Control.GROW_DIRECTION_BEGIN if preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT] else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM] else (Control.GROW_DIRECTION_BOTH if preset == Control.PRESET_CENTER else Control.GROW_DIRECTION_END)
	c.position += off
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _shadow(l: Label) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 5)
	return l

func _bar(col: Color, w: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(w, 12)
	b.add_theme_stylebox_override("background", Style.box(Color(0, 0, 0, 0.55), 3, 0))
	b.add_theme_stylebox_override("fill", Style.box(col, 3, 0))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _ready() -> void:
	root = Control.new()
	root.theme = Style.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	over = Overlay.new()
	over.hud = self
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(over)

	var tb := VBoxContainer.new()
	tb.alignment = BoxContainer.ALIGNMENT_CENTER
	top = _shadow(Style.label("", 30))
	sub = _shadow(Style.label("", 16, Style.MUTED.lightened(0.3)))
	core = _bar(Style.ACCENT, 300)
	core.max_value = Catalog.CORE_HP
	for l in [top, sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tb.add_child(l)
	var cr := HBoxContainer.new()
	cr.alignment = BoxContainer.ALIGNMENT_CENTER
	cr.add_child(_shadow(Style.label("Generator", 14)))
	core.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cr.add_child(core)
	tb.add_child(cr)
	_place(tb, Control.PRESET_CENTER_TOP, Vector2(0, 14))

	var hb := VBoxContainer.new()
	res = _shadow(Style.label("", 17))
	hb.add_child(res)
	health = _bar(Color(0.45, 0.85, 0.5), 240)
	health.max_value = Catalog.PLAYER_HP
	hb.add_child(health)
	_place(hb, Control.PRESET_BOTTOM_LEFT, Vector2(22, -22))

	gun = _shadow(Style.label("", 24))
	gun.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(gun, Control.PRESET_BOTTOM_RIGHT, Vector2(-22, -18))

	team = _shadow(Style.label("", 15))
	team.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(team, Control.PRESET_TOP_RIGHT, Vector2(-22, 16))

	log_box = VBoxContainer.new()
	_place(log_box, Control.PRESET_TOP_LEFT, Vector2(22, 104))

	prompt = _shadow(Style.label("", 18))
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(prompt, Control.PRESET_CENTER, Vector2(0, 110))

	big = _shadow(Style.label("", 40))
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(big, Control.PRESET_CENTER, Vector2(0, -110))

	var bb := VBoxContainer.new()
	bar_info = _shadow(Style.label("", 17))
	bar_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bb.add_child(bar_info)
	bar = HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 4)
	bb.add_child(bar)
	for t in Catalog.BUILD_BAR:
		var l := Style.label(Catalog.THINGS[t].name.replace("Wandteil ", "Teil: "), 13)
		bar.add_child(l)
		chips.append(l)
	_place(bb, Control.PRESET_CENTER_BOTTOM, Vector2(0, -84))
	bb.visible = false

	_build_pause()
	game.message.connect(_message)
	game.stash_changed.connect(_stash)
	_stash()
	_message("W A S D laufen, Maus umsehen, E aufheben, B bauen, F1 Hilfe", Color(1, 0.9, 0.6), 14.0)

func _build_pause() -> void:
	pause = PanelContainer.new()
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 340
	v.add_theme_constant_override("separation", 10)
	pause.add_child(v)
	v.add_child(Style.label("Menü", 28, Style.ACCENT))
	v.add_child(Style.label("Das Spiel läuft weiter.", 14, Style.MUTED))
	if Net.online and game.is_server:
		var a := Style.label("Adresse im Heimnetz: %s, Port %d (UDP)" % [", ".join(Net.lan_addresses()), Net.port], 14)
		a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(a)
	v.add_child(Style.button("Weiterspielen", func(): _set_pause(false), true))
	v.add_child(Style.settings())
	v.add_child(Style.button("Verlassen", func(): main.leave()))
	_place(pause, Control.PRESET_CENTER, Vector2.ZERO)
	pause.mouse_filter = Control.MOUSE_FILTER_STOP
	pause.visible = false
	help = PanelContainer.new()
	help.add_child(Style.label("""W A S D  laufen     Umschalt  rennen     Leertaste  springen
Linke Maus  schießen, hacken, bauen     R  nachladen, Bauteil drehen
1 bis 7 oder Mausrad  Waffe wechseln     F  Taschenlampe
E  aufheben, Tor öffnen     X  Bauteil abreißen
B oder Q  Baumodus, Mausrad wählt das Bauteil
G  bereit (alle bereit: nächste Phase beginnt sofort)

Mit der Spitzhacke Bäume und Steinhaufen abbauen.
Auf beschädigte Wände geschlagen repariert sie, das kostet Material.
Gefundene Wandteile stehen frei oder werden an einer Wand angebracht.
Einen gefundenen Raketenturm im Baumodus aufstellen, er schießt von selbst.
Rohstoffe teilen sich alle, Waffen und Munition hat jeder selbst.""", 16))
	_place(help, Control.PRESET_CENTER, Vector2.ZERO)
	help.visible = false

func _set_pause(v: bool) -> void:
	pause.visible = v
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if v else Input.MOUSE_MODE_CAPTURED

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			_set_pause(not pause.visible)
			get_viewport().set_input_as_handled()
		elif e.keycode == KEY_F1:
			help.visible = not help.visible

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and pause and game and game.ready_to_play and not Net.args.has("bot"):
		_set_pause(true)

func _message(text: String, col: Color, secs := 5.0) -> void:
	var l := _shadow(Style.label(text, 17, col))
	log_box.add_child(l)
	if log_box.get_child_count() > 7:
		log_box.get_child(0).queue_free()
	var t := l.create_tween()
	t.tween_interval(secs)
	t.tween_property(l, "modulate:a", 0.0, 0.8)
	t.tween_callback(l.queue_free)

func _stash() -> void:
	var s := game.stash
	res.text = "Lager:  Stein %d   Holz %d   Schrott %d" % [s.get("stone", 0), s.get("wood", 0), s.get("scrap", 0)]
	var w: int = s.get("wall_a", 0) + s.get("wall_b", 0) + s.get("wall_c", 0) + s.get("wall_d", 0)
	if w > 0:
		res.text += "   Wandteile %d" % w
	if s.get("rocket", 0) > 0:
		res.text += "   Raketentürme %d" % s.rocket

func _process(_dt: float) -> void:
	over.queue_redraw()
	var p: Player = game.players.get(game.me)
	if not game.ready_to_play or p == null or p.cam == null:
		big.text = "Welt wird geladen …"
		return
	p.cam.fov = Cfg.fov
	var ready_n := 0
	for r in game.roster.values():
		ready_n += int(r.ready)
	var clock := "%d:%02d" % [int(ceilf(game.time_left)) / 60, int(ceilf(game.time_left)) % 60]
	big.text = ""
	match game.phase:
		Game.LOBBY:
			top.text = "Warteraum"
			sub.text = "Wartet auf Mitspieler. G drücken, wenn du bereit bist (%d von %d)" % [ready_n, game.roster.size()]
		Game.BUILD:
			top.text = clock
			sub.text = "bis zur ersten Welle"
		Game.PAUSE:
			top.text = clock
			sub.text = "bis Welle %d von %d" % [game.wave + 1, game.waves]
		Game.WAVE:
			top.text = "Welle %d von %d" % [game.wave, game.waves]
			sub.text = "Schützt den Generator. %d Gegner in Sicht" % game.aliens.size()
		Game.WON:
			top.text = "Gewonnen"
			big.text = "Die Basis steht noch!"
			sub.text = "Neue Runde in %s" % clock
		Game.LOST:
			top.text = "Verloren"
			big.text = "Die Basis ist gefallen"
			sub.text = "Neue Runde in %s" % clock
	if ready_n > 0 and game.phase in [Game.BUILD, Game.PAUSE]:
		sub.text += "   (sofort starten: %d von %d bereit)" % [ready_n, game.roster.size()]
	core.value = game.core_hp
	health.value = maxf(0, p.hp)
	if not p.alive():
		big.text = "Gefallen. Zurück in %d s" % ceili(-p.hp)
	var names := []
	for id in game.roster:
		var r: Dictionary = game.roster[id]
		var o: Player = game.players.get(id)
		var state := "" if o == null or o.alive() else "  (gefallen)"
		names.append("%s%s%s   %d" % ["✓ " if r.ready else "", r.name, state, r.kills])
	team.text = "\n".join(names)
	bar.get_parent().visible = p.building
	if p.building:
		gun.text = "Baumodus"
		var t := p.piece_type()
		for i in chips.size():
			var ct: String = Catalog.BUILD_BAR[i]
			var on := i == p.piece
			chips[i].add_theme_stylebox_override("normal", Style.box(Style.ACCENT if on else Style.PANEL, 4, 7))
			chips[i].add_theme_color_override("font_color", Color(0.1, 0.08, 0.04) if on else (Style.INK if p.affordable(ct) else Color(0.5, 0.5, 0.5)))
		var d: Dictionary = Catalog.THINGS[t]
		bar_info.text = "%s: %s, hält %d aus" % [d.name, Catalog.cost_text(d.cost), d.hp]
		if d.has("found") and d.has("wall"):
			bar_info.text += ", auf eine Wand gezielt wird es dort angebracht"
	else:
		var w := p.weapon()
		gun.text = Catalog.WEAPONS[w].name
		if w != "pick":
			gun.text += "\n%s / %d" % ["lädt nach" if p.reload_t > 0 else str(p.mag[w]), p.ammo[w]]
	prompt.text = _prompt(p)

func _prompt(p: Player) -> String:
	if not p.alive():
		return ""
	if p.building and p.spot.get("why", "") != "":
		return p.spot.why
	var t: Thing = p.look if is_instance_valid(p.look) else null
	if t == null:
		return ""
	match t.def.kind:
		"pickup":
			var amount := " x%d" % t.def.amount if Catalog.RES.has(t.def.gives) and t.def.amount > 1 else ""
			return "E  %s%s aufheben" % [t.def.name, amount]
		"node":
			return "%s: mit der Spitzhacke abbauen (%s)" % [t.def.name, Catalog.RES[t.def.gives]]
		"build":
			var s: String = t.def.name
			if t.def.has("door"):
				s = "E  Tor %s" % ("schließen" if t.open else "öffnen")
			if t.hp < t.def.hp:
				s += "   Spitzhacke repariert"
			return s + "   X abreißen"
	return ""
