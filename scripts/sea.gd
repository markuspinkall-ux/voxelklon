class_name Sea
extends Node3D
## Das Meer bis zum Horizont. Es wandert mit der Kamera, die Wellen bleiben dabei an ihrem Ort.

var mat_: ShaderMaterial

const SEA := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, depth_draw_always;   // hohe Wellen verdecken die dahinter
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D ripple : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D froth : repeat_enable, filter_linear_mipmap;
uniform sampler2D hull : repeat_disable, filter_linear;   // halbe Breite des Einmasters nach Länge und Höhe, siehe ShipDeck.breadth
uniform float light = 1.0;
uniform vec4 boats[24];     // je Boot drei Zeilen: vom Ort in der Welt zum Ort im Boot. Dort steht kein Wasser
uniform vec4 ships[12];     // dasselbe für die Einmaster: Unter Deck bleibt es trocken
uniform int boat_count = 0;
uniform int ship_count = 0;
uniform vec4 trains[4];     // Seegang, siehe Waves
uniform vec4 isles[8];      // Mitte, Radius der nächsten Inseln
uniform vec2 calm;
uniform float wind = 0.8;
uniform vec4 crash[4];      // Brecher: Ort des Kamms (x, z) und Richtung
uniform vec4 crash_size[4]; // Höhe, halbe Breite, Schaum
varying vec3 w;
varying vec2 crest;         // Höhe über dem Mittel gemessen am Seegang, Schaum der Brecher
varying float open;
void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = length(VERTEX.xz);
	float near = 1.0 - smoothstep(150.0, 400.0, far);
	float h = (sin(w.x * 0.11 + TIME * 0.9) + sin(w.z * 0.14 + w.x * 0.05 + TIME * 0.7)) * 0.07 * near;
	open = 1.0;
	for (int i = 0; i < 8; i++) {
		open = min(open, smoothstep(calm.x, calm.y, length(w.xz - isles[i].xy) - isles[i].z));
	}
	vec2 slope = vec2(0.0);
	crest = vec2(0.0);
	if (open > 0.0) {
		float sum = 0.0;
		float top = 0.0;
		for (int i = 0; i < 4; i++) {
			vec4 t = trains[i];
			float long = 6.2832 / max(length(t.xy), 0.001);
			float a = t.w * open * (1.0 - smoothstep(long * 4.0, long * 10.0, far));   // Wellen, die feiner sind als das Netz, laufen aus
			float th = dot(w.xz, t.xy) - t.z;
			float s = sin(th);
			sum += a * (s + 0.17 * (2.0 * s * s - 1.0));
			slope += t.xy * a * cos(th) * (1.0 + 0.68 * s);
			top += t.w;
		}
		h += sum;
		crest.x = sum / max(top, 0.01);
	}
	for (int i = 0; i < 4; i++) {
		if (crash_size[i].x > 0.01) {
			vec2 d = w.xz - crash[i].xy;
			float along = dot(d, crash[i].zw);
			float side = dot(d, vec2(-crash[i].w, crash[i].z)) / crash_size[i].y;
			float wide = along > 0.0 ? 2.6 : 6.5;   // vorn steil, hinten flach
			float ridge = crash_size[i].x * exp(-along * along / (wide * wide) - side * side);
			h += ridge;
			slope += crash[i].zw * ridge * -2.0 * along / (wide * wide);
			crest.y = max(crest.y, crash_size[i].z * exp(-side * side) * (1.0 - smoothstep(-1.0, 3.2, along)) * smoothstep(-13.0, -1.0, along));
		}
	}
	VERTEX.y += h;
	w.y += h;
	NORMAL = normalize(vec3(-slope.x, 1.0, -slope.y));
	TANGENT = normalize(vec3(1.0, slope.x, 0.0));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}
