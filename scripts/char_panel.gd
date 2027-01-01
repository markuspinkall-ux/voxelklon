class_name CharPanel
extends Control
## Charakter erstellen: Name, Figur, Hautton, Hut und Weste. Alle Listen kommen aus Figure.

signal closed
var look: Dictionary
var name_edit: LineEdit
var tag: Label
var big: Control
var doll: Node3D           # die große Figur
var angle := 0.0
var rows: VBoxContainer

func _ready() -> void:
	theme = Style.menu_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	look = Figure.clean(Cfg.look)
	var bg := TextureRect.new()
	bg.texture = load("res://ui/titel.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.self_modulate = Color(0.62, 0.6, 0.68)
	add_child(bg)
	big = stage(look, Vector2.ZERO)
	_half(big, 60, -46)
	big.mouse_default_cursor_shape = Control.CURSOR_DRAG
	big.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			angle += e.relative.x * 0.6
			doll.rotation_degrees.y = preview_yaw(look) + angle)
	add_child(big)
	doll = big.get_meta("figure")
	tag = _text("", 28, 26, 66)
	_text("Mit der Maus ziehen, um die Figur zu drehen", 14, -38, -12)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Color(Style.SEA, 0.93), 10, 22))
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.anchor_left = 0.485
	p.offset_right = -24
	p.offset_top = 14
	p.offset_bottom = -14
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	p.add_child(v)
	v.add_child(Style.label("Dein Name im Spiel, den sehen alle. Jeden Namen gibt es nur einmal.", 14, Style.MUTED))
	name_edit = LineEdit.new()
	name_edit.max_length = 16
	name_edit.text = Cfg.player_name if Cfg.player_name != "Spieler" else ""
	name_edit.placeholder_text = "Wie soll dein Charakter heißen?"
	name_edit.text_changed.connect(func(t): tag.text = t)
	tag.text = name_edit.text
	v.add_child(name_edit)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 7)
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(rows)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	for b in [Style.button("Speichern", _save, true), Style.button("Abbrechen", _close)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	_fill()

func _half(c: Control, top: float, bottom: float) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.anchor_right = 0.485
	c.offset_top = top
	c.offset_bottom = bottom

func _text(t: String, size_: int, from: float, to: float) -> Label:
	var l := Style.label(t, size_)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_half(l, from, to)
	if from < 0.0:
		l.anchor_top = 1.0
	else:
		l.anchor_bottom = 0.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _fill() -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	var models := ["pirate","captain","barbarian","dwarf","pirate_woman"]
	_tiles("Figur", "model", models, models.map(func(k): return Figure.MODELS[k].title))
	if look.model=="pirate_woman":return
	_swatches("Hautton", "tone", Figure.TONES, "wie\nModell")
	var hats := Figure.HATS.keys().filter(func(k): return k != "own" or not Figure.MODELS[look.model].own.is_empty())
	_tiles("Hut", "hat", hats, hats.map(func(k): return Figure.HATS[k]))
	if Figure.MODELS[look.model].has("torso"):
		_swatches("Weste", "vest", Figure.VESTS, "keine")

func choose(key: String, value) -> void:
	look[key] = value
	if key == "model":   # was zur neuen Figur nicht passt, fällt weg
		look = Figure.clean(look)
	var old := doll
	doll = Figure.build(look)
	doll.rotation_degrees.y = preview_yaw(look) + angle
	old.get_parent().add_child(doll)
	Figure.preview_idle(doll,look)
	big.set_meta("figure",doll)
	big.set_meta("model",look.model)
	old.get_parent().remove_child(old)
	old.queue_free()
	_fill()

func _row(title: String) -> HBoxContainer:
	rows.add_child(Style.label(title, 14, Style.MUTED))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	rows.add_child(h)
	return h

func _edge(c: Color, on: bool, round_: int) -> StyleBoxFlat:
	var s := Style.box(c, round_, 4)
	s.border_color = Style.GLOW if on else Color(Style.ACCENT, 0.35)
	s.set_border_width_all(4 if on else 1)
	return s

func _swatches(title: String, key: String, list: Array, first: String) -> void:
	var h := _row(title)
	for i in list.size():
		var b := Button.new()
		b.name = "%s_%d" % [key, i]
		b.custom_minimum_size = Vector2(44, 44)
		for s in ["normal", "hover", "pressed"]:
			var c: Color = list[i] if i > 0 else Style.SEA
			b.add_theme_stylebox_override(s, _edge(c.lightened(0.12) if s == "hover" else c, i == look[key], 22))
		if i == 0:
			b.text = first
			b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(choose.bind(key, i))
		h.add_child(b)

## Kacheln mit kleinen Ansichten der Figur
func _tiles(title: String, key: String, values: Array, names: Array) -> void:
	var h := _row(title)
	for i in values.size():
		var on: bool = values[i] == look[key]
		var b := Button.new()
		b.name = "%s_%s" % [key, values[i]]
		b.custom_minimum_size = Vector2(108, 122) if key=="model" else Vector2(132,122)
		for s in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, _edge(Color(0.16, 0.3, 0.38) if s == "hover" else Color(0.1, 0.2, 0.26), on, 8))
		b.pressed.connect(choose.bind(key, values[i]))
		h.add_child(b)
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 0)
		b.add_child(v)
		var d := look.duplicate()
		d[key] = values[i]
		v.add_child(stage(Figure.clean(d), Vector2(98,90) if key=="model" else Vector2(120,90), true, key=="model"))
		var l := Style.label(names[i], 12, Style.GLOW if on else Style.INK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)

