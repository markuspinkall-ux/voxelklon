class_name TitleLoading
extends Control
## Artwork is separated into an empty track, a gold fill and a movable wheel.
const FRAME := preload("res://ui/loading_frame.png")
const FILL := preload("res://ui/loading_fill.png")
const WHEEL := preload("res://ui/loading_wheel.png")
const ART := Vector2(976, 200)
const LEFT := 121.0
const RIGHT := 856.0

var target := 0.0
var shown := 0.0
var phase := "Spiel wird vorbereitet …"
var complete_time := 0.0
var last_update := 0

func _ready() -> void:
	last_update = Time.get_ticks_msec()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func advance(value: float, description: String) -> void:
	target = maxf(target, clampf(value, 0.0, 1.0))
	phase = description
	queue_redraw()

func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	var elapsed := clampf((now - last_update) * 0.001, 0.0, 0.25)
	last_update = now
	# Loading animation follows real time even on low-framerate hardware.
	if shown >= 1.0:
		complete_time += elapsed
	shown = move_toward(shown, target, elapsed * 1.7)
	queue_redraw()

func finished() -> bool:
	return complete_time >= 0.18

func _draw() -> void:
	var scale_ := minf(minf(size.x * 0.78 / ART.x, size.y * 0.32 / ART.y), 1.15)
	var extent := ART * scale_
	var origin := (size - extent) * 0.5
	draw_texture_rect(FRAME, Rect2(origin, extent), false)
	var end := lerpf(LEFT, RIGHT, shown)
	if shown > 0.0:
		var region := Rect2(0, 0, end, ART.y)
		draw_texture_rect_region(FILL, Rect2(origin, region.size * scale_), region)
	var wheel_size := WHEEL.get_size() * scale_
	draw_texture_rect(WHEEL, Rect2(origin + Vector2(end,111) * scale_ - wheel_size / 2.0, wheel_size), false)
	var font := ThemeDB.fallback_font
	var font_size := clampi(roundi(18.0 * scale_), 13, 20)
	var description := "%s  ·  %d %%" % [phase, floori(shown * 100.0)]
	var w := font.get_string_size(description, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2((size.x - w) * 0.5, origin.y + extent.y + font_size + 8)
	draw_string_outline(font, at, description, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0.06,0.04,0.03))
	draw_string(font, at, description, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0,0.87,0.63))