void fragment() {
	vec4 at = vec4(w, 1.0);
	for (int i = 0; i < boat_count; i++) {
		vec2 q = vec2(dot(boats[i * 3], at), dot(boats[i * 3 + 2], at));   // im Boot gemessen, Bug bei -y
		float k = q.y < 0.0 ? q.y / 1.95 : q.y / 3.2;
		if (q.y > -1.95 && q.y < 1.9 && abs(q.x) < 0.74 * (1.0 - k * k)) discard;
	}
	for (int i = 0; i < ship_count; i++) {
		vec3 q = vec3(dot(ships[i * 3], at), dot(ships[i * 3 + 1], at), dot(ships[i * 3 + 2], at));
		if (abs(q.x) < 4.0 && abs(q.z) < 11.0 && q.y > 0.0 && abs(q.x) < textureLod(hull, vec2(q.z / 22.0 + 0.5, q.y / 7.0), 0.0).r) discard;
	}
	if (!FRONT_FACING) {   // von unten: heller, bewegter Wasserspiegel
		vec2 q = w.xz * 0.12;
		float g = texture(ripple, q + TIME * 0.015).x * 0.5 + texture(ripple, q * 1.7 - TIME * 0.02).y * 0.5;
		ALBEDO = vec3(0.0);
		EMISSION = mix(vec3(0.05, 0.32, 0.42), vec3(0.45, 0.85, 0.9), smoothstep(0.45, 0.62, g)) * light;
		ALPHA = 0.8;
	} else {
	float raw = texture(depth_tex, SCREEN_UV).x;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, NDC_DEPTH, 1.0);
	float deep = max(-v.z / v.w + VERTEX.z, 0.0);
	vec2 uv = w.xz * 0.09;
	vec3 n = texture(ripple, uv + vec2(TIME * 0.012, TIME * 0.02)).xyz * 0.5 + texture(ripple, uv * 1.9 - vec2(TIME * 0.02, 0.0)).xyz * 0.5;
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 0.45 + open * 0.3;
	float k = 1.0 - exp(-deep * 0.33);
	ALBEDO = mix(vec3(0.10, 0.52, 0.50), vec3(0.01, 0.13, 0.24), clamp(k, 0.0, 1.0));
	// Durchsichtig ist es nach der Tiefe senkrecht nach unten, damit man vom Ufer aus die Fische sieht
	float under = deep * abs((INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y) / max(-normalize(VERTEX).z, 0.1);
	float foam = (1.0 - smoothstep(0.0, 0.17 + 0.07 * sin(TIME * 0.8 + w.x * 0.3 + w.z * 0.2), under)) * smoothstep(0.35, 0.6, n.x * 0.6 + n.y * 0.5);
	// Auf offener See: durchscheinende Kämme, Schaumkronen und Schaumstreifen
	float lift = smoothstep(0.0, 0.7, crest.x) * open;
	ALBEDO = mix(ALBEDO, mix(vec3(0.004, 0.055, 0.105), vec3(0.02, 0.24, 0.26), lift), open * 0.85);
	float f1 = texture(froth, w.xz * 0.045 + vec2(TIME * 0.008, 0.0)).r;
	float f2 = texture(froth, w.xz * 0.21 - vec2(0.0, TIME * 0.02)).r;
	float f3 = texture(froth, w.xz * 0.83).r;
	float lace = 1.0 - abs(f2 - 0.5) * 3.2 - abs(f3 - 0.5) * 1.6;   // Adern statt Flecken
	float cap = smoothstep(0.36, 0.85, crest.x * (0.75 + wind * 0.25) + (f1 - 0.5) * 1.3) * smoothstep(0.3, 0.85, lace + crest.x * 0.3) * open;
	cap = max(cap, smoothstep(0.5, 0.8, f1) * smoothstep(0.6, 0.95, lace) * 0.3 * open);   // Reste zwischen den Wellen
	cap = max(cap, smoothstep(0.2, 0.95, crest.y * (0.5 + lace * 0.6)));
	foam = max(foam, cap);
	ALBEDO = mix(ALBEDO, vec3(0.92), foam * 0.75);
	ALPHA = clamp(0.1 + (1.0 - exp(-under * 0.38)) * 0.9 + foam, 0.0, 1.0);
	ROUGHNESS = 0.12 + cap * 0.6;
	SPECULAR = 0.5;
	}
}
"""

func _ready() -> void:
	var code := SEA
	# Der Tiefenpuffer ist je nach Zeichenweg anders skaliert
	code = code.replace("NDC_DEPTH", "raw * 2.0 - 1.0" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "raw")
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = code
	var wn := NoiseTexture2D.new()
	wn.seamless = true
	wn.as_normal_map = true
	wn.bump_strength = 4.0
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	wn.noise = fn
	mat.set_shader_parameter("ripple", wn)
	var ft := NoiseTexture2D.new()
	ft.seamless = true
	ft.generate_mipmaps = true
	var foam := FastNoiseLite.new()
	foam.seed = 5
	foam.frequency = 0.022
	foam.fractal_octaves = 4
	ft.noise = foam
	mat.set_shader_parameter("froth", ft)
	mat.set_shader_parameter("calm", Vector2(Waves.CALM[0], Waves.CALM[1]))
	mat.set_shader_parameter("hull", ShipDeck.breadth())
	mat.render_priority = -1   # vor Gischt, Regen und Glas, sonst übermalt es sie
	mat_ = mat
	var mi := MeshInstance3D.new()
	mi.mesh = _net(mat)
	mi.position.y = Terrain.WATER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-5000, -12, -5000), Vector3(10000, 24, 10000))
	add_child(mi)
	# Dunkler Grund unter dem offenen Meer
	var floor_ := MeshInstance3D.new()
	var fp := PlaneMesh.new()
	fp.size = Vector2(5000, 5000)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.02, 0.12, 0.18)
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fp.material = fm
	floor_.mesh = fp
	floor_.position.y = -7.3
	add_child(floor_)

func follow(at: Vector3) -> void:   # in Schritten der Maschenweite, sonst schwimmen die Wellen
	position = Vector3(snappedf(at.x, 2.0), 0, snappedf(at.z, 2.0))

## Ein Netz bis zum Horizont: nah alle zwei Meter ein Punkt, nach außen immer weitere Maschen
func _net(mat: Material) -> ArrayMesh:
	var line := [0.0]
	var step := 2.0
	var wider: float = [1.075, 1.05, 1.04][Cfg.quality]
	while line[-1] < 800.0:
		if line[-1] >= 80.0:
			step *= wider
		line.append(line[-1] + step)
	line.append(5000.0)
	var axis := PackedFloat32Array()
	for i in range(line.size() - 1, 0, -1):
		axis.append(-line[i])
	axis.append_array(PackedFloat32Array(line))
	var n := axis.size()
	var points := PackedVector3Array()
	var up := PackedVector3Array()
	var index := PackedInt32Array()
	points.resize(n * n)
	up.resize(n * n)
	up.fill(Vector3.UP)
	for z in n:
		for x in n:
			points[z * n + x] = Vector3(axis[x], 0, axis[z])
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			index.append_array([i, i + 1, i + n, i + 1, i + n + 1, i + n])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_NORMAL] = up
	a[Mesh.ARRAY_INDEX] = index
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, mat)
	return m

## Je Bild: Seegang, die nächsten Inseln, Boote, Schiffe und die Brecher davor
func update(eye: Vector3, floats: Array, hulls: Array) -> void:
	follow(eye)
	mat_.set_shader_parameter("trains", Waves.trains)
	mat_.set_shader_parameter("wind", Waves.wind)
	var here := Vector2(eye.x, eye.z)
	var near := Waves.isles.duplicate()
	near.sort_custom(func(a, b): return here.distance_squared_to(a[0]) < here.distance_squared_to(b[0]))
	var list := PackedVector4Array()
	for e in near.slice(0, 8):
		list.append(Vector4(e[0].x, e[0].y, e[1], 0))
	while list.size() < 8:
		list.append(Vector4(1e6, 1e6, 0, 0))
	mat_.set_shader_parameter("isles", list)
	mat_.set_shader_parameter("boats", _rows(floats, 8))
	mat_.set_shader_parameter("boat_count", mini(floats.size(), 8))
	mat_.set_shader_parameter("ships", _rows(hulls, 4))
	mat_.set_shader_parameter("ship_count", mini(hulls.size(), 4))

func crash(list: Array) -> void:
	var at := PackedVector4Array()
	var size := PackedVector4Array()
	for e in list.slice(0, 4):
		at.append(e[0])
		size.append(e[1])
	at.resize(4)
	size.resize(4)
	mat_.set_shader_parameter("crash", at)
	mat_.set_shader_parameter("crash_size", size)

static func _rows(list: Array, n: int) -> PackedVector4Array:
	var out := PackedVector4Array()
	for t in list.slice(0, n):
		out.append_array(rows(t))
	out.resize(n * 3)
	return out

## Von der Welt in ein Schiff oder Boot, als drei Zeilen
static func rows(t: Transform3D) -> PackedVector4Array:
	var i := t.orthonormalized().affine_inverse()
	return PackedVector4Array([Vector4(i.basis.x.x, i.basis.y.x, i.basis.z.x, i.origin.x), Vector4(i.basis.x.y, i.basis.y.y, i.basis.z.y, i.origin.y), Vector4(i.basis.x.z, i.basis.y.z, i.basis.z.z, i.origin.z)])