func _save() -> void:
	Cfg.player_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Spieler"
	Cfg.look = look
	Cfg.save()
	_close()

func _close() -> void:
	closed.emit()
	queue_free()

## Eine Figur vor durchsichtigem Hintergrund: ganz auf einem Holzpodest oder nur der Kopf (face).
## Hut- und Profilbilder werden einmal gezeichnet; Modellauswahl-Kacheln sind animiert.
static func preview_yaw(look_:Dictionary)->float:
	# Anne's original rig faces +Z; the other four face -Z.
	return 0.0 if look_.model=="pirate_woman" else 180.0

static func stage(look_: Dictionary, size_: Vector2, face := false, animate_face := false) -> SubViewportContainer:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.custom_minimum_size = size_
	var view := SubViewport.new()
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.handle_input_locally = false
	box.add_child(view)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.8, 0.8, 0.95)
	we.environment.ambient_light_energy = 0.6
	view.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1, 0.9, 0.78)
	sun.rotation_degrees = Vector3(-35, 35, 0)
	sun.shadow_enabled = not face
	view.add_child(sun)
	var fill:=DirectionalLight3D.new()
	fill.light_color=Color(.83,.88,1.0)
	fill.light_energy=.45
	fill.rotation_degrees=Vector3(-18, -28, 0)
	view.add_child(fill)
	var f := Figure.build(look_)
	f.rotation_degrees.y = preview_yaw(look_)
	view.add_child(f)
	box.set_meta("figure", f)
	box.set_meta("model", look_.model)
	if not face or animate_face:
		Figure.preview_idle(f, look_)
	var cam := Camera3D.new()
	view.add_child(cam)
	if face:
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if animate_face else SubViewport.UPDATE_ONCE
		cam.fov = 20
		var head: Vector3 = f.basis * Figure.MODELS[look_.model].head
		cam.look_at_from_position(head + Vector3(-0.35, 0.0, 1.7), head - Vector3(0, 0.02, 0))
		return box
	cam.fov = 32
	cam.look_at_from_position(Vector3(0, 1.45, 5.3), Vector3(0, 1.02, 0))
	var base := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.95
	c.bottom_radius = 1.0
	c.height = 0.16
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://textures/ship_deck.jpg")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.6
	c.material = m
	base.mesh = c
	base.position.y = -0.08
	view.add_child(base)
	return box
