class_name MapSheet
extends Control
## Die Schatzkarte: ein Bogen Papier, mit Tinte gezeichnet. Umriss und Hügel kommen aus den echten Höhen der Insel (Treasure),
## die Zeichen für Palmen, Quelle und Stollen stehen, wo sie wirklich sind. Norden ist oben.

const PAPER := """shader_type canvas_item;
uniform sampler2D relief : filter_linear;
uniform float half_;
varying vec2 at;
float rnd(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rnd(i), rnd(i + vec2(1, 0)), f.x), mix(rnd(i + vec2(0, 1)), rnd(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + 7.1; a *= 0.5; }
	return v;
}
void vertex() { at = UV; }
// Strich entlang einer Höhe, dicker und dünner wie von der Feder
float ink(float v, float level, float wide, float press) {
	float d = abs(v - level) / max(fwidth(v), 0.0001);
	return 1.0 - smoothstep(wide * press, wide * press + 1.2, d);
}
void fragment() {
	vec2 p = at;
	float grain = fbm(p * 90.0), patch_ = fbm(p * 5.0), press = mix(0.5, 1.4, fbm(p * 14.0));
	vec3 col = mix(vec3(0.80, 0.67, 0.44), vec3(0.91, 0.81, 0.60), patch_);
	col *= mix(0.88, 1.06, grain);
	col *= mix(1.0, 0.8, smoothstep(0.62, 0.75, fbm(p * 3.1 + 4.0)));   // Flecken
	for (int i = 1; i < 3; i++) {   // Falten
		float f = float(i) / 3.0;
		float x = abs(p.x - f + (noise(p.yy * 6.0) - 0.5) * 0.006), y = abs(p.y - f + (noise(p.xx * 6.0 + 9.0) - 0.5) * 0.006);
		col *= 1.0 - 0.16 * (1.0 - smoothstep(0.0, 0.004, x)) - 0.16 * (1.0 - smoothstep(0.0, 0.004, y));
		col *= 1.0 + 0.05 * (1.0 - smoothstep(0.004, 0.012, x)) + 0.05 * (1.0 - smoothstep(0.004, 0.012, y));
	}
	vec2 wob = vec2(noise(p * 28.0), noise(p * 28.0 + 40.0)) - 0.5;
	vec2 m = (p - 0.5) * 2.0 * half_ + wob * 1.1;   // Meter von der Mitte der Insel
	float v = texture(relief, (m + 100.0) / 202.0 + 0.5 / 404.0).r;
	vec3 dark = vec3(0.13, 0.08, 0.05);
	float land = smoothstep(119.0, 121.0, v);
	col *= mix(vec3(0.86, 0.93, 0.93), vec3(1.0, 0.97, 0.88), land);
	col = mix(col, col * vec3(0.80, 0.84, 0.62), smoothstep(185.0, 204.0, v) * 0.6);   // Gras
	col = mix(col, col * 0.62, (1.0 - land) * smoothstep(60.0, 120.0, v) * 0.55);      // Schatten am Ufer
	col = mix(col, dark, ink(v, 120.0, 1.5, press) * 0.95);
	float dash = step(0.35, noise(m * 0.35));
	col = mix(col, dark, ink(v, 92.0, 0.5, press) * 0.55 * dash);
	col = mix(col, dark, ink(v, 58.0, 0.4, press) * 0.38 * (1.0 - step(0.6, noise(m * 0.3 + 5.0))));
	for (int i = 0; i < 6; i++)
		col = mix(col, vec3(0.36, 0.22, 0.12), ink(v, 205.5 + float(i) * 6.0, 0.55, press) * 0.6);
	float slope = length(vec2(dFdx(v), dFdy(v)));   // Schraffur am Hang
	float hatch = 1.0 - smoothstep(0.1, 0.3, abs(fract((p.x + p.y) * 62.0 + wob.x * 0.7) - 0.5));
	col = mix(col, vec3(0.36, 0.22, 0.12), hatch * smoothstep(204.0, 212.0, v) * smoothstep(0.02, 0.2, slope) * 0.28);
	vec2 e = min(p, 1.0 - p);
	float rim = min(e.x, e.y) - (fbm(p * 11.0) - 0.42) * 0.045 - 0.008;
	col = mix(vec3(0.2, 0.11, 0.05), col, smoothstep(0.0, 0.05, rim) * 0.6 + 0.4 * smoothstep(0.0, 0.018, rim));
	COLOR = vec4(col, smoothstep(0.0, 0.004, rim));
}"""
const INK := Color(0.13, 0.08, 0.05, 0.92)
const RED := Color(0.62, 0.06, 0.04, 0.95)

