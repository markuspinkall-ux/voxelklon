class_name Hud
extends CanvasLayer
## Anzeige im Spiel: Werte, Schnellleiste, Inventar mit Rezeptliste, Bauleiste, Hinweise.

## Nach dem Rum: alles schwankt, verschwimmt und ist leicht doppelt zu sehen
const BLUR := "shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount = 1.0;
void fragment() {
	vec2 uv = SCREEN_UV + vec2(sin(TIME * 1.9 + SCREEN_UV.y * 5.0), cos(TIME * 1.5 + SCREEN_UV.x * 4.0)) * 0.012 * amount;
	vec2 twin = vec2(0.012 + 0.008 * sin(TIME * 1.3), 0.004) * amount;
	vec2 wide = vec2(SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, 1.0) * 0.016 * amount;
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 40; i++) {
		float a = float(i) * 2.39996;
		vec2 o = vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / 40.0) * wide;
		sum += texture(screen, uv + o + (i % 2 == 0 ? twin : -twin)).rgb;
	}
	COLOR = vec4(sum / 40.0, 1.0);
}"
var blur: ColorRect
var lens_spray: LensSpray

var game: Game
var main: Node
var root: Control
var over: Overlay
var top: Label
var goal: Label
var prompt: Label
var bars := {}
var hot: Array = []
var bar_box: Control
var build_box: PanelContainer
var test_box: PanelContainer
var test_info: Label
var build_cells: Array = []
var build_info: Label
var log_box: VBoxContainer
var chat_panel: PanelContainer
var chat_log: RichTextLabel
var chat_field: LineEdit
var chat_hint: Button
var chat_badge: Label
var status_panel: VBoxContainer
var hud_cursor := false
var chat_unread := 0
var chat_sent_at := -1000
var team: Label
var ship_box: PanelContainer
var ship_text: Label
var big: Label
var radar: Chart
var map: Chart
var sail_text: Label
var hull_bar: ProgressBar
var poker_panel:PokerPanel
var tavern_panel:TavernPanel
var admin_panel:AdminPanel
var admin_button:Button
var reset_button:Button
var reset_dialog:ConfirmationDialog
var admin_status:Label
var pause: PanelContainer
var pause_columns: BoxContainer
var help: PanelContainer
var crews: CrewPanel
var flag: FlagPanel
var sheet: MapSheet         # Schatzkarte
var board: Board           # Forum oder Verwaltung, solange sie offen sind
var crew_btn: Button
var forum_pause_btn: Button
var staff_pause_btn: Button
var bag: Control
var cells := {}          # Platznummer → Slot
var cursor: Control
var cursor_icon: TextureRect
var cursor_n: Label
var tip: Label
var recipe_btns: Array = []
var recipes: ScrollContainer
var craft_column: VBoxContainer
var equipment_column: VBoxContainer
var extra_bag: VBoxContainer
var equipment_stage: SubViewportContainer
var equipment_mode := false
var equipment_names: Array[Label] = []
var active_gear: Label
var gold_display: Label
var gold_panel: Control
var gear_panel: Control
var gear_icons: Array[TextureRect] = []
var gear_fallbacks: Array[Label] = []
var gear_marks: Array[Panel] = []
const PIRATE_HUD_PATH := "res://ui/pirate_hud.webp"
const QUICK_ART := "res://ui/pirate_quickbar.webp"
const STATUS_ART := "res://ui/pirate_status.webp"
var equipment_look := {}
var press_slot := -1
var press_at := 0
static var icons := {}

static func icon(n: String) -> Texture2D:
	if not icons.has(n):
		var p := "res://ui/icons/%s.png" % (n.trim_suffix("_salt") + "_full" if n.ends_with("_salt") else n)
		icons[n] = load(p) if ResourceLoader.exists(p) else null
	return icons[n]

class Slot extends PanelContainer:
	var pic := TextureRect.new()
	var num := Label.new()
	var item := ""
	var decorated := false
	var marked := false
	var mark_ready := false
	static var plain: StyleBoxFlat
	static var chosen: StyleBoxFlat

	func _init(side := 58.0) -> void:
		if plain == null:
			plain = Style.box(Color(0.09, 0.065, 0.04, 0.72), 5, 4)
			plain.border_color = Color(0.45, 0.33, 0.2, 0.9)
			plain.set_border_width_all(2)
			chosen = plain.duplicate()
			chosen.border_color = Style.GLOW
			chosen.set_border_width_all(3)
			chosen.bg_color = Color(0.2, 0.14, 0.07, 0.85)
		custom_minimum_size = Vector2(side, side)
		add_theme_stylebox_override("panel", plain)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pic)
		num.add_theme_font_size_override("font_size", 16)
		num.add_theme_color_override("font_outline_color", Color.BLACK)
		num.add_theme_constant_override("outline_size", 6)
		num.size_flags_horizontal = Control.SIZE_SHRINK_END
		num.size_flags_vertical = Control.SIZE_SHRINK_END
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(num)

	func put(s) -> void:
		item = s[0] if s != null else ""
		pic.texture = Hud.icon(item) if item != "" else null
		num.text = (Catalog.ITEMS.get(item, {}).get("name", item) if pic.texture == null else "") if s != null and s[1] == 1 else str(s[1]) if s != null and s[1] > 1 else ""

	func mark(on: bool) -> void:
		if decorated:
			if mark_ready and marked == on: return
			mark_ready = true
			marked = on
			var border := StyleBoxFlat.new()
			border.bg_color = Color(1.0, 0.75, 0.2, 0.10) if on else Color.TRANSPARENT
			border.border_color = Style.GLOW if on else Color.TRANSPARENT
			border.set_border_width_all(2)
			border.set_corner_radius_all(3)
			add_theme_stylebox_override("panel", border)
		else:
			add_theme_stylebox_override("panel", chosen if on else plain)

class Overlay extends Control:
	var hud: Hud
	func _draw() -> void:
		var p: Player = hud.game.players.get(hud.game.me)
		if p == null or p.cam == null:
			return
		var c := size / 2
		var fade:=clampf(hud.game.prank_screen_until-Time.get_ticks_msec()/1000.0,0.0,1.0)
		if fade>0.0:
			# A brief peripheral splat; it never blocks the crosshair or input.
			for i in 7:
				var pos:=Vector2(size.x*(.12+i*.039),size.y*(.15+.09*sin(i*2.7)))
				draw_circle(pos,9.0+float(i%3)*7.0,Color(.88,.87,.75,fade*.56),true,-1.0,true)
		if p.scope > 0.55:   # Blick durchs Fernglas: runder Ausschnitt, aussen schwarz
			var r := size.y * 0.46
			var w := size.length()
			draw_arc(c, r + w / 2.0, 0, TAU, 96, Color(0.02, 0.015, 0.01, clampf((p.scope - 0.55) * 4.0, 0, 1)), w)
			draw_arc(c, r, 0, TAU, 96, Color(0.55, 0.38, 0.16, p.scope), 5.0, true)
			return
		if p.alive() and not hud.bag.visible and not (hud.poker_panel and hud.poker_panel.visible):
			if p.cannon_aim >= 0:
				for d in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
					draw_line(c+d*8,c+d*28,Color(0,0,0,.8),4)
					draw_line(c+d*8,c+d*28,Color(.95,.94,.87),2)
			draw_circle(c, 4, Color(0, 0, 0, 0.45))
			draw_circle(c, 2.4, Color(1, 1, 1, 0.95))
			if p.hitmark > 0.0:
				for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
					draw_line(c + d * 8, c + d * 15, Color(1, 0.35, 0.25, p.hitmark), 3)
		if p.hurt > 0.0:
			var a := p.hurt_dir - PI / 2
			draw_arc(c, 150, a - 0.45, a + 0.45, 20, Color(1, 0.2, 0.15, p.hurt * 0.9), 12)
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.7, 0, 0, p.hurt * 0.16))
		if p.alive() and p.cam and hud.game.under(p.cam.global_position):
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.3, 0.4, 0.18))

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
	var foe := FoeBar.new()
	foe.game = game
	foe.set_anchors_preset(Control.PRESET_FULL_RECT)
	foe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(foe)
	blur = ColorRect.new()   # liegt unter allen Anzeigen, nur die Welt verschwimmt
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blur.visible = false
	var sh := Shader.new()
	sh.code = BLUR
	blur.material = ShaderMaterial.new()
	blur.material.shader = sh
	root.add_child(blur)
	root.move_child(blur, 0)
	lens_spray = LensSpray.new()
	lens_spray.name = "GischtAufKamera"
	lens_spray.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(lens_spray)
	root.move_child(lens_spray, 1) # above the world, below every HUD panel
	game.sea_splash.connect(lens_spray.splash)
	top = _text(14, Style.INK, Control.PRESET_TOP_LEFT, Vector2(22, 102))
	goal = _text(12, Style.GLOW, Control.PRESET_TOP_LEFT, Vector2(22, 132))
	team = _text(12, Style.MUTED, Control.PRESET_TOP_RIGHT, Vector2(-22, 14))
	team.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	team.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	prompt = _text(18, Style.INK, Control.PRESET_CENTER, Vector2(0, 46))
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	big = _text(34, Style.GLOW, Control.PRESET_CENTER, Vector2(0, -150))
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.grow_horizontal = Control.GROW_DIRECTION_BOTH
	big.grow_vertical = Control.GROW_DIRECTION_BOTH
	radar = Chart.new()
	radar.game = game
	radar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	radar.offset_left = -231
	radar.offset_top = -285
	radar.offset_right = -13
	radar.offset_bottom = -13
	radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar.visible = false
	root.add_child(radar)
	sail_text = _text(12, Style.INK, Control.PRESET_BOTTOM_RIGHT, Vector2(-18, -299))
	sail_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sail_text.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	sail_text.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hull_bar = ProgressBar.new()
	hull_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hull_bar.offset_left = -213
	hull_bar.offset_right = -18
	hull_bar.offset_top = -296
	hull_bar.offset_bottom = -286
	hull_bar.max_value = Battle.HULL
	hull_bar.show_percentage = false
	hull_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hull_bar.add_theme_stylebox_override("background", Style.box(Color(0,0,0,0.65),4,0))
	hull_bar.add_theme_stylebox_override("fill", Style.box(Color(0.75,0.28,0.15),4,0))
	hull_bar.visible = false
	root.add_child(hull_bar)
	_values()
	_hotbar()
	log_box = VBoxContainer.new()
	log_box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	log_box.position = Vector2(22, 0)
	log_box.offset_top = -60
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(log_box)
	_build_bar()
	_ship_panel()
	_bag()
	_menus()
	_make_chat()
	root.resized.connect(_fit_hud)
	_fit_hud()
	poker_panel=PokerPanel.new()
	poker_panel.hud=self
	root.add_child(poker_panel)
	tavern_panel=TavernPanel.new()
	tavern_panel.hud=self
	root.add_child(tavern_panel)
	game.inv_changed.connect(tavern_panel.update_balance)
	game.poker_changed.connect(_poker_changed)
	_poker_changed()
	game.chat_changed.connect(_refresh_chat)
	game.message.connect(say)
	game.got.connect(func(item, n): say("+%d %s" % [n, Catalog.ITEMS[item].name], Color(0.92, 0.88, 0.72)))
	game.inv_changed.connect(refresh)
	refresh()

