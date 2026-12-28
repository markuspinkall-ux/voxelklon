class_name Flag
extends Node3D
## Flagge am Strand einer Insel, die einem Bündnis gehört, mit dessen Namen. Nur zum Ansehen, jeder Rechner stellt sie selbst auf.

const SIZE := Vector2(3.2, 2.0)
const MAST := 6.0
const WAVE := """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D cloth : source_color, filter_linear_mipmap;
void vertex() {
	float x = UV.x;
	VERTEX.z += sin(x * 7.0 - TIME * 4.2) * 0.16 * x + sin(x * 12.0 + UV.y * 3.0 - TIME * 6.0) * 0.04 * x;
	VERTEX.y -= 0.12 * x * x;
}
void fragment() {
	vec2 at = FRONT_FACING ? UV : vec2(1.0 - UV.x, UV.y);
	ALBEDO = texture(cloth, at).rgb;
	ROUGHNESS = 0.95;
	BACKLIGHT = vec3(0.12);
}"""

var text := ""
var foe := false

func _ready() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.2, 0.12)
	wood.roughness = 0.9
	for e in [[0.055, 0.08, MAST, Vector3(0, MAST / 2 - 0.4, 0), 0.0], [0.03, 0.03, SIZE.x * 0.12, Vector3(0, MAST - 0.4, 0), 0.0]]:
		var m := CylinderMesh.new()
		m.top_radius = e[0]
		m.bottom_radius = e[1]
		m.height = e[2]
		m.material = wood
		var mast := MeshInstance3D.new()
		mast.mesh = m
		mast.position = e[3]
		add_child(mast)
	var view := SubViewport.new()
	view.size = Vector2i(768, 480)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	var back := ColorRect.new()
	back.color = Color(0.36, 0.07, 0.05) if foe else Color(0.045, 0.04, 0.045)
	back.size = view.size
	view.add_child(back)
	var skull := Control.new()
	skull.position = Vector2(384, 160)
	skull.draw.connect(func(): _skull(skull))
	view.add_child(skull)
	var l := Style.label(text, 74, Color(0.97, 0.9, 0.74))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = Vector2(16, 330)
	l.size = Vector2(736, 130)
	while l.get_theme_font_size("font_size") > 30 and l.get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x > 720:
		l.add_theme_font_size_override("font_size", l.get_theme_font_size("font_size") - 4)
	view.add_child(l)
	var s := Shader.new()
	s.code = WAVE
	var cloth := ShaderMaterial.new()
	cloth.shader = s
	cloth.set_shader_parameter("cloth", view.get_texture())
	var q := PlaneMesh.new()
	q.orientation = PlaneMesh.FACE_Z
	q.size = SIZE
	q.subdivide_width = 24
	q.subdivide_depth = 6
	q.material = cloth
	var sheet := MeshInstance3D.new()
	sheet.mesh = q
	sheet.position = Vector3(SIZE.x / 2 + 0.05, MAST - 0.55 - SIZE.y / 2, 0)
	add_child(sheet)

## Totenkopf mit gekreuzten Knochen
func _skull(on: Control) -> void:
	var bone := Color(0.93, 0.89, 0.78)
	var dark := Color(0.36, 0.07, 0.05) if foe else Color(0.045, 0.04, 0.045)
	for side in [-1.0, 1.0]:
		var a := Vector2(-190 * side, 20)
		var b := Vector2(190 * side, 130)
		on.draw_line(a, b, bone, 24.0, true)
		for end in [[a, -1.0], [b, 1.0]]:
			for k in [-1.0, 1.0]:
				on.draw_circle(end[0] + Vector2(12 * side * end[1], 15 * k), 18.0, bone, true, -1.0, true)
	on.draw_circle(Vector2(0, -30), 118.0, dark, true, -1.0, true)
	on.draw_circle(Vector2(0, -42), 98.0, bone, true, -1.0, true)
	on.draw_style_box(Style.box(dark, 26), Rect2(-68, 20, 136, 104))
	on.draw_style_box(Style.box(bone, 20), Rect2(-58, 20, 116, 94))
	for x in [-38.0, 38.0]:
		on.draw_circle(Vector2(x, -28), 29.0, dark, true, -1.0, true)
	on.draw_colored_polygon(PackedVector2Array([Vector2(0, 6), Vector2(15, 36), Vector2(-15, 36)]), dark)
	for x in [-29.0, 0.0, 29.0]:
		on.draw_line(Vector2(x, 66), Vector2(x, 114), dark, 7.0, true)