var game: Game
var paper: ColorRect
var over: Control
var info := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper = ColorRect.new()
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()   # erst der Code, dann das Material: sonst gilt der Shader als räumlich und bleibt ohne Wirkung
	sh.code = PAPER
	paper.material = ShaderMaterial.new()
	paper.material.shader = sh
	add_child(paper)
	over = Control.new()
	over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(_ink)
	add_child(over)
	if game:
		game.treasure.arrived.connect(func(): show_map(game.treasure.here))
		show_map(game.treasure.here)

func show_map(m: Dictionary) -> void:
	info = m
	if not is_node_ready() and paper == null:
		return
	var img: Image
	if m.is_empty():
		img = Image.create(Terrain.N, Terrain.N, false, Image.FORMAT_L8)
	else:
		img = Image.create_from_data(Terrain.N, Terrain.N, false, Image.FORMAT_L8, m.relief.decompress(Terrain.N * Terrain.N, FileAccess.COMPRESSION_DEFLATE))
	img.convert(Image.FORMAT_RF)
	img.resize(Terrain.N * 4, Terrain.N * 4, Image.INTERPOLATE_CUBIC)
	for y in img.get_height():   # der Shader rechnet mit den Werten von 0 bis 255
		for x in img.get_width():
			img.set_pixel(x, y, Color(img.get_pixel(x, y).r * 255.0, 0, 0))
	paper.material.set_shader_parameter("relief", ImageTexture.create_from_image(img))
	paper.material.set_shader_parameter("half_", m.get("half", 80.0))
	over.queue_redraw()

func _process(_dt: float) -> void:
	if is_visible_in_tree() and game:
		over.queue_redraw()

## Ort auf der Insel → Ort auf dem Papier
func _at(p: Vector2) -> Vector2:
	var mid: Vector2 = info.mid if info.has("mid") else game.isles[info.nr].mid
	return size / 2 + (p - mid) / float(info.half) * size.x / 2

func _text(at: Vector2, t: String, h: int, c: Color) -> void:
	var f := get_theme_default_font()
	over.draw_string(f, at - Vector2(f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, h).x / 2, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, h, c)

func _ink() -> void:
	var u := size.x / 700.0   # Strichstärken wachsen mit der Karte
	if info.is_empty():
		_text(size / 2, "Die Tinte trocknet noch …", roundi(24 * u), INK)
		return
	var x := _at(Vector2(info.at.x, info.at.z))
	for m in info.marks:
		var p := _at(m[1])
		if p.distance_to(x) > 20.0 * u:
			_mark(m[0], p, u)
	# gestrichelter Weg vom Ufer zum Kreuz
	var from := _at(info.coast)
	var bend := (x - from).orthogonal() * 0.16
	var n := maxi(3, roundi(from.distance_to(x) / (15.0 * u)))
	for i in n:
		var a := (i + 0.15) / n
		var b := (i + 0.7) / n
		var way := func(k: float) -> Vector2: return from.lerp(x, k * 0.93) + bend * sin(k * TAU * 0.75) * (1.0 - k)
		over.draw_line(way.call(a), way.call(b), RED, 3.4 * u, true)
	for d in [[Vector2(-13, -12), Vector2(12, 13)], [Vector2(12, -13), Vector2(-12, 11)]]:
		over.draw_line(x + d[0] * u, x + d[1] * u, RED, 6.5 * u, true)
	_text(Vector2(size.x / 2, 66 * u), info.name, roundi(34 * u), INK)
	_rose(Vector2(size.x - 92 * u, size.y - 96 * u), 40 * u)
	if game == null:
		return
	var p: Player = game.players.get(game.me)
	var mid := game.isles[info.nr].mid
	if p == null or Vector2(p.position.x, p.position.z).distance_to(mid) > info.half * 1.25:
		_text(Vector2(size.x / 2, size.y - 34 * u), "Segelt zu dieser Insel. Das rote Kreuz steht auch auf der Seekarte.", roundi(17 * u), INK)
		return
	var here := _at(Vector2(p.position.x, p.position.z)).clamp(Vector2.ONE * 26 * u, size - Vector2.ONE * 26 * u)
	var yaw := game.big.rotation.y if game.aboard(p.peer) else p.rotation.y + PI
	var look := Vector2(sin(yaw), cos(yaw)).angle()
	var pts := PackedVector2Array()
	for e in [[0.0, 1.0], [2.5, 0.8], [PI, 0.35], [-2.5, 0.8]]:
		pts.append(here + Vector2.from_angle(look + e[0]) * 15.0 * u * e[1])
	over.draw_colored_polygon(pts, Color(0.05, 0.2, 0.42))
	pts.append(pts[0])
	over.draw_polyline(pts, Color(0.95, 0.88, 0.7), 1.6 * u, true)
	_text(Vector2(size.x / 2, size.y - 34 * u), "Der Pfeil bist du. Grabt beim roten Kreuz mit dem Spaten.", roundi(17 * u), INK)