func _text(size: int, c: Color, preset: int, at: Vector2) -> Label:
	var l := Style.label("", size, c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.set_anchors_and_offsets_preset(preset)
	l.offset_left += at.x
	l.offset_right += at.x
	l.offset_top += at.y
	l.offset_bottom += at.y
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l

func _values() -> void:
	status_panel = VBoxContainer.new()
	var v := status_panel
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	v.offset_left = 14
	v.offset_top = -268
	v.offset_right = 214
	v.offset_bottom = -10
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.alignment = BoxContainer.ALIGNMENT_END
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_hint = Button.new()
	chat_hint.name = "WeltchatKnopf"
	chat_hint.mouse_entered.connect(func(): chat_hint.modulate = Color(1.13,1.08,1.0))
	chat_hint.mouse_exited.connect(func(): chat_hint.modulate = Color.WHITE)
	chat_hint.custom_minimum_size = Vector2(200, 61)
	chat_hint.focus_mode = Control.FOCUS_NONE
	chat_hint.tooltip_text = "Weltchat öffnen (T) · Alt halten für Mauszeiger"
	chat_hint.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	chat_hint.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	chat_hint.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	chat_hint.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	chat_hint.pressed.connect(func(): _open_chat(not chat_panel.visible))
	chat_hint.visible = Net.online
	_hud_art(chat_hint, Rect2(26, 442, 231, 79), Rect2(0, 0, 200, 60), STATUS_ART)
	chat_badge = Style.label("", 11, Color.WHITE)
	chat_badge.position = Vector2(157, 2)
	chat_badge.size = Vector2(39, 20)
	chat_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chat_badge.add_theme_stylebox_override("normal", Style.box(Color(0.55,0.18,0.09,0.96),5,1))
	chat_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_badge.hide()
	chat_hint.add_child(chat_badge)
	v.add_child(chat_hint)
	for e in [["hp", 534, Color("#bb4436")], ["hunger", 601, Color("#d3a542")], ["thirst", 669, Color("#489ac1")]]:
		var row := Control.new()
		row.custom_minimum_size = Vector2(200, 56)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud_art(row, Rect2(25,int(e[1]),231,66), Rect2(0,0,200,56), STATUS_ART)
		var bar := ProgressBar.new()
		# The artwork's inner track is about 122 x 13 logical pixels.
		# Disable percentage text and replace the large default style *before*
		# sizing the bar, otherwise its initial font minimum keeps it too tall.
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
		bar.add_theme_stylebox_override("fill", Style.box(e[2], 2, 0))
		row.add_child(bar)
		bar.position = Vector2(59, 24)
		bar.size = Vector2(117, 10)
		v.add_child(row)
		bars[e[0]] = bar
	# Air is only visible when diving; it gets its own compact line.
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(200, 20)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(Style.label("Luft", 12))
	var air := ProgressBar.new()
	air.custom_minimum_size = Vector2(145, 12)
	air.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	air.show_percentage = false
	air.mouse_filter = Control.MOUSE_FILTER_IGNORE
	air.add_theme_stylebox_override("background", Style.box(Color(0,0,0,0.65),3,0))
	air.add_theme_stylebox_override("fill", Style.box(Color("#a7dcec"),3,0))
	row.add_child(air)
	v.add_child(row)
	bars.air = air
	row.hide()
	root.add_child(v)

func _hotbar() -> void:
	bar_box = Control.new()
	bar_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_box.size = Vector2(570, 86)
	root.add_child(bar_box)
	_hud_art(bar_box, Rect2(66,550,1214,188), Rect2(0,0,570,86), QUICK_ART)
	# The supplied first cell is pre-highlighted. Replace its interior by the
	# neutral second cell, and hide baked number badges (1–4 belong to gear).
	_hud_art(bar_box, Rect2(232,588,122,118),Rect2((106.0-66)*570/1214,(588.0-550)*86/188,122.0*570/1214,118.0*86/188),QUICK_ART)
	for i in Inv.BAR:
		var x := 165.0 + 126.5 * i
		var cell := Slot.new(45)
		cell.decorated = true
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.position = Vector2((x-66)*570/1214-24,24)
		cell.size = Vector2(48,45)
		cell.mark(false)
		bar_box.add_child(cell)
		hot.append(cell)
		var badge := Panel.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.position = Vector2((120.0+126.5*i-66)*570/1214-8,16)
		badge.size = Vector2(16,16)
		var metal := StyleBoxFlat.new()
		metal.bg_color = Color("#34241a")
		metal.border_color = Color("#a98750")
		metal.set_corner_radius_all(8)
		metal.set_border_width_all(1)
		badge.add_theme_stylebox_override("panel",metal)
		bar_box.add_child(badge)
	active_gear = Style.label("",12,Style.GLOW)
	active_gear.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	active_gear.grow_horizontal=Control.GROW_DIRECTION_BOTH
	active_gear.grow_vertical=Control.GROW_DIRECTION_BEGIN
	active_gear.offset_bottom=-219
	active_gear.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	active_gear.mouse_filter=Control.MOUSE_FILTER_IGNORE
	root.add_child(active_gear)
	# The supplied artwork is kept intact; atlas regions isolate its two panels.
	gold_panel = Control.new()
	gold_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_panel.position = Vector2(17, 10)
	gold_panel.size = Vector2(230, 88)
	root.add_child(gold_panel)
	_hud_art(gold_panel, Rect2(29, 29, 388, 150), Rect2(Vector2.ZERO, gold_panel.size))
	gold_display = Label.new()
	gold_display.position = Vector2(84, 28)
	gold_display.size = Vector2(131, 39)
	gold_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gold_display.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gold_display.add_theme_color_override("font_color", Color("#40281a"))
	gold_display.add_theme_color_override("font_outline_color", Color.TRANSPARENT)
	gold_display.add_theme_constant_override("outline_size", 0)
	gold_display.add_theme_font_size_override("font_size", 23)
	gold_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_display.text = "0"
	gold_panel.add_child(gold_display)
	gear_panel = Control.new()
	gear_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	gear_panel.offset_left = -212
	gear_panel.offset_right = 212
	gear_panel.offset_top = -126
	gear_panel.offset_bottom = -5
	root.add_child(gear_panel)
	_hud_art(gear_panel, Rect2(272, 502, 800, 244), Rect2(Vector2.ZERO, Vector2(424, 121)))
	# Source-space slot centers, excluding the printed number badges.
	for x in [380.0, 546.0, 797.0, 962.0]:
		var center := Vector2((x - 272.0) * 424.0 / 800.0, 64.0)
		var mark := Panel.new()
		mark.position = center - Vector2(33, 30)
		mark.size = Vector2(66, 60)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var border := StyleBoxFlat.new()
		border.bg_color = Color(1.0, 0.72, 0.2, 0.10)
		border.border_color = Style.GLOW
		border.set_border_width_all(2)
		border.set_corner_radius_all(4)
		mark.add_theme_stylebox_override("panel", border)
		mark.hide()
		gear_panel.add_child(mark)
		gear_marks.append(mark)
		var pic := TextureRect.new()
		pic.position = center - Vector2(29, 26)
		pic.size = Vector2(58, 52)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gear_panel.add_child(pic)
		gear_icons.append(pic)
		var fallback := Style.label("", 10)
		fallback.position = center - Vector2(29, 23)
		fallback.size = Vector2(58, 46)
		fallback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gear_panel.add_child(fallback)
		gear_fallbacks.append(fallback)

func _hud_art(parent: Control, region: Rect2, target: Rect2, path := PIRATE_HUD_PATH) -> void:
	var atlas := AtlasTexture.new()
	atlas.atlas = load(path)
	atlas.region = region
	atlas.filter_clip = true
	var picture := TextureRect.new()
	picture.texture = atlas
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = target.position
	picture.size = target.size
	parent.add_child(picture)

func _fit_hud() -> void:
	var available := maxf(120.0, root.size.x - 476.0)
	var factor := minf(1.0, available / 570.0)
	var gear_factor := minf(1.0, available / 424.0)
	var gear_height := 121.0 * gear_factor
	# The quickbar stays at the bottom. Gear docks to its top rim, with only
	# the transparent/artwork margins overlapping (never the item cells).
	var quick_bottom := -8.0
	var quick_top := quick_bottom - 86.0 * factor
	var seam := 8.0 * minf(factor, gear_factor)
	bar_box.scale = Vector2.ONE * factor
	bar_box.offset_left = -285.0 * factor
	bar_box.offset_right = bar_box.offset_left + 570.0
	bar_box.offset_top = quick_top
	bar_box.offset_bottom = bar_box.offset_top + 86.0
	var gear_bottom := quick_top + seam
	gear_panel.scale = Vector2.ONE * gear_factor
	gear_panel.offset_left = -212.0 * gear_factor
	gear_panel.offset_right = gear_panel.offset_left + 424.0
	gear_panel.offset_top = gear_bottom - gear_height
	gear_panel.offset_bottom = gear_panel.offset_top + 121.0
	active_gear.offset_bottom = (gear_panel.offset_top if gear_panel.visible else quick_top) - 4.0
	# At exceptionally small logical viewports keep the status column usable.
	var status_scale := minf(1.0, root.size.y / 576.0)
	status_panel.scale = Vector2.ONE * status_scale
	status_panel.offset_top = -10.0 - 258.0 * status_scale
	status_panel.offset_bottom = status_panel.offset_top + 258.0
	_fit_chat()

func _fit_chat() -> void:
	if not is_instance_valid(chat_panel) or not is_instance_valid(chat_hint):
		return
	# The VBox moves its button when the underwater air row appears.
	# Follow the actual button rectangle, rather than a fixed HUD offset.
	var origin := root.get_global_rect().position
	var button := chat_hint.get_global_rect()
	var left := button.position.x - origin.x
	var bottom := button.position.y - origin.y - 4.0
	var ceiling := 8.0
	for control in [gold_panel, top, goal, admin_status]:
		if is_instance_valid(control) and control.visible:
			ceiling = maxf(ceiling, control.get_global_rect().end.y - origin.y + 6.0)
	var room := maxf(1.0, bottom - ceiling)
	var width := minf(350.0, root.size.x - left - 12.0)
	chat_panel.size = Vector2(width, maxf(145.0, minf(258.0, room)))
	var fit := minf(1.0, minf(room / chat_panel.size.y, width / chat_panel.size.x))
	chat_panel.scale = Vector2.ONE * fit
	chat_panel.position = Vector2(left, bottom - chat_panel.size.y * fit)

func _refresh_gear() -> void:
	for i in Inv.GEAR_COUNT:
		var item := game.bag.item_at(Inv.EQUIP + i)
		gear_icons[i].texture = icon(item) if item != "" else null
		gear_fallbacks[i].text = Catalog.ITEMS.get(item, {}).get("name", item) if item != "" and gear_icons[i].texture == null else ""
	var amount := str(game.bag.gold)
	gold_display.text = amount
	gold_display.add_theme_font_size_override("font_size", mini(23, floori(155.0 / maxi(1, amount.length()))))

func _build_bar() -> void:
	build_box = PanelContainer.new()
	build_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	build_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	build_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	build_box.offset_bottom = -105
	build_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for t in Catalog.BUILD_BAR:
		if build_cells.size() == 6:
			h = HBoxContainer.new()
			h.alignment = BoxContainer.ALIGNMENT_CENTER
			v.add_child(h)
		var s := Slot.new(68)
		s.pic.texture = icon("h_floor" if t=="h_pier" else t)
		if t in ["h_pier","h_palisade","h_palisade_gate"]:
			s.num.text = {"h_pier":"P · Steg","h_palisade":"Z · Zaun","h_palisade_gate":"H · Tor"}[t]
			s.num.add_theme_font_size_override("font_size",12)
		h.add_child(s)
		build_cells.append(s)
	var tool := Slot.new(68)
	tool.pic.texture = icon("abriss")
	h.add_child(tool)
	build_cells.append(tool)
	build_info = Style.label("", 13)
	build_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	build_info.custom_minimum_size.x = 450
	build_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(build_info)
	build_box.add_child(v)
	root.add_child(build_box)
	test_box=PanelContainer.new()
	test_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	test_box.grow_horizontal=Control.GROW_DIRECTION_BOTH
	test_box.grow_vertical=Control.GROW_DIRECTION_BEGIN
	test_box.offset_bottom=-105
	test_box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	test_info=Style.label("",15)
	test_info.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	test_box.add_child(test_info)
	root.add_child(test_box)
	test_box.hide()

func _ship_panel() -> void:
	ship_box = PanelContainer.new()
	ship_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	ship_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ship_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	ship_box.offset_right = -22
	ship_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ship_text = Style.label("", 16)
	ship_box.add_child(ship_text)
	root.add_child(ship_box)

# --- Inventar ---------------------------------------------------------------------

func _bag() -> void:
	bag = Control.new()
	bag.set_anchors_preset(Control.PRESET_FULL_RECT)
	bag.visible = false
	root.add_child(bag)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e):
		# Neben das Fenster geklickt: was am Zeiger hängt, fällt auf den Boden
		if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			game.srv_inv.rpc_id(1, "dropall" if e.button_index == MOUSE_BUTTON_LEFT else "drop", Inv.HAND))
	bag.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 26)
	panel.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	store_box = VBoxContainer.new()   # nur an der Vorratskiste zu sehen
	store_box.add_theme_constant_override("separation", 8)
	store_title = Style.label("Vorratskiste", 20, Style.GLOW)
	store_box.add_child(store_title)
	store_grid = GridContainer.new()
	store_grid.columns = 9
	for i in Crate.BRINE_SLOTS:
		var s := Slot.new()
		s.gui_input.connect(_store_input.bind(i))
		s.mouse_entered.connect(func(): _tip(s.item))
		s.mouse_exited.connect(func(): _tip(""))
		store_grid.add_child(s)
		store_cells.append(s)
	store_box.add_child(store_grid)
	store_box.visible = false
	left.add_child(store_box)
	left.add_child(Style.label("Rucksack", 20, Style.GLOW))
	left.add_child(_grid(Inv.BAR, Inv.PACK - Inv.BAR, 9))
	extra_bag=VBoxContainer.new()
	extra_bag.add_child(Style.label("Lederrucksack (+10)",16,Style.GLOW))
	extra_bag.add_child(_grid(Inv.EXTRA,Inv.EXTRA_COUNT,10,49.0))
	left.add_child(extra_bag)
	extra_bag.hide()
	left.add_child(Style.label("Schnellleiste", 16, Style.MUTED))
	left.add_child(_grid(0, Inv.BAR, 9))
	tip = Style.label("", 15, Style.MUTED)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.set_anchors_preset(Control.PRESET_FULL_RECT)
	var room := Control.new()   # fester Platz für zwei Zeilen, sonst ändert der Text die Fenstergröße
	room.custom_minimum_size.y = 46
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.add_child(tip)
	left.add_child(room)
	_tip("")
	var right := VBoxContainer.new()
	craft_column=right
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	right.add_child(Style.label("Herstellen", 20, Style.GLOW))
	recipes = ScrollContainer.new()
	recipes.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	recipes.custom_minimum_size = Vector2(486, 520)
	right.add_child(recipes)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	recipes.add_child(rows)
	for i in Catalog.RECIPES.size():
		rows.add_child(_recipe(i))
	right.add_child(Style.label("Klick: einmal herstellen, Umschalt und Klick: so viele wie möglich", 14, Style.MUTED))
	equipment_column=VBoxContainer.new()
	equipment_column.custom_minimum_size.x=420
	equipment_column.add_theme_constant_override("separation",8)
	cols.add_child(equipment_column)
	equipment_column.add_child(Style.label("Ausrüstung",24,Style.GLOW))
	var gear_row:=HBoxContainer.new()
	gear_row.alignment=BoxContainer.ALIGNMENT_CENTER
	equipment_column.add_child(gear_row)
	var left_gear:=VBoxContainer.new()
	var right_gear:=VBoxContainer.new()
	left_gear.alignment=BoxContainer.ALIGNMENT_CENTER
	right_gear.alignment=BoxContainer.ALIGNMENT_CENTER
	gear_row.add_child(left_gear)
	var preview:=VBoxContainer.new()
	preview.name="CharacterPreview"
	gear_row.add_child(preview)
	gear_row.add_child(right_gear)
	for i in 4:
		var col:=left_gear if i<2 else right_gear
		var heading := HBoxContainer.new()
		heading.alignment = BoxContainer.ALIGNMENT_CENTER
		heading.add_theme_constant_override("separation",5)
		col.add_child(heading)
		var cap := PanelContainer.new()
		cap.name = "GearKey%d" % (i+1)
		cap.custom_minimum_size = Vector2(26,26)
		var face := Style.box(Color(0.18,0.12,0.08),4,2)
		face.border_color = Style.GLOW
		face.set_border_width_all(1)
		face.border_width_bottom = 3
		cap.add_theme_stylebox_override("panel",face)
		heading.add_child(cap)
		var digit := Style.label(str(i+1),16,Style.GLOW)
		digit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		digit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cap.add_child(digit)
		heading.add_child(Style.label(Inv.EQUIP_NAMES[i],15,Style.MUTED))
		col.add_child(_grid(Inv.EQUIP+i,1,1))
		var l:=Style.label("Leer",15)
		equipment_names.append(l)
		col.add_child(l)
	var backpack_row:=HBoxContainer.new()
	backpack_row.alignment=BoxContainer.ALIGNMENT_CENTER
	backpack_row.add_child(Style.label("Rucksack (+10 Plätze)",15,Style.GLOW))
	backpack_row.add_child(_grid(Inv.BACKPACK,1,1))
	equipment_column.add_child(backpack_row)
	var info:=Style.label("Ein Item aus dem Rucksack auf den passenden Platz ziehen oder Umschalt + Klick zum Ausrüsten.
1–2: Waffen · 3–4: Werkzeuge (auch Nummernblock).
Mausrad: Schnellleiste.
C oder Esc: zurück",15,Style.MUTED)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	equipment_column.add_child(info)
	equipment_column.visible=false
	cursor = Control.new()
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag.add_child(cursor)
	cursor_icon = TextureRect.new()
	cursor_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cursor_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cursor_icon.size = Vector2(54, 54)
	cursor_icon.position = Vector2(-27, -27)
	cursor_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.add_child(cursor_icon)
	cursor_n = Style.label("", 16)
	cursor_n.position = Vector2(10, 6)
	cursor_n.add_theme_color_override("font_outline_color", Color.BLACK)
	cursor_n.add_theme_constant_override("outline_size", 6)
	cursor.add_child(cursor_n)

## Zeile der Rezeptliste: Bild, Name und je Rohstoff, wie viel man hat und braucht
func _recipe(i: int) -> Button:
	var r: Dictionary = Catalog.RECIPES[i]
	var b := Button.new()
	b.custom_minimum_size = Vector2(470, 58)
	b.focus_mode = Control.FOCUS_NONE
	b.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			game.srv_inv.rpc_id(1, "craftall" if e.shift_pressed else "craft", i))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	row.add_theme_constant_override("separation", 12)
	b.add_child(row)
	row.add_child(_pic(r.out, 44))
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	col.add_child(Style.label(Catalog.ITEMS[r.out].name + (" (%d)" % r.n if r.has("n") else "") + (", am %s" % Catalog.THINGS[r.at].name if r.has("at") else ""), 18))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	col.add_child(line)
	var nums := {}
	for k in r.need:
		line.add_child(_pic(k, 24))
		var l := Style.label("", 14)
		line.add_child(l)
		nums[k] = l
	for c in b.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	recipe_btns.append([b, r.need, nums, r.get("at", "")])
	return b

