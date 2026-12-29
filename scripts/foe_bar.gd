class_name FoeBar
extends Control
## Lebensleiste über dem Seemonster, für alle an Bord dieselbe. Ist es seitlich aus dem Bild, bleibt sie am Rand stehen.

const WIDE := 340.0
const TALL := 20.0

var game: Game
var level := 1.0      # läuft dem Leben langsam hinterher
var was: Node3D

func _process(dt: float) -> void:
	var p: Player = game.players.get(game.me)
	var foe: Node3D = game.zones.foe(p.position) if p and p.alive() else null
	visible = foe != null
	if foe == null:
		was = null
		return
	var now := clampf(float(foe.hp) / foe.top, 0.0, 1.0)
	level = move_toward(level, now, dt * 0.25) if was == foe else now
	was = foe
	queue_redraw()

func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or was == null:
		return
	var head: Vector3 = was.global_position + Vector3.UP * 33.0
	var at := cam.unproject_position(head)
	if cam.is_position_behind(head):
		at = Vector2(size.x - at.x, 0)
		at.x = 0.0 if at.x < size.x / 2 else size.x
	at.x = clampf(at.x, WIDE / 2 + 24, size.x - WIDE / 2 - 24)
	at.y = clampf(at.y, 74, size.y * 0.45)
	var f := get_theme_default_font()
	var text := "%s   %d / %d" % [was.zone.foe, was.hp, was.top]
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string_outline(f, at + Vector2(-w / 2, -9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 7, Color(0, 0, 0, 0.9))
	draw_string(f, at + Vector2(-w / 2, -9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Style.INK)
	var r := Rect2(at - Vector2(WIDE / 2, 0), Vector2(WIDE, TALL))
	draw_rect(r.grow(4), Color(0.72, 0.52, 0.26))
	draw_rect(r.grow(2.5), Color(0.08, 0.05, 0.04))
	draw_rect(Rect2(r.position, Vector2(WIDE * level, TALL)), Color(1.0, 0.75, 0.45, 0.8))
	var now := clampf(float(was.hp) / was.top, 0.0, 1.0)
	draw_rect(Rect2(r.position, Vector2(WIDE * now, TALL)), Color(0.72, 0.07, 0.06))
	draw_rect(Rect2(r.position, Vector2(WIDE * now, TALL * 0.4)), Color(1, 0.4, 0.32, 0.35))
	for i in [1, 2, 3]:   # nach jedem Viertel taucht er ab
		draw_line(r.position + Vector2(WIDE * i / 4, 0), r.position + Vector2(WIDE * i / 4, TALL), Color(0, 0, 0, 0.6), 2)