func _mark(type: String, p: Vector2, u: float) -> void:
	var line := func(list: Array, w := 1.9) -> void:
		over.draw_polyline(PackedVector2Array(list.map(func(q): return p + q * u)), INK, w * u, true)
	match type:
		"palm":
			line.call([Vector2(0, 7), Vector2(1.5, 0), Vector2(1, -7)])
			for e in [[-10, -5], [-7, -12], [1, -14], [9, -11], [11, -4]]:
				line.call([Vector2(1, -7), Vector2(e[0] * 0.55 + 1, e[1] - 1.5), Vector2(e[0], e[1] + 2.5)], 1.6)
		"bamboo":
			for e in [-4, 0, 4]:
				line.call([Vector2(e, 6), Vector2(e * 1.3, -8)], 1.4)
				line.call([Vector2(e * 1.2, -3), Vector2(e * 1.2 + 4, -7)], 1.2)
		"pile":
			line.call([Vector2(-8, 5), Vector2(-5, -2), Vector2(0, -5), Vector2(4, 0), Vector2(8, 5), Vector2(-8, 5)])
		"spring":
			for y in [-3, 2]:
				line.call([Vector2(-9, y), Vector2(-5, y - 3), Vector2(-1, y), Vector2(3, y + 2), Vector2(8, y - 1)])
			_text(p + Vector2(0, 19) * u, "Quelle", roundi(13 * u), INK)
		"mine":
			line.call([Vector2(-9, 7), Vector2(-9, -3), Vector2(-5, -9), Vector2(5, -9), Vector2(9, -3), Vector2(9, 7), Vector2(-9, 7)], 2.4)
			over.draw_rect(Rect2(p + Vector2(-5, -4) * u, Vector2(10, 11) * u), INK)
			_text(p + Vector2(0, 22) * u, "Stollen", roundi(13 * u), INK)
		"bones", "bones_tree":
			over.draw_circle(p + Vector2(0, -2) * u, 6.0 * u, INK, false, 1.8 * u, true)
			for x in [-2.3, 2.3]:
				over.draw_circle(p + Vector2(x, -2) * u, 1.4 * u, INK, true, -1.0, true)
			line.call([Vector2(-3, 4), Vector2(-3, 7), Vector2(3, 7), Vector2(3, 4)])

func _rose(c: Vector2, r: float) -> void:
	for i in 8:
		var a := i * PI / 4
		var l := r if i % 2 == 0 else r * 0.55
		var tip := c + Vector2(0, -l).rotated(a)
		var side := Vector2(r * 0.13, -r * 0.13).rotated(a)
		var back := Vector2(-r * 0.13, -r * 0.13).rotated(a)
		over.draw_colored_polygon(PackedVector2Array([c, c + side, tip]), INK)
		over.draw_polyline(PackedVector2Array([c, c + back, tip, c]), INK, r * 0.035, true)
	over.draw_arc(c, r * 0.72, 0, TAU, 48, INK, r * 0.035, true)
	_text(c + Vector2(0, -r * 1.16), "N", roundi(r * 0.55), INK)

static var held: ArrayMesh

## Karte für die Hand und den Boden: ein leicht gewellter Bogen mit eingerollten Enden
static func model() -> Node3D:
	if held == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const N := 20
		for z in N + 1:
			for x in N + 1:
				var u := float(x) / N
				var v := float(z) / N
				var roll := maxf(absf(v - 0.5) * 2.0 - 0.72, 0.0) / 0.28   # oben und unten rollt sich das Papier
				var y := 0.012 * sin(u * 5.0 + v * 2.0) + 0.034 * roll * roll
				st.set_uv(Vector2(u, v))
				st.add_vertex(Vector3((u - 0.5) * 0.34, 0.01 + y, (v - 0.5) * (0.34 - 0.02 * roll)))
		for z in N:
			for x in N:
				var i := z * (N + 1) + x
				for k in [i, i + 1, i + N + 1, i + 1, i + N + 2, i + N + 1]:
					st.add_index(k)
		st.generate_normals()
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://textures/schatzkarte.png")
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.95
		st.set_material(m)
		held = st.commit()
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = held
	root.add_child(mi)
	return root