func _pic(item: String, side: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon(item)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(side, side)
	return t

func _grid(from: int, n: int, columns: int, side := 58.0) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	for i in range(from, from + n):
		var s := Slot.new(side)
		s.gui_input.connect(_slot_input.bind(i))
		s.mouse_entered.connect(func(): _tip(s.item))
		s.mouse_exited.connect(func(): _tip(""))
		g.add_child(s)
		cells[i] = s
	return g

func _tip(item: String) -> void:
	if item == "":
		tip.add_theme_color_override("font_color",Style.MUTED)
		tip.text = "Links: nehmen und ablegen, Rechts: Hälfte oder ein Stück, Umschalt: verschieben"
		return
	var d: Dictionary = Catalog.ITEMS[item]
	tip.text = d.name
	if Catalog.WEAPON_STATS.has(item):
		var w:Dictionary=Catalog.WEAPON_STATS[item]
		tip.text += " · %s · Schaden %d–%d · Krit. %d%% (+%d%%)" % [w.rarity,int(w.min),int(w.max),roundi(w.crit*100),roundi(w.bonus*100)]
		if item in ["spear","saber","crystal_sword"]:tip.text += " · %.1f Angriffe/s" % (1.0/float(w.cooldown))
		else:tip.text += " · Nachladen"
		tip.add_theme_color_override("font_color",w.color)
	else:tip.add_theme_color_override("font_color",Style.MUTED)
	if item == "crab_pot":tip.text += ": im Flachwasser auslegen; nach einem Spieltag 75 % Fangchance (1–6 Krabben)."
	if item == "spike_trap":tip.text += ": 20 Schaden alle 3 s. Eigene Crew ist sicher. Auf Land platzieren."
	if item == "leather_backpack":tip.text += ": im Charakterfenster ausrüsten (+10 Plätze). Vor dem Ablegen Zusatzplätze leeren."
	if d.has("food"):
		tip.text += ", Hunger +%d, Durst +%d (in der Hand: Rechtsklick)" % [d.food[0], d.food[1]]
	if item == "clay":
		tip.text += ": in die Hand nehmen und eine Holzwand oder Lücke am Haus anklicken"

var store_box: VBoxContainer
var store_title: Label
var store_grid: GridContainer
var store_type:="box"
var store_nr := 0        # welche Kiste offen ist, siehe Player.opened

## Etwas in die offene Kiste legen oder herausnehmen
func _store(op: String, i: int) -> void:
	if store_nr == 0:
		game.battle.srv_store.rpc_id(1, op, i)
	else:
		game.srv_box.rpc_id(1, store_nr, op, i)

## Fächer der offenen Kiste, null: sie ist weg oder zu weit entfernt
func _store_slots(p: Player):
	if store_nr > 0:
		var t: Thing = game.things.get(store_nr)
		return t.data if t and not game.aboard(p.peer) and p.position.distance_to(t.position) < 4.5 else null
	if not game.aboard(p.peer):
		return null
	if store_nr == 0:
		return game.big.data.get("store", [])
	var k := Crate.find(game.big, -store_nr)
	return game.big.data.boxes[k][3] if k >= 0 else null

var store_cells: Array[Slot] = []

func _store_input(e: InputEvent, i: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_store("out" if e.shift_pressed else "swap", i)

## Am Schmelzofen beginnt die Liste mit dem, was nur dort geht
func open_furnace() -> void:
	_equipment_view(false)
	open_bag(true)
	await get_tree().process_frame
	recipes.ensure_control_visible(recipe_btns.back()[0])

func open_store(nr := 0) -> void:
	_equipment_view(false)
	store_nr = nr
	var type:="box"
	if nr>0 and game.things.has(nr):
		type=game.things[nr].type
	elif nr<0 and game.big:
		var k:=Crate.find(game.big,-nr)
		if k>=0:type=Crate.kind(game.big.data.boxes[k])
	store_type=type
	var brine:=type==Crate.BRINE
	store_title.text = "Kajütenofen – Holz | Rohkost | Gebraten" if type==Crate.STOVE else "Salzlakefass – 20 Plätze, nur Lebensmittel" if brine else ("Vorratskiste" if nr==0 else "Holzkiste")
	store_grid.columns=3 if type==Crate.STOVE else 10 if brine else 9
	for i in store_cells.size():
		store_cells[i].visible=i<Crate.capacity(type)
	store_box.visible = true
	open_bag(true)

func _slot_input(e: InputEvent, i: int) -> void:
	if not e is InputEventMouseButton or not e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if e.pressed:
		if e.shift_pressed and e.button_index == MOUSE_BUTTON_LEFT:
			if store_box.visible:
				_store("in", i)
			elif equipment_mode:
				game.srv_inv.rpc_id(1,"equip",i)
			else:
				game.srv_inv.rpc_id(1, "quick", i)
			return
		press_slot = i if game.bag.slots[Inv.HAND] == null else -1
		press_at = Time.get_ticks_msec()
		game.srv_inv.rpc_id(1, "left" if e.button_index == MOUSE_BUTTON_LEFT else "right", i)
	elif press_slot >= 0:
		# Losgelassen über einem anderen Platz: Ziehen und Ablegen
		var to := _slot_at(cells[i].global_position + e.position)
		if to >= 0 and to != press_slot:
			game.srv_inv.rpc_id(1, "left", to)
		press_slot = -1

func _slot_at(p: Vector2) -> int:
	for i in cells:
		if cells[i].is_visible_in_tree() and cells[i].get_global_rect().has_point(p):
			return i
	return -1

func refresh() -> void:
	var b := game.bag
	_refresh_gear()
	if is_instance_valid(extra_bag):extra_bag.visible=b.has_backpack()
	if is_instance_valid(equipment_stage):Figure.set_backpack(equipment_stage.get_meta("figure"),equipment_look,b.has_backpack())
	for i in hot.size():
		hot[i].put(b.slots[i])
	for i in cells:
		cells[i].put(b.slots[i])
	for i in equipment_names.size():
		var item:=b.item_at(Inv.EQUIP+i)
		equipment_names[i].text=Catalog.ITEMS[item].name if item!="" else "Leer"
	var h = b.slots[Inv.HAND]
	cursor_icon.texture = icon(h[0]) if h != null else null
	cursor_n.text = str(h[1]) if h != null and h[1] > 1 else ""
	for e in recipe_btns:
		for k in e[1]:
			var have := b.material_count(k)
			var dry: bool = k == "bucket_full" and have == 0 and b.count("bucket") > 0
			e[2][k].text = "%d/%d %s%s  " % [have, e[1][k], "Eimer Wasser (süß oder salzig)" if k == "bucket_full" else Catalog.ITEMS[k].name, ", erst mit Wasser füllen" if dry else ""]
			e[2][k].add_theme_color_override("font_color", Color(0.62, 0.9, 0.5) if have >= e[1][k] else Color(1, 0.55, 0.42))
		var can: bool = b.has_all(e[1]) and (e[3] == "" or game.beside(game.me, e[3]))
		e[0].modulate.a = 1.0 if can else 0.62
		if can:
			e[0].add_theme_stylebox_override("normal", Style.edged(Color(0.27, 0.19, 0.09), Style.GLOW))
		else:
			e[0].remove_theme_stylebox_override("normal")

func _equipment_view(on:bool) -> void:
	equipment_mode=on
	craft_column.visible=not on
	equipment_column.visible=on
	if on:
		store_box.visible=false
		var p:=_me()
		var look:=Figure.clean(p.figure if p else Cfg.look)
		if equipment_stage==null or equipment_look!=look:
			if is_instance_valid(equipment_stage):
				equipment_stage.queue_free()
			equipment_look=look.duplicate(true)
			equipment_stage=CharPanel.stage(look,Vector2(220,310))
			equipment_stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
			equipment_column.find_child("CharacterPreview",true,false).add_child(equipment_stage)
	refresh()

func open_bag(on: bool) -> void:
	if bag.visible == on:
		return
	bag.visible = on
	if not on:
		_equipment_view(false)
		store_box.visible = false
		game.srv_inv.rpc_id(1, "close", 0)
	_mouse()

func _mouse() -> void:
	if game.entry_pending:
		return
	var free := (tavern_panel!=null and tavern_panel.visible) or (poker_panel!=null and poker_panel.visible) or (admin_panel!=null and admin_panel.visible) or bag.visible or pause.visible or crews.visible or flag.visible or help.visible or board != null or (chat_panel != null and chat_panel.visible) or hud_cursor
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED

# --- Pause und Hilfe -----------------------------------------------------------------

const HELP := """Pirates Bar: E am Tresen öffnet den Getränkedialog bei Martha. E am Tisch setzt dich hin, E steht wieder auf. Am Pokertisch wählst du einen Goldeinsatz und lädst 2–4 Mitspieler ein. Mit Aufgeben verfällt der Einsatz.

T   Weltchat öffnen (Enter sendet, Esc schließt); Alt halten für Mauszeiger und Chat-Schaltfläche

Ihr seid auf einer einsamen Insel gestrandet. Baut den Einmaster aus der Blaupause und segelt zu den 30 unbewohnten Inseln ringsum.

W A S D, Umschalt, Leertaste   laufen, rennen, springen, im Wasser auftauchen
Strg   abtauchen. Unter Wasser schwimmst du dahin, wohin du schaust
Linke Maustaste   schlagen, ernten, stechen, schießen, bauen
Rechte Maustaste   essen und trinken, was du in der Hand hast, durchs Fernglas schauen, Schatzkarte ansehen
E   aufheben, benutzen, braten, am Schiff bauen
Rote Linie auf dem Meer   Seemonster-Zone. Hinein geht es nur mit Kanonen, J sagt ja, N nein
Tab oder I   Rucksack und Handwerk
C   Ausrüstung (zwei Waffen, zwei Werkzeuge)
1–2   Ausgerüstete Waffen, 3–4   Ausgerüstete Werkzeuge (auch Nummernblock); leere und nicht belegte Zahlentasten ohne Funktion
Mausrad   Schnellleiste (außer im Baumodus)
Q   Gegenstand fallen lassen,   M   Seekarte, sobald du einmal geschlafen hast oder der Einmaster fertig ist
B   Hausbau. 1 bis 9 wählt das Teil, Mausrad dreht in 15°-Schritten, R um 90°. V: kostenloser Testbau (Solo/Admin), K: Baustil, Bild auf/ab: Höhe, X: Testteil entfernen. Schau eine Lücke in Wand, Boden oder Dach an: Das Teil passt sich in der Größe an. Hohe und halbhohe Steinwände (8 und 9) verstärken Holzwände. P wählt den Bootssteg. Taste 0 reißt ab und gibt alle Rohstoffe zurück
F1   Hilfe,   Esc   Pause

1. Gras und Bambus schlagen, Steine und Treibholz aufheben.
2. Aus Gras wird Seil. Mit Stein, Seil und Bambus entsteht der Speer, aus 5 Holz und einem Seil das Fischerboot.
3. Zwei Steine, Seil und Bambus ergeben die Spitzhacke. Damit gibt es Holz und Feuerstein.
4. Drei Holz und ein Feuerstein ergeben ein Lagerfeuer. Krabben brauchen darauf 10 Sekunden.
5. Einen Tisch aufstellen und die Blaupause darauf ausbreiten. Ohne ihn gibt es kein Schiff.
6. Mit der Blaupause in der Hand am Strand den Bauplatz abstecken und Material bringen.
7. Auf dem Achterdeck übernimmt E das Steuer: W schneller, S langsamer, A und D lenken. Nochmal E lässt es los, das Schiff hält Kurs. Vorn am Bug liegt der Anker, die Wanten führen in den Ausguck, dort holt F die Segel ein. An der Reling geht es von Bord.
8. Unter Deck sind sechs Plätze für Kanonen (Schwarzpulver, Feuerstein, Stein), eine Werkbank für Kugeln und eine Vorratskiste. E bemannt die Kanone, Maus zielt, Linksklick feuert. Im Solospiel feuert G vom Steuer die passende Breitseite, H repariert mit Holz aus den Bordkisten. Kanonenkugeln zählen nur in Bordkisten. Lecks dichtet ihr mit Holz aus den Bordkisten auch während der Fahrt ab und repariert so den Rumpf. Bei null Rumpfpunkten oder vollem Laderaum sinkt das Schiff mit allem, was darauf ist.
9. Fässer und Kisten am Strand und vor dem Stollen lassen sich aufschlagen, etwas Nützliches ist immer darin. Schwarzpulver liegt in Truhen und steckt in den Wänden des Stollens, fünf Schläge mit der Spitzhacke lösen es. Einen Stollen gibt es auf eurer Insel und auf manchen anderen.
10. Schmelzofen aus 12 Stein, 2 Schwarzpulver und 2 Feuerstein: Daneben entstehen der Spaten und aus 5 Erz der Eimer. Mit dem Spaten stecht ihr Erde aus dem Gras, dabei entsteht ein Loch. Mit Erde in der Hand schüttet ein Rechtsklick es wieder zu. Den Eimer füllt ihr am Meer oder an einer Quelle mit E. Wasser und 4 Erde ergeben 4 Lehm, der leere Eimer bleibt. Nehmt den Lehm in die Hand und klickt eine Holzwand an, dann ist sie verputzt. Eine offene Stelle am Haus schließt er genauso.
Muscheln wachsen im flachen Wasser, sie werden wie Krabben gebraten. Tauche mit dem Speer nach Fischen, die Luft reicht für 35 Sekunden. Achtung: Weiße Haie greifen Schwimmer an, ein Speerstich vertreibt sie. Erlegen kann man sie nur mit der Harpune (8 Erz, 3 Holz, 1 Bambus, 2 Seile, am Schmelzofen): Zwei Treffer, dann hängt ein Haifischsteak am Seil, das ihr am Feuer bratet. Die Harpune schießt 35 m weit, auch unter Wasser, und holt ihren Pfeil selbst zurück. Im tiefen Wasser lauert ein Krake, er hält acht Speerstiche aus und gibt Tinte.
Holzkiste aus 15 Holz und 3 Erz: E öffnet sie, sie steht an Land oder unter Deck. Lebensmittel gehören ausschließlich ins Salzlakefass (20 Plätze; 12 Holz, 3 Erz, 2 Seile, 1 Eimer Salzwasser; Eimer bleibt leer erhalten). Alles Gebaute geht kaputt, wenn man lange genug darauf einschlägt, mit der Spitzhacke am schnellsten. Nach zwei Minuten ohne Schlag ist es wieder heil.
Hängematte aus 10 Gras: zwischen zwei nahe Wände spannen und darin schlafen, dann wachst du nach dem Tod dort auf und siehst deine Basis auf der Karte.
Auf dem Server beginnt jeder auf einer eigenen Insel. Unter Esc, Bündnis lädst du Mitspieler ein, die gerade online sind. Wer annimmt, zieht zu dir, dann weht dort eure Flagge. Bis zu 6 gehören zusammen. Auf fremden Inseln könnt ihr alles klauen, auch wenn niemand da ist. Häuser schlagt ihr auf, Steinwände halten dreimal so lange wie Holz und brauchen die Spitzhacke.
Tinte und ein Bogen Papier (4 Palmblätter und ein Eimer Wasser ergeben 2) werden zur Schatzkarte: Auf einer anderen Insel liegt eine Truhe vergraben, beim roten Kreuz grabt ihr sie mit dem Spaten aus. Mit Tinte gestaltet ihr auch eure Flagge (Tinte in der Hand, Rechtsklick) und könnt dabei euer Bündnis umbenennen. Sie weht neben eurer Hängematte oder eurem Haus. Schaut den Mast an und drückt E, um sie woanders aufzustellen, auch auf dem Dach.
In den Schatztruhen stecken Gold, Holz und Seile, ganz selten auch ein Fernglas."""

func _menus() -> void:
	pause = PanelContainer.new()
	pause.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pause.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pause.grow_vertical = Control.GROW_DIRECTION_BOTH
	pause.visible = false
	# Eine flache, zweispaltige Pause mit Scroll-Reserve für kleine Fenster.
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	pause.add_child(scroll)
	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 10)
	scroll.add_child(layout)
	var header := HBoxContainer.new()
	var title := Style.label("Pause", 24, Style.GLOW)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var resume := Style.button("Weiter", func(): _show_pause(false), true)
	resume.custom_minimum_size.x = 170
	header.add_child(resume)
	layout.add_child(header)
	pause_columns = BoxContainer.new()
	var columns := pause_columns
	columns.add_theme_constant_override("separation", 20)
	layout.add_child(columns)
	var settings := VBoxContainer.new()
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings.add_theme_constant_override("separation", 8)
	settings.add_child(Style.label("Einstellungen", 18, Style.GLOW))
	settings.add_child(Style.settings())
	columns.add_child(settings)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.custom_minimum_size.x = 270
	columns.add_child(v)
	v.add_child(Style.label("Spiel", 18, Style.GLOW))
	crew_btn = Style.button("Bündnis", func(): show_crews(true))
	crew_btn.visible = Net.online
	v.add_child(crew_btn)
	v.add_child(Style.button("Flagge gestalten", func(): show_flag(true)))
	forum_pause_btn = Style.button("Forum", func(): _open_board(ForumPanel.new()))
	staff_pause_btn = Style.button("Konten & Verwaltung", func(): _open_board(StaffPanel.new()))
	v.add_child(forum_pause_btn)
	v.add_child(staff_pause_btn)
	# A bound method is disconnected when this HUD leaves the tree; never retain
	# a lambda with dead buttons in the persistent Account singleton.
	pause.visibility_changed.connect(_refresh_account_buttons)
	Account.changed.connect(_refresh_account_buttons)
	_refresh_account_buttons()
	admin_button=Style.button("Adminmodus aktivieren (F2)",func():_admin_toggle();_show_pause(false))
	admin_button.visible=false
	v.add_child(admin_button)
	reset_button=Style.button("Server Reset",_confirm_reset)
	reset_button.add_theme_color_override("font_color",Color(1,.55,.45))
	reset_button.visible=false
	v.add_child(reset_button)
	reset_dialog=ConfirmationDialog.new()
	reset_dialog.title="Server Reset"
	reset_dialog.dialog_autowrap=true
	reset_dialog.dialog_text="Alle Spielerbauten, Schiffe, abgelegten Gegenstände, Lagerinhalte und Weltänderungen werden entfernt. Die Standardwelt wird neu aufgebaut. Konten, Ränge, Bündnisse, Charakterinventare und die Weltzeit bleiben erhalten. Vorher wird der Spielstand gesichert.

Zum Bestätigen SERVER RESET eingeben."
	reset_dialog.ok_button_text="Welt zurücksetzen"
	var confirm:=LineEdit.new()
	confirm.placeholder_text="SERVER RESET"
	confirm.max_length=12
	reset_dialog.add_child(confirm)
	reset_dialog.register_text_enter(confirm)
	reset_dialog.get_ok_button().disabled=true
	confirm.text_changed.connect(func(t):reset_dialog.get_ok_button().disabled=t!="SERVER RESET")
	reset_dialog.confirmed.connect(func():
		if confirm.text=="SERVER RESET" and Net.online and game.is_admin():
			game.srv_world_reset.rpc_id(1,confirm.text))
	reset_dialog.about_to_popup.connect(func():confirm.text="";reset_dialog.get_ok_button().disabled=true)
	root.add_child(reset_dialog)
	admin_panel=AdminPanel.new()
	admin_panel.hud=self
	root.add_child(admin_panel)
	admin_status=_text(16,Style.GLOW,Control.PRESET_TOP_LEFT,Vector2(22,157))
	admin_status.visible=false
	v.add_child(Style.button("Steuerung", func(): _show_pause(false); help.visible = true))
	var fresh := Style.button("", func(): main.leave(); main.updater.start(), true)
	fresh.visible = false
	v.add_child(fresh)
	var offer := func() -> void:
		fresh.text = "Auf %s aktualisieren" % main.updater.version
		fresh.visible = true
	if main.updater.state == Updater.FOUND:
		offer.call()
	main.updater.found.connect(func():
		offer.call()
		say("Update %s ist da. Mit Esc kannst du es laden." % main.updater.version, Style.GLOW))
	v.add_child(Style.button("Zum Hauptmenü", func(): main.leave()))
	root.add_child(pause)
	for child in v.get_children():
		if child is Button:
			child.custom_minimum_size.y = 34
			for style_name in ["normal", "hover", "pressed", "disabled"]:
				var compact := child.get_theme_stylebox(style_name).duplicate() as StyleBox
				compact.content_margin_top = 5
				compact.content_margin_bottom = 5
				child.add_theme_stylebox_override(style_name, compact)
	root.resized.connect(_fit_pause)
	_fit_pause()
	map = Chart.new()
	map.game = game
	map.whole = true
	map.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	map.offset_left = -370
	map.offset_right = 370
	map.offset_top = -345
	map.offset_bottom = 345
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.visible = false
	root.add_child(map)
	sheet = MapSheet.new()
	sheet.game = game
	sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	sheet.offset_left = -340
	sheet.offset_right = 340
	sheet.offset_top = -350
	sheet.offset_bottom = 330
	sheet.visible = false
	root.add_child(sheet)
	help = PanelContainer.new()
	help.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	help.grow_horizontal = Control.GROW_DIRECTION_BOTH
	help.grow_vertical = Control.GROW_DIRECTION_BOTH
	help.visible = false
	var roll := ScrollContainer.new()   # länger als der Bildschirm: mit dem Mausrad blättern
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.custom_minimum_size = Vector2(1080, 600)
	var text := Style.label(HELP, 16)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll.add_child(text)
	help.add_child(roll)
	root.add_child(help)
	help.visibility_changed.connect(_mouse)
	crews = CrewPanel.new()
	crews.game = game
	crews.hud = self
	root.add_child(crews)
	flag = FlagPanel.new()
	flag.game = game
	flag.hud = self
	root.add_child(flag)

func show_flag(on: bool) -> void:
	if on:
		pause.visible = false
		crews.visible = false
		sheet.visible = false
		flag.open()
	else:
		flag.visible = false
	_mouse()

func show_crews(on: bool) -> void:
	if on:
		pause.visible = false
		crews.open()
	else:
		crews.visible = false
	_mouse()

func _open_board(b: Board) -> void:
	b.game = game
	pause.visible = false
	if b is ForumPanel:   # ein Bild ohne Menü, für Fehlermeldungen
		if DisplayServer.get_name() != "headless":   # dort wird nie gezeichnet
			await RenderingServer.frame_post_draw
		b.shot = ForumPanel.take_shot(get_viewport())
	board = b
	b.closed.connect(close_board)
	root.add_child(b)
	_mouse()

func close_board() -> void:
	if board:
		board.queue_free()
		board = null
	_mouse()

func _refresh_account_buttons() -> void:
	if not is_inside_tree() or not is_instance_valid(forum_pause_btn) or not is_instance_valid(staff_pause_btn):
		return
	forum_pause_btn.visible = Account.on()
	staff_pause_btn.visible = Account.staff() or (Net.online and is_instance_valid(game) and game.is_admin())

func _exit_tree() -> void:
	if Account.changed.is_connected(_refresh_account_buttons):
		Account.changed.disconnect(_refresh_account_buttons)

func _fit_pause() -> void:
	var extent := Vector2(minf(760, maxf(1, root.size.x - 48)), minf(480, maxf(1, root.size.y - 48)))
	pause_columns.vertical = extent.x < 720
	pause.offset_left = -extent.x / 2
	pause.offset_right = extent.x / 2
	pause.offset_top = -extent.y / 2
	pause.offset_bottom = extent.y / 2

func _show_pause(v: bool) -> void:
	if v and Account.on():Account.refresh()
	pause.visible = v
	_mouse()

# --- Chat -----------------------------------------------------------------------

func _make_chat() -> void:
	chat_panel = PanelContainer.new()
	chat_panel.name = "Weltchat"
	chat_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	chat_panel.add_theme_stylebox_override("panel", Style.box(Color(0.10, 0.066, 0.04, 0.94), 8, 8))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	var header := HBoxContainer.new()
	var title := Style.label("Weltchat", 19, Style.GLOW)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(Style.button("Schließen", func(): _open_chat(false)))
	column.add_child(header)
	chat_log = RichTextLabel.new()
	chat_log.bbcode_enabled = false
	chat_log.scroll_following = true
	chat_log.selection_enabled = true
	chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_log.add_theme_font_size_override("normal_font_size", 15)
	column.add_child(chat_log)
	var line := HBoxContainer.new()
	chat_field = LineEdit.new()
	chat_field.name = "ChatEingabe"
	chat_field.placeholder_text = "Nachricht an alle Spieler …"
	chat_field.max_length = Game.CHAT_MAX
	chat_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_field.text_submitted.connect(func(t): _send_chat(t))
	line.add_child(chat_field)
	line.add_child(Style.button("Senden", func(): _send_chat(chat_field.text), true))
	column.add_child(line)
	chat_panel.add_child(column)
	root.add_child(chat_panel)
	chat_panel.visible = false
	chat_hint.item_rect_changed.connect(func(): _fit_chat.call_deferred())
	_refresh_chat()

func _open_chat(on: bool) -> void:
	if on and (not Net.online or not game.ready_to_play or not game.roster.has(game.me)):
		return
	chat_panel.visible = on
	if on:
		_fit_chat()
		_fit_chat.call_deferred()
		chat_unread = 0
		chat_badge.hide()
		chat_field.grab_focus()
	else:
		chat_field.release_focus()
	_mouse()

func _send_chat(text: String) -> void:
	if text.strip_edges() == "" or not Net.online or not game.ready_to_play or not game.roster.has(game.me):
		return
	var now := Time.get_ticks_msec()
	if now - chat_sent_at < 1100:
		return
	chat_sent_at = now
	game.srv_chat.rpc_id(1, text)
	chat_field.clear()
	chat_field.grab_focus()

func _refresh_chat() -> void:
	if chat_log == null:
		return
	chat_log.clear()
	for entry in game.chat_history:
		var t := Time.get_datetime_dict_from_unix_time(int(entry.time) + int(Time.get_time_zone_from_system().bias) * 60)
		chat_log.push_color(Style.MUTED)
		chat_log.add_text("%02d:%02d " % [t.hour, t.minute])
		chat_log.pop()
		chat_log.push_color(Style.ACCENT)
		chat_log.add_text(str(entry.name) + ": ")
		chat_log.pop()
		chat_log.add_text(str(entry.text) + "\n")
	if not chat_panel.visible and not game.chat_history.is_empty():
		chat_unread = mini(chat_unread + 1, Game.CHAT_HISTORY)
		chat_badge.text = str(chat_unread)
		chat_badge.show()

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.physical_keycode == KEY_ALT and not e.echo:
		hud_cursor = e.pressed and Net.online and not pause.visible and not bag.visible
		_mouse()
		return
	if admin_panel and game.can_edit_harbor() and admin_panel.hotbar and admin_panel.hotbar.visible and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and e is InputEventMouseButton and e.pressed:
		var p:=_me()
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:admin_panel.select_slot(admin_panel.active_slot-1)
			MOUSE_BUTTON_WHEEL_DOWN:admin_panel.select_slot(admin_panel.active_slot+1)
			MOUSE_BUTTON_LEFT:
				if p and p.admin_animal!="":return
				admin_panel.place()
			MOUSE_BUTTON_RIGHT:
				if p and p.admin_animal!="":return
				if p:p.turn+=PI/2
			_:return
		get_viewport().set_input_as_handled()
		return
	if not e is InputEventKey or not e.pressed or e.echo:
		return
	if tavern_panel and tavern_panel.visible:
		if e.physical_keycode==KEY_ESCAPE:
			tavern_panel.close()
			get_viewport().set_input_as_handled()
		return
	if poker_panel and poker_panel.visible:
		if e.physical_keycode==KEY_ESCAPE:
			# Avoid accidental forfeits: use the visible Aufgeben button during a hand.
			if game.poker_view.get("phase","")!="play":game.srv_poker_leave.rpc_id(1)
			get_viewport().set_input_as_handled()
		return
	if game.poker_seats.has(game.me):
		if e.physical_keycode in [KEY_ESCAPE,KEY_E]:
			game.srv_poker_leave.rpc_id(1)
			get_viewport().set_input_as_handled()
		return
	if chat_panel and chat_panel.visible:
		if e.physical_keycode == KEY_ESCAPE:
			_open_chat(false)
			get_viewport().set_input_as_handled()
		return   # Eingabetasten gehen nur an den Chat, nicht an Spielmenüs
	if board:   # behandelt Esc selbst
		return
	if crews.visible:   # hier wird getippt
		if e.physical_keycode == KEY_ESCAPE:
			show_crews(false)
			get_viewport().set_input_as_handled()
		return
	if flag.visible:
		if e.physical_keycode == KEY_ESCAPE:
			show_flag(false)
			get_viewport().set_input_as_handled()
		return
	if admin_panel and admin_panel.visible:
		if e.physical_keycode==KEY_F2:
			admin_panel.close()
			_admin_toggle()
			get_viewport().set_input_as_handled()
			return
		if e.physical_keycode in [KEY_ESCAPE,KEY_F4,KEY_I,KEY_TAB,KEY_B]:
			admin_panel.close()
			get_viewport().set_input_as_handled()
		return
	if game.is_admin():
		if game.admin_mode and not pause.visible and not help.visible and not map.visible and not bag.visible:
			var k:int=e.physical_keycode
			if k in [KEY_I,KEY_TAB,KEY_B]:
				admin_panel.open(k==KEY_B)
				get_viewport().set_input_as_handled()
				return
			if k>=KEY_1 and k<=KEY_9:
				admin_panel.select_slot(k-KEY_1)
				get_viewport().set_input_as_handled()
				return
			if k==KEY_Q:
				get_viewport().set_input_as_handled()
				return
			if k==KEY_R:
				var p:=_me()
				if p:p.turn+=PI/2
				get_viewport().set_input_as_handled()
				return
		match e.physical_keycode:
			KEY_F2:
				_admin_toggle()
				get_viewport().set_input_as_handled()
				return
			KEY_F3,KEY_F4,KEY_F5,KEY_F6,KEY_F7,KEY_F8,KEY_F9:
				if game.admin_mode and not bag.visible and not help.visible and not pause.visible and not map.visible:
					match e.physical_keycode:
						KEY_F3:_admin_fly()
						KEY_F4:admin_panel.open()
						KEY_F5:admin_panel.place()
						KEY_F6:admin_panel.remove()
						KEY_F9:
							var bird:=_me()
							if bird and bird.admin_parrot:game.srv_admin_bird_walk.rpc_id(1,bird.admin_flying)
						KEY_F8:
							var bird:=_me()
							if bird and bird.admin_flying:game.srv_parrot_prank.rpc_id(1)
						KEY_F7:
							var p:=_me()
							if p:p.turn+=PI/2
					get_viewport().set_input_as_handled()
					return
	match e.physical_keycode:
		KEY_T:
			if not Net.online or pause.visible or bag.visible or help.visible or map.visible or sheet.visible:
				return
			_open_chat(true)
		KEY_ESCAPE:
			if help.visible:
				help.visible = false
			elif bag.visible:
				open_bag(false)
			elif map.visible:
				map.visible = false
			elif sheet.visible:
				sheet.visible = false
			else:
				_show_pause(not pause.visible)
		KEY_C:
			if not pause.visible and not help.visible and _me() and _me().alive():
				if bag.visible and equipment_mode:
					open_bag(false)
				else:
					_equipment_view(true)
					open_bag(true)
		KEY_TAB, KEY_I:
			if not pause.visible and not help.visible and _me() and _me().alive():
				if bag.visible and equipment_mode:
					_equipment_view(false)
				else:
					open_bag(not bag.visible)
		KEY_E:
			if not bag.visible:
				return
			open_bag(false)
		KEY_M:
			if (has_chart() or game.base != Vector3.INF or not game.crab_pot_markers.is_empty()) and not pause.visible:
				map.visible = not map.visible
		KEY_J, KEY_N:
			var ask := game.zones.asking()
			if not ask.is_empty() and ask.mine and not pause.visible and not crews.visible:
				game.zones.answer(e.physical_keycode == KEY_J)
				get_viewport().set_input_as_handled()
				return
			if game.invited.is_empty() or pause.visible:
				return
			if e.physical_keycode == KEY_J:   # erst zeigen, was sich ändert
				open_bag(false)
				map.visible = false
				show_crews(true)
			else:
				game.srv_accept.rpc_id(1, false)
		KEY_F1:
			help.visible = not help.visible
		_:
			return
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and pause and not pause.visible and not bag.visible and not crews.visible and not flag.visible and not board and (not chat_panel or not chat_panel.visible) and not Net.args.has("bot"):
		_show_pause(true)

func say(text: String, c := Color.WHITE) -> void:
	var l := Style.label(text, 17, c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	log_box.add_child(l)
	if log_box.get_child_count() > 6:
		log_box.get_child(0).queue_free()
	var t := l.create_tween()
	t.tween_interval(4.5)
	t.tween_property(l, "modulate:a", 0.0, 1.0)
	t.tween_callback(l.queue_free)

## Radar und Seekarte gibt es, sobald der Einmaster fertig ist
func has_chart() -> bool:
	return game.ship_stage() >= Catalog.SHIP.size() or game.aboard(game.me)

var crew_was := 0

func _me() -> Player:
	return game.players.get(game.me)

# --- Laufende Anzeige ------------------------------------------------------------------

func _process(_dt: float) -> void:
	var p := _me()
	over.queue_redraw()
	if hud_cursor and not Input.is_physical_key_pressed(KEY_ALT):
		hud_cursor = false
		_mouse()
	if p == null or game.terrain == null:
		lens_spray.clear()
		top.visible = true
		top.text = "Verbinde mit dem Server …"
		for c in [status_panel, prompt, goal, bar_box, gold_panel, gear_panel, active_gear, build_box, test_box, ship_box, radar, map, sail_text, hull_bar]:
			c.visible = false
		return
	if tavern_panel and tavern_panel.visible and (not p.alive() or not game.tavern_near(p.position)):
		tavern_panel.close()
	if admin_button:
		admin_button.visible=game.is_admin()
		reset_button.visible=Net.online and game.is_admin()
		admin_button.text="Adminmodus beenden (F2)" if game.admin_mode else "Adminmodus aktivieren (F2)"
	if admin_status:
		admin_status.visible=game.admin_mode and game.is_admin()
		admin_status.text="ADMIN · %s  |  I Inventar · B Baukatalog · F3 Form · F6 entfernen"%admin_panel.tool_name()
		if p.admin_parrot:admin_status.text+=" · F9 "+("Landen" if p.admin_flying else "Abheben")
		if p.admin_flying:admin_status.text+=" · F8 Papageienpost"
		if p.admin_animal!="":admin_status.text+=" · "+str(AdminAnimals.FORMS[p.admin_animal][0])+" · unverwundbar · LMT Angriff"
	if admin_panel and admin_panel.visible and not game.admin_mode:admin_panel.close()
	if not p.alive():
		open_bag(false)
	if crews.visible and crew_was != game.crew_of(game.me):   # aufgenommen
		show_crews(false)
	crew_was = game.crew_of(game.me)
	var modal := pause.visible or bag.visible or map.visible or sheet.visible or help.visible or crews.visible or flag.visible or board != null or poker_panel.visible or tavern_panel.visible or admin_panel.visible
	lens_spray.visible = not modal and p.alive()
	if not p.alive() or (p.cam and game.under(p.cam.global_position)):
		lens_spray.clear()
	if chat_panel.visible and (modal or not p.alive() or not Net.online):
		_open_chat(false)
	radar.visible = (has_chart() or not game.crab_pot_markers.is_empty()) and p.alive() and not modal
	top.visible = not modal
	team.visible = not modal
	log_box.visible = not modal and not chat_panel.visible
	if admin_status and modal: admin_status.hide()
	map.visible = map.visible and p.alive()
	sheet.visible = sheet.visible and p.item() == "map" and p.alive() and not bag.visible and not map.visible and not pause.visible
	if flag.visible and not p.alive():
		show_flag(false)
	var steering := game.aboard(p.peer) and game.helmsman() == p.peer
	sail_text.visible = game.aboard(p.peer) and not modal
	sail_text.text = "%d Knoten%s" % [roundi(absf(game.big.net_speed) * 1.94), ("\nSegel %d %%" % roundi(p.sail * 100) if steering else "") + ("\nAnker unten" if game.big.data.get("anchor", false) else "") + ("" if game.big.data.get("sails", true) else "\nSegel eingeholt") + ("\nWasser im Schiff: %d %%, Lecks: %d" % [roundi(game.big.data.get("water", 0.0) * 100), game.big.data.get("leaks", []).size()] if game.big.data.get("water", 0.0) > 0.005 or not game.big.data.get("leaks", []).is_empty() else "")] if sail_text.visible else ""
	hull_bar.visible = sail_text.visible
	if sail_text.visible:
		hull_bar.value = Battle.hull(game.big)
		sail_text.text += "\nRumpf: %d / %d\nBordvorräte: %d Kugeln · %d Holz" % [Battle.hull(game.big), Battle.HULL,Battle.supplies(game.big,"ball"),Battle.supplies(game.big,"wood")]
	var hours := fmod(game.daytime() * 24.0 + 6.0, 24.0)
	top.text = "Tag %d, %02d:%02d Uhr" % [game.day(), int(hours), int(fmod(hours, 1.0) * 6) * 10]
	var sky := Weather.kind(game.world, game.clock)
	if sky != Weather.CLEAR:
		top.text += ", " + Weather.NAMES[sky]
	bars.hp.value = maxf(p.hp, 0)
	bars.hunger.value = p.hunger
	bars.thirst.value = p.thirst
	bars.air.value = p.air
	status_panel.visible = not modal
	chat_hint.visible = Net.online and p.alive()
	bars.air.get_parent().visible = p.air < 99.0
	for k in ["hunger", "thirst", "air"]:
		bars[k].modulate = Color(1, 1, 1, 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.008)) if bars[k].value < 20 else Color.WHITE
	for i in hot.size():
		hot[i].mark(i == p.sel and not p.building)
	active_gear.visible=Inv.gear_slot(p.sel) and p.item()!="" and not p.building and not bag.visible and not steering and not game.admin_mode and not poker_panel.visible and p.alive() and not modal
	active_gear.text=("%d · %s"%[p.sel-Inv.EQUIP+1,Catalog.ITEMS[p.item()].name]) if active_gear.visible else ""
	var names := []
	for id in game.roster:
		if id != game.me and game.crew_of(id) == game.crew_of(game.me):
			names.append(game.roster[id].name)
	var others := game.roster.size() - names.size() - 1
	if others > 0:
		names.append("%d weitere%s auf anderen Inseln" % [others, "r" if others == 1 else ""])
	var own: Dictionary = game.crews.get(game.crew_of(game.me), {})
	if own.get("count", 1) > 1:
		names.push_front("„%s“" % own.name)
	team.text = "\n".join(names)
	goal.visible = not modal
	goal.text = "Nächstes Ziel: " + next_goal()
	bar_box.visible = not steering and not modal and not game.admin_mode and p.alive()
	gear_panel.visible = bar_box.visible and not p.building and not bag.visible and p.alive()
	_fit_hud()
	gold_panel.visible = p.alive() and not modal
	if gold_display.text != str(game.bag.gold):
		_refresh_gear()
	for i in gear_marks.size():
		gear_marks[i].visible = p.sel == Inv.EQUIP + i and game.bag.item_at(Inv.EQUIP + i) != ""
	build_box.visible = p.building and p.alive() and not game.admin_mode and not chat_panel.visible and not modal
	test_box.visible=build_box.visible and p.test_build
	build_box.visible=build_box.visible and not p.test_build
	if test_box.visible:
		var labels:=PackedStringArray()
		for i in TestBuild.PARTS[p.test_kit].size():
			labels.append(("%s%d %s%s" % ["[" if i==p.test_piece else "",i+1,TestBuild.LABELS[p.test_kit][i],"]" if i==p.test_piece else ""]))
		test_info.text="TESTBAU · %s · KOSTENLOS\n%s\nK: Baustil · Mausrad: dreht · Bild ↑/↓: Höhe (%+.2f m)\nLinks: bauen · X: Testteil entfernen · V: normal · B: Ende" % [TestBuild.TITLES[p.test_kit],"   ".join(labels),p.test_height]
		var why:String=p.spot.get("why","")
		if why!="":test_info.text+="\n"+why
	if build_box.visible:
		for i in build_cells.size():
			build_cells[i].mark(i == p.piece)
		var type: String = "" if p.tearing() else (p.ghost_type if p.ghost_type != "" else Catalog.BUILD_BAR[p.piece])
		var d: Dictionary = Catalog.THINGS[type] if type != "" else {}
		var fits: bool = p.spot.has("seed")
		var why: String = p.spot.get("why", "")
		build_info.text = _tear_text(p) if type == "" else "%s%s, %s (du hast %d)%s" % [d.name, " als Passstück" if fits else "", Catalog.cost_text(p.spot.get("cost", d.cost)), game.bag.count(d.cost.keys()[0]), "\n" + why if why != "" else ("\nLinks: Lücke schließen, B: fertig" if fits else "\nLinks: bauen, %sX: abreißen, B: fertig" % ("" if type in Catalog.STONES else "Mausrad: drehen, "))]
		if game.is_admin():build_info.text+="\nV: Kostenloser Testbau"
		build_info.add_theme_color_override("font_color", Style.INK if why == "" else Color(1, 0.7, 0.5))
	_ship_info(p)
	if modal or radar.visible: ship_box.hide()
	blur.visible = p.drunk > 0.0
	if blur.visible:
		blur.material.set_shader_parameter("amount", minf(minf(p.drunk, p.drunk_total - p.drunk) / 0.4, 1.0) * (p.drunk_total / Catalog.DRUNK))
	prompt.text = _prompt(p) if not bag.visible and not map.visible and not sheet.visible else ""
	prompt.visible = not modal and not chat_panel.visible
	if store_box.visible:
		var store = _store_slots(p)
		if store == null:
			open_bag(false)
		else:
			if store_type==Crate.STOVE:
				store_title.text="Kajütenofen – Holz | Rohkost | Gebraten\n"+("Heizt – 12 s pro Portion" if Crate.stove_active(store) else "Wartet auf Holz, Rohkost oder freien Ausgabeslot")
			for i in store_cells.size():
				store_cells[i].put(store[i] if i < store.size() else null)
	if not p.opened.is_connected(open_store):
		p.opened.connect(open_store)
		p.smelting.connect(open_furnace)
		p.unrolled.connect(func():
			sheet.visible = not sheet.visible
			if sheet.visible and game.treasure.here.is_empty():
				game.srv_map.rpc_id(1))
		p.dyeing.connect(show_flag.bind(true))
	if bag.visible:
		cursor.global_position = root.get_global_mouse_position()
	if not p.alive():
		big.text = "Du bist gestorben.\nZurück in %d s" % ceili(-p.hp)
	elif not game.zones.asking().is_empty() and not map.visible and not bag.visible and not crews.visible:
		big.text = _zone_text(game.zones.asking())
	else:
		big.text = "" if game.invited.is_empty() or crews.visible else "%s lädt dich ins Bündnis „%s“ ein\nJ  ansehen, N  ablehnen" % [game.invited.by, game.invited.name]

func _zone_text(a: Dictionary) -> String:
	if a.why != "":
		return a.why + ("\nN  verstanden" if a.mine else "")
	if not a.mine:
		return "Seemonster-Zone „%s“\n%s am Steuer entscheidet, ob ihr hineinfahrt" % [a.z.name, game.roster.get(game.helmsman(), {}).get("name", "Wer")]
	var n := _balls(game.big)
	return "Seemonster-Zone „%s“\nHier lauert ein %s. Wollt ihr sie betreten?\nJ  ja, hineinfahren     N  nein, abdrehen\n%s" % [a.z.name, a.z.foe, "Kanonenkugeln an Bord: %d%s" % [n, ", das wird knapp" if n < 30 else ""]]

func _tear_text(p: Player) -> String:
	if p.doomed.is_empty() or not game.things.has(p.doomed[0]):
		return "Abreißen\nSchau ein Bauteil an. Alle Rohstoffe kommen zurück."
	var t: Thing = game.things[p.doomed[0]]
	if t.def.kind != "build":
		return "%s abbauen\nLinks: einpacken, B: fertig" % t.def.name
	var more := p.doomed.size() - 1
	return "%s abreißen%s\nLinks: abreißen, du bekommst %s zurück" % [t.def.name, "" if more == 0 else (", %d weiteres Teil fällt mit" % more if more == 1 else ", %d weitere Teile fallen mit" % more), Catalog.cost_text(Building.refund(game, p.doomed))]

func next_goal() -> String:
	var b := game.bag
	var s := game.ship()
	if s:
		var st: int = s.data.stage
		return "%s bauen" % Catalog.SHIP[st].name if st < Catalog.SHIP.size() else _sea_goal()
	if b.count("spear") == 0 and b.count("pick") == 0:
		if b.count("rope") == 0:
			return "Seil aus 3 Gras (Gras schlagen, dann Tab)" if b.count("grass") < 3 else "Tab drücken und aus Gras ein Seil machen"
		return "Speer aus Stein, Seil und Bambus"
	if game.mine("boat") == null:
		return "Fischerboot aus 5 Holz und einem Seil, Treibholz liegt am Strand" if b.count("boat") == 0 else "Boot in die Hand nehmen und ins Wasser setzen"
	if b.count("pick") == 0:
		return "Spitzhacke aus 2 Steinen, Seil und Bambus"
	var fire := game.mine("fire") != null
	if not fire and b.count("campfire") == 0:
		if b.count("flint") == 0:
			return "Feuerstein: mit der Spitzhacke auf einen Steinhaufen schlagen"
		return "Lagerfeuer aus 3 Holz und Feuerstein"
	if not fire:
		return "Lagerfeuer in die Hand nehmen und aufstellen"
	if not game.has_plan():
		var desk := b.count("desk") > 0
		if game.mine("desk"):
			return "die Blaupause auf dem Tisch ausbreiten (E)"
		return "den Tisch in die Hand nehmen und aufstellen" if desk else "Tisch aus 5 Holz und einem Seil für den Schiffsbau"
	return "mit der Blaupause am Strand den Bauplatz abstecken"

func _sea_goal() -> String:
	var n := game.seen_count()
	if not game.aboard(game.me) and n == 0:
		return "mit E an Bord gehen und zu einer neuen Insel segeln"
	return "neue Inseln entdecken, %d von %d" % [n, Isles.COUNT] if n < Isles.COUNT else "alle Inseln entdeckt, die See gehört euch"

func _ship_info(p: Player) -> void:
	var s := game.ship()
	var near: bool = s != null and not has_chart() and p.position.distance_to(s.position) < 20.0
	if is_instance_valid(p.look) and p.look is Thing and p.look.type == "desk" and p.look.data == true:
		near = true
	ship_box.visible = p.alive() and not bag.visible and (near or (p.item() == "blueprint" and not has_chart()))
	if not ship_box.visible:
		return
	var st: int = s.data.stage if s else 0
	var design:Dictionary=s.data if s else {"variant":game.crews.get(game.crew_of(game.me),{}).get("ship_variant_plan",ShipVariant.START)}
	var lines := [ShipVariant.title(design)]
	for i in Catalog.SHIP.size():
		var e: Dictionary = Catalog.SHIP[i]
		if i < st:
			lines.append("✓ " + e.name)
		else:
			var have := {"": 0}
			if s and i == st:
				have.merge(s.data.have)
			lines.append("%s: %s" % [e.name, Catalog.cost_text(ShipVariant.cost(i,design), have if i == st and s else {})])
	if s == null:
		lines.append("\n" + ("Links klicken: Bauplatz abstecken" if p.spot.get("why", "") == "" and p.ghost_type == "ship" else ("Am Strand kannst du bauen" if game.has_plan() else "Erst einen Tisch aufstellen und\ndie Blaupause darauf ausbreiten")))
	ship_text.text = "\n".join(lines)

func _have(cost: Dictionary) -> Dictionary:
	var out := {}
	for k in cost:
		out[k] = game.bag.count(k)
	return out

func _balls(ship:Thing) -> int:
	return Battle.supplies(ship,"ball")

func _prompt(p: Player) -> String:
	if p.test_build:return ""
	if p.admin_animal != "":
		if p.admin_flying:
			return "WASD: fliegen · Leertaste: hoch · Strg: runter\nF8: Papageienpost · F9: landen · F3: Mensch"
		return "Linksklick: angreifen · F3: Mensch" + (" · F9: fliegen" if p.admin_parrot else "")
	if not p.tavern_seat.is_empty():return "E  Aufstehen" if p.tavern_seat[0]!=4 else ""
	if p.alive() and not p.admin_flying and not game.admin_mode and not game.aboard(p.peer) and not game.boat_of(p.peer):
		if game.tavern_near(p.position):return "E  Mit Martha sprechen • Getränke kaufen"
		var table:=game.poker.nearby(p.position)
		if table>=0:return "E  Am Pokertisch Platz nehmen" if table==4 else "E  Hinsetzen"
	var text := _hint(p)
	if is_instance_valid(p.near):   # liegt etwas daneben, geht E dorthin
		text = _lift(p.near) + (", " + text if text != "" and is_instance_valid(p.look) else "")
	return text

func _fill_text(slot: int) -> String:
	return "E  %s füllen" % ("Krug" if game.bag.item_at(slot) == "pitcher" else "Eimer")

func _lift(t: Thing) -> String:
	return "E  %s aufheben%s" % [t.def.name, " (%d)" % int(t.hp) if t.hp > 1.0 else ""]

func _hint(p: Player) -> String:
	if not p.alive():
		return ""
	if game.aboard(p.peer):
		var ship := game.big
		if ship.data.get("boarding_hp",0.0)>0.0:
			return "Entern: Besiege den letzten verwundeten Verteidiger an Deck."
		if p.cannon_aim >= 0:
			var rest := game.battle.ready_in(ship,p.cannon_aim)
			return "Maus: zielen · Linksklick: feuern · E: verlassen\n" + ("Nachladen: %d s" % ceili(rest) if rest > 0 else "Kugeln: %d" % _balls(ship))
		if p.item() == "grapple" and p.deck.y >= ShipDeck.MAIN-.25:
			var r := game.battle.board_target(p)
			if r:
				return "E  Marine-Schiff entern" if r.disabled else "Rumpf auf höchstens 1/3 schwächen, dann Enterhaken verwenden"
		if game.helmsman() == p.peer:
			if Battle.solo_mode():
				var controls := "G  Breitseite (%d Kugeln) · H  Reparieren (%d Holz vorhanden, %d je Reparatur)\nE  Steuer verlassen" % [_balls(ship),Battle.supplies(ship,"wood"),Battle.PATCH]
				return ("Anker unten – am Bug einholen\n" if ship.data.get("anchor",false) else "W/S  Segel · A/D  lenken\n")+controls
			if ship.data.get("anchor", false):
				return "Der Anker liegt. Hol ihn vorn am Bug ein.\nE  Steuer loslassen und umhergehen"
			return "W  schneller, S  langsamer und rückwärts, A und D  lenken\nE  Steuer loslassen und umhergehen" if absf(ship.net_speed) < 3.0 else ("G  Breitseite zu der Seite, auf die du schaust (Kugeln: %d)" % _balls(ship) if ship.data.aboard.size() == 1 and not ship.data.get("guns", {}).is_empty() and (not game.battle.raiders.is_empty() or game.zones.foe(p.position) != null) else "")
		if p.climb >= 0.0:
			return "W  hinauf, S  hinunter"
		if Battle.leak_at(ship, p.deck) >= 0:
			return "E  Leck abdichten: %d Holz (Bordkisten: %d)" % [Battle.PATCH, Battle.supplies(ship,"wood")]
		if Crate.container(p.ghost_type):
			return p.spot.why if p.spot.get("why", "") != "" else "Links klicken: %s abstellen, R: drehen" % Catalog.THINGS[p.ghost_type].name
		if p.near_box() > 0:
			var k:=Crate.find(ship,p.near_box())
			return "E  %s öffnen, X  einpacken" % Catalog.THINGS[Crate.kind(ship.data.boxes[k])].name if k>=0 else ""
		match ShipDeck.spot(p.deck):
			"gun":
				var i := ShipDeck.gun_at(p.deck)
				if not ship.data.get("guns", {}).has(i):
					return "E  Kanone bauen: %s" % Catalog.cost_text(Catalog.GUN_COST, _have(Catalog.GUN_COST))
				var rest := game.battle.ready_in(ship, i)
				if rest > 0.0:
					return "Wird geladen, noch %d s" % ceili(rest)
				return "E  Kanone bemannen und zielen (Kugeln: %d)" % _balls(ship)
			"bench": return "E  %d Kanonenkugeln herstellen: %s" % [Catalog.BALLS, Catalog.cost_text(Catalog.BALL_COST, _have(Catalog.BALL_COST))]
			"store": return "E  Vorratskiste öffnen"
			"helm": return "E  ans Steuer" if game.helmsman() == 0 else "%s steuert" % game.roster[game.helmsman()].name
			"anchor": return "E  Anker einholen" if ship.data.get("anchor", false) else "E  Anker werfen"
			"nest": return ("F  Segel einholen" if ship.data.get("sails", true) else "F  Segel setzen") + ", E  hinunterklettern"
			"climb": return "E  in den Ausguck klettern"
			"rail": return "E  von Bord gehen" if absf(ship.net_speed) <= 3.0 else ""
		return ""
	if game.boat_of(p.peer) and not (is_instance_valid(p.look) and p.look is Thing):
		return "E  aussteigen" + (", W und S rudern, A und D lenken" if absf(p.row) < 0.5 and game.boat_of(p.peer).data[0] == p.peer else "") if absf(p.row) < 3.0 else ""
	if p.lifting:
		return p.spot.why if p.spot.get("why", "") != "" else "Links klicken: Flagge hier aufstellen, R: drehen, rechts klicken: doch nicht"
	if p.at_flag():
		return "E  Flagge versetzen"
	if p.ghost_type=="crab_pot":
		return p.spot.why if p.spot.get("why","")!="" else "Links klicken: Krabbenfalle auslegen"
	if p.ghost_type == "boat":
		return p.spot.why if p.spot.get("why", "") != "" else "Links klicken: Boot ins Wasser setzen, R: drehen"
	if p.ghost_type == "hammock":
		return p.spot.why if p.spot.get("why", "") != "" else "Links klicken: Hängematte spannen"
	if p.ghost_type in Game.PLACED:
		return p.spot.why if p.spot.get("why", "") != "" else "Links klicken: %s aufstellen, R: drehen" % Catalog.THINGS[p.ghost_type].name
	var it := p.item()
	if p.ghost_type in Catalog.CLAYS and not p.building:
		return p.spot.why if p.spot.get("why", "") != "" else "Links klicken: %s, %s (du hast %d)" % ["Lücke mit Lehm schließen" if Catalog.THINGS[p.ghost_type].slot != "stone" else "Holz mit Lehm verputzen", Catalog.cost_text(p.spot.cost), game.bag.count("clay")]
	if is_instance_valid(p.look) and p.look is Thing:
		var t: Thing = p.look
		if t.def.kind=="navy_build":return (t.def.name+" · F6 entfernen") if game.admin_mode else ""
		if t.type=="crab_pot":
			if t.crew!=game.crew_of(game.me):return "Fremde Krabbenfalle"
			var left:=maxf(0.0,float(t.data.get("laid",game.clock))+Catalog.DAY-game.clock)
			return "E  Krabbenfalle einholen" if left<=0.0 else "Krabbenfalle · noch %d Ingame-Stunden"%ceili(left*24.0/Catalog.DAY)
		if t.type=="admin_chest":return "Bereits geplündert" if t.data.get("opened",false) else "E  Schatztruhe öffnen"
		if game.foreign(t) and t.def.kind == "build":
			return ("Abgeschlossen. " if t.def.has("door") else "") + ("Links klicken: einschlagen" if it == "pick" else "Fremdes Haus: mit der Spitzhacke geht es am schnellsten")
		if game.foreign(t) and t.def.kind == "ship":
			return "%s von „%s“" % [ShipVariant.title(t.data),game.crews[t.crew].name]
		match t.def.kind:
			"pickup": return _lift(t)
			"deco" when t.def.has("lean"): return "E  Skelett durchsuchen" if t.data == null else ""
			"deco": return "Links klicken: %s aufschlagen" % t.def.name if t.type in Game.FLOTSAM else ""
			"node":
				if t.type == "palm":
					return "Links klicken: Holz schlagen" if it == "pick" else "Palme: rütteln für eine Kokosnuss, Holz mit der Spitzhacke"
				if t.type == "pile":
					return "Links klicken: Steine und Feuerstein" if it == "pick" else "Steinhaufen: Spitzhacke nötig"
				if t.type == "powder":
					return "Links klicken: Schwarzpulver abbauen, noch %d %s" % [ceili(t.hp), "Schlag" if t.hp <= 1.0 else "Schläge"] if it == "pick" else "Schwarzpulver: Spitzhacke nötig"
				if t.type == "ore_pile":
					return "Links klicken: Erz abbauen" if it == "pick" else "Erz: Spitzhacke nötig"
				return "Links klicken: %s ernten" % ("Gras" if t.type == "tuft" else "Bambus")
			"spring":
				var empty := game.bag.empty_vessel(p.sel)
				return "E  trinken" if empty < 0 else _fill_text(empty)
			"box": return "E  %s öffnen, X  einpacken" % t.def.name
			"furnace": return "E  am Ofen herstellen: Spaten, Eimer, Säbel, Harpune, Enterhaken, Bleikugeln"
			"chest": return "E  Truhe öffnen" if t.data == null else "Schon geplündert"
			"build": return ("E  Tür %s" % ("schließen" if t.door_open() else "öffnen")) if t.def.has("door") else ("X  abreißen" if p.building else "")
			"boat": return ("E  einsteigen, X  einpacken" if t.data.is_empty() else "E  mitfahren") if t.data.size() < Catalog.SEATS.size() else "Das Boot ist voll"
			"hammock": return "E  schlafen, danach wachst du immer hier auf"
			"desk":
				if t.data==true and game.crews.get(game.crew_of(game.me),{}).get("megalodon_blueprint_unlocked",false) and p.item()=="blueprint":
					return "E  VOC-Blaupause anwenden (%s beim Umbau)" % Catalog.cost_text(ShipVariant.UPGRADE_COST)
				return "E  Blaupause ausbreiten" if t.data != true else "E  Bauplan ansehen"
			"ship":
				return "E  an Bord gehen" if t.data.stage >= Catalog.SHIP.size() else "E  Material verbauen: %s" % Catalog.SHIP[t.data.stage].name
			"fire":
				for c in t.crabs:
					if c[1] <= 0.0:
						return "E  %s nehmen" % Catalog.ITEMS[Catalog.ITEMS[c[2]].cooks].name
				if it != "" and Catalog.ITEMS[it].has("cooks") and t.crabs.size() < 4:
					return "E  %s braten" % Catalog.ITEMS[it].name
				if not t.crabs.is_empty():
					return "Brät noch %d s" % ceili(t.crabs[0][1])
				return "Rohe Krabbe, Fisch oder Haifischsteak in die Hand nehmen und E drücken"
	if is_instance_valid(p.look) and p.look is NavyGuard:
		return "Royal Navy – %d %% Leben" % int(p.look.hp)
	if p.scoops() >= 0:
		return _fill_text(p.scoops())
	if it in Inv.VESSELS:
		return "%s leer: am Meer oder an einer Quelle mit E füllen" % ("Krug" if it == "pitcher" else "Eimer")
	if it == "shovel":
		var ground := p._ray(Player.DIG, Catalog.SOLID)
		if not ground.is_empty() and not ground.collider is Thing and game.treasure.under(ground.position):
			return "Links klicken: nach dem Schatz graben"
		if ground.is_empty() or ground.collider is Thing:   # nichts zum Graben vor dem Spaten
			return "" if p.position.y > Catalog.DIRT else "Erde gibt es weiter oben, wo Gras wächst"
		return game.dig_hint(ground.position, "shovel")
	if it == "earth":
		var ground := p._ray(Player.DIG, Catalog.SOLID)
		return "" if ground.is_empty() or ground.collider is Thing else game.dig_hint(ground.position, "earth")
	if it == "spyglass" and p.scope == 0.0:
		return "Rechte Maustaste halten: durchs Fernglas schauen"
	if it == "pistol" and not game.loaded:
		return "Wird geladen, noch %d s" % ceili(p.loading) if p.loading > 0.0 else ("R  nachladen, Patronen: %d" % game.bag.count("cartridge") if game.bag.count("cartridge") > 0 else "")
	if it == "harpoon" and p.reel > 0.0:
		return "Das Seil wird aufgewickelt, noch %d s" % ceili(p.reel)
	if it == "map":
		return "Rechts klicken: Schatzkarte ansehen"
	if it == "clay":
		return "Schau eine Holzwand oder eine Lücke im Haus an und klicke links"
	if it == "ink":
		return "Rechts klicken: Flagge gestalten"
	if it in ["rum","beer","wine"]:
		return "Rechts klicken: trinken"
	if it != "" and Catalog.ITEMS[it].get("salt", false):
		return "Salzwasser – nicht trinkbar. Rechts klicken: ausgießen"
	if it != "" and Catalog.ITEMS[it].has("food") and (p.hunger < 90.0 or p.thirst < 90.0):
		return "Rechts klicken: %s" % ("essen" if Catalog.ITEMS[it].food[0] > 10 else "trinken")
	return ""


func _confirm_reset()->void:
	if Net.online and game.is_admin():
		reset_dialog.popup_centered(Vector2i(610,300))

func _admin_toggle()->void:
	if not game.is_admin():return
	game.srv_admin_mode.rpc_id(1,not game.admin_mode)
func _admin_fly()->void:
	var p:=_me()
	if game.admin_mode and p:game.srv_admin_fly.rpc_id(1,p.admin_animal=="")


func _poker_changed()->void:
	if not poker_panel:return
	if not game.poker_view.is_empty():
		open_bag(false)
		pause.visible=false
		help.visible=false
		map.visible=false
		sheet.visible=false
	poker_panel.update_view(game.poker_view)
	_mouse()
