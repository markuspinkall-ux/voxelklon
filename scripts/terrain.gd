class_name Terrain
extends StaticBody3D
## Zufällige Insel im Meer. Der Server erzeugt sie, die Clients bekommen die fertigen Höhen,
## damit alle dieselbe Insel sehen.

const HALF := 100
const STEP := 2.0
const N := 101
const WATER := 0.0
const LIMIT := 92.0   # weiter hinaus kommt niemand
const LOOKS := [
	[Color(0.22, 0.34, 0.12), Color(0.36, 0.43, 0.17)],
	[Color(0.26, 0.35, 0.13), Color(0.43, 0.44, 0.2)],
]
const SAND := Color(0.7, 0.61, 0.46)
var heights := PackedFloat32Array()
var look := 0
var sea: Node3D
var sea_mat: ShaderMaterial

func generate(map_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed
	look = rng.randi() % LOOKS.size()
	var noise := FastNoiseLite.new()
	noise.seed = map_seed
	noise.frequency = rng.randf_range(0.014, 0.019)
	noise.fractal_octaves = 3
	var coast := FastNoiseLite.new()
	coast.seed = map_seed + 1
	coast.frequency = 0.9
	var radius := rng.randf_range(58.0, 63.0)
	var tall := rng.randf_range(9.0, 13.0)
	heights.resize(N * N)
	for z in N:
		for x in N:
			var p := Vector2(x * STEP - HALF, z * STEP - HALF)
			var a := p.angle()
			# Abstand zum Ufer: innen positiv, im Wasser negativ
			var d := radius + coast.get_noise_2d(cos(a), sin(a)) * 26.0 - p.length()
			var h := d * 0.085 if d > 0.0 else maxf(d * 0.13, -7.0)
			h = minf(h, 1.5) + smoothstep(13.0, 40.0, d) * (3.0 + noise.get_noise_2d(p.x, p.y) * tall)
			if d > 4.0:
				h = maxf(h, 0.35)
			heights[z * N + x] = h
	unpack(pack())

## Radius der Wasserlinie in dieser Richtung
func shore(angle: float) -> float:
	var d := Vector2.from_angle(angle)
	var r := 96.0
	while r > 5.0 and height(d.x * r, d.y * r) < WATER:
		r -= 0.25
	return r

func pack() -> Dictionary:
	var b := PackedByteArray()
	b.resize(N * N * 2)
	for i in N * N:
		b.encode_s16(i * 2, roundi(heights[i] * 100))
	return {"h": b, "look": look}

func unpack(d: Dictionary) -> void:
	heights.resize(N * N)
	for i in N * N:
		heights[i] = d.h.decode_s16(i * 2) / 100.0
	look = d.look

func height(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / STEP, 0, N - 1.001)
	var fz := clampf((z + HALF) / STEP, 0, N - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	fx -= ix
	fz -= iz
	var a := heights[iz * N + ix]
	var b := heights[iz * N + ix + 1]
	var c := heights[(iz + 1) * N + ix]
	var d := heights[(iz + 1) * N + ix + 1]
	if fx + fz <= 1.0:
		return a + (b - a) * fx + (c - a) * fz
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)

func at(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)

func build(visual: bool) -> void:
	collision_layer = Catalog.L_TERRAIN
	collision_mask = 0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tint := FastNoiseLite.new()
	tint.seed = 9
	tint.frequency = 0.05
	for z in N:
		for x in N:
			var p := Vector3(x * STEP - HALF, heights[z * N + x], z * STEP - HALF)
			var t := tint.get_noise_2d(p.x, p.z) * 0.5 + 0.5
			var col: Color = LOOKS[look][0].lerp(LOOKS[look][1], t)
			var steep := absf(height(p.x + 1, p.z) - height(p.x - 1, p.z)) + absf(height(p.x, p.z + 1) - height(p.x, p.z - 1))
			col = col.lerp(Color(0.42, 0.39, 0.34), smoothstep(1.7, 2.6, steep))
			col = col.lerp(SAND, 1.0 - smoothstep(1.35, 2.1, p.y + t * 0.5 - 0.25))
			col = col.lerp(SAND * Color(0.68, 0.7, 0.72), 1.0 - smoothstep(-0.05, 0.22, p.y))   # nasser Sand
			st.set_color((col * 1.35).srgb_to_linear())
			st.set_uv(Vector2(p.x, p.z) * 0.25)
			st.add_vertex(p)
	for z in N - 1:
		for x in N - 1:
			var i := z * N + x
			for k in [i, i + 1, i + N, i + 1, i + N + 1, i + N]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	add_child(shape)
	if not visual:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.width = 512
	nt.height = 512
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	fn.fractal_octaves = 5
	nt.noise = fn
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.6, 0.6, 0.6))
	ramp.set_color(1, Color(1.0, 1.0, 0.98))
	nt.color_ramp = ramp
	mat.albedo_texture = nt
	mi.material_override = mat
	add_child(mi)
	_sea()
	_cover()
	_flora()
	_reef()
	_shore_life()

const SEA := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D ripple : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float light = 1.0;
uniform vec4 boats[8];   // Ort (x, z), Drehung, 1 wenn belegt: Im Boot steht kein Wasser
varying vec3 w;
void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float near = 1.0 - smoothstep(150.0, 400.0, length(w.xz));
	VERTEX.y += (sin(w.x * 0.11 + TIME * 0.9) + sin(w.z * 0.14 + w.x * 0.05 + TIME * 0.7)) * 0.07 * near;
}
void fragment() {
	for (int i = 0; i < 8; i++) {
		vec2 d = w.xz - boats[i].xy;
		if (boats[i].w > 0.5 && dot(d, d) < 5.0) {
			float s = sin(boats[i].z), c = cos(boats[i].z);
			vec2 q = vec2(d.x * c - d.y * s, d.x * s + d.y * c);   // im Boot gemessen, Bug bei -y
			float k = q.y < 0.0 ? q.y / 1.95 : q.y / 3.2;
			if (q.y < 1.9 && abs(q.x) < 0.74 * (1.0 - k * k)) discard;
		}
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
	NORMAL_MAP_DEPTH = 0.45;
	float k = 1.0 - exp(-deep * 0.33);
	ALBEDO = mix(vec3(0.10, 0.52, 0.50), vec3(0.01, 0.13, 0.24), clamp(k, 0.0, 1.0));
	// Durchsichtig ist es nach der Tiefe senkrecht nach unten, damit man vom Ufer aus die Fische sieht
	float under = deep * abs((INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).y) / max(-normalize(VERTEX).z, 0.1);
	float foam = (1.0 - smoothstep(0.0, 0.17 + 0.07 * sin(TIME * 0.8 + w.x * 0.3 + w.z * 0.2), under)) * smoothstep(0.35, 0.6, n.x * 0.6 + n.y * 0.5);
	ALBEDO = mix(ALBEDO, vec3(0.92), foam * 0.75);
	ALPHA = clamp(0.1 + (1.0 - exp(-under * 0.38)) * 0.9 + foam, 0.0, 1.0);
	ROUGHNESS = 0.12;
	SPECULAR = 0.5;
	}
}
"""

func _sea() -> void:
	sea = Node3D.new()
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
	sea_mat = mat
	for e in [[240.0, 120, 0.0], [5000.0, 1, -0.12]]:   # nah mit Wellen, dahinter glatt bis zum Horizont
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(e[0], e[0])
		pm.subdivide_width = e[1]
		pm.subdivide_depth = e[1]
		pm.material = mat
		mi.mesh = pm
		mi.position.y = WATER + e[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sea.add_child(mi)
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
	sea.add_child(floor_)
	add_child(sea)

const GRASS := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0);
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = max(VERTEX.y, 0.0);
	VERTEX.xz += vec2(sin(TIME * 1.6 + w.x * 0.7 + w.z * 0.4), cos(TIME * 1.3 + w.z * 0.6)) * bend * bend * 0.12;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * COLOR.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.3;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }   // Rückseiten so hell wie der Boden
}
"""

## Kurzer Bewuchs in Kacheln, nur zur Zierde. Das hohe Gras zum Ernten sind eigene Dinge.
func _cover() -> void:
	var src := Catalog.scene("grass")
	var mesh: Mesh = src.find_children("*", "MeshInstance3D", true, false)[0].mesh
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = GRASS
	mat.set_shader_parameter("tex", mesh.surface_get_material(0).albedo_texture)
	src.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for tz in range(-7, 7):
		for tx in range(-7, 7):
			var xf := []
			for i in [10, 34, 60][Cfg.quality]:
				var x := (tx + rng.randf()) * 12.0
				var z := (tz + rng.randf()) * 12.0
				var y := height(x, z)
				if y < 1.75 or absf(height(x + 1, z) - y) > 0.8 or absf(height(x, z + 1) - y) > 0.8:
					continue
				var s := rng.randf_range(0.24, 0.42)
				xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.5, s * 0.8, s * 1.5)), Vector3(x, y - 0.03, z)))
			if xf.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = mesh
			mm.instance_count = xf.size()
			for i in xf.size():
				mm.set_instance_transform(i, xf[i])
				mm.set_instance_color(i, (LOOKS[look][0].lerp(LOOKS[look][1], rng.randf()) * 2.1).srgb_to_linear())
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = [30.0, 45.0, 60.0][Cfg.quality]
			add_child(mi)

## Farne und Wildgras in Gruppen, nur zur Zierde. Wo etwas gebaut wird, verschwinden sie.
var plants: Array[MeshInstance3D] = []

func _flora() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(heights) + 1
	for e in [["fern", [70, 120, 180][Cfg.quality], 0.7, 1.5, Vector3(0.36, 0.44, 0.24)], ["wildgrass", [60, 110, 170][Cfg.quality], 0.55, 1.1, Vector3(0.6, 0.64, 0.42)]]:
		var src := Catalog.scene(e[0])
		var mesh: Mesh = src.find_children("*", "MeshInstance3D", true, false)[0].mesh
		src.free()
		var mats := []
		for i in mesh.get_surface_count():
			var m := ShaderMaterial.new()
			m.shader = Shader.new()
			m.shader.code = GRASS
			m.set_shader_parameter("tex", mesh.surface_get_material(i).albedo_texture)
			m.set_shader_parameter("tint", e[4])
			mats.append(m)
		for group in e[1]:
			var mid := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 74.0
			for i in rng.randi_range(2, 5):
				var p := mid + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.5, 2.6)
				var y := height(p.x, p.y)
				if y < 1.75 or absf(height(p.x + 1, p.y) - y) > 0.8 or absf(height(p.x, p.y + 1) - y) > 0.8:
					continue
				var c := MeshInstance3D.new()
				c.mesh = mesh
				for k in mats.size():
					c.set_surface_override_material(k, mats[k])
				c.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(e[2], e[3])), Vector3(p.x, y - 0.04, p.y))
				c.visibility_range_end = [35.0, 55.0, 80.0][Cfg.quality]
				c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(c)
				plants.append(c)

func clear(at: Vector3, r: float) -> void:
	for i in range(plants.size() - 1, -1, -1):
		if Vector2(plants[i].position.x - at.x, plants[i].position.z - at.z).length() < r:
			plants[i].queue_free()
			plants.remove_at(i)

const SEAHORSE := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float t = TIME * 0.8 + o.x * 3.0 + o.z;
	float tail = 1.0 - smoothstep(0.0, 0.25, VERTEX.y);
	VERTEX.z += sin(t * 1.7) * tail * 0.03;
	VERTEX += vec3(sin(t * 0.31) * 0.35, sin(t) * 0.12, cos(t * 0.23) * 0.35);
}
void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	ROUGHNESS = 0.7;
}
"""

## Seesterne im flachen Wasser und am Strand, Seepferdchen über dem Grund
func _shore_life() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(heights) + 2
	for e in [["starfish", 46, -1.0, 9.0], ["seahorse", 40, 8.0, 24.0]]:
		var src := Catalog.scene(e[0])
		var mesh: Mesh = src.find_children("*", "MeshInstance3D", true, false)[0].mesh
		src.free()
		var mat: ShaderMaterial = null
		if e[0] == "seahorse":
			mat = ShaderMaterial.new()
			mat.shader = Shader.new()
			mat.shader.code = SEAHORSE
			mat.set_shader_parameter("tex", mesh.surface_get_material(0).albedo_texture)
		for i in e[1]:
			var a := rng.randf() * TAU
			var p := Vector2.from_angle(a) * (shore(a) + rng.randf_range(e[2], e[3]))
			var y := height(p.x, p.y)
			var c := MeshInstance3D.new()
			c.mesh = mesh
			if mat:
				c.material_override = mat
				y += rng.randf_range(0.2, 0.7)
				c.extra_cull_margin = 0.6
			else:
				y -= 0.015
			c.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.2)), Vector3(p.x, y, p.y))
			c.visibility_range_end = [18.0, 28.0, 38.0][Cfg.quality]
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(c)

## Korallenriffe am Meeresgrund, nur zur Zierde: Gruppen aus verschiedenen Arten, auf jedem Rechner gleich
const CORALS := ["coral", "coral", "coral_piece", "coral_piece", "coral_tubes", "coral_brain", "urchin",
	"corals#c0", "corals#c1", "corals#c2", "corals#c3", "corals#c4", "corals#c5", "corals#c6", "corals#c7"]

func _reef() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(heights)
	var spots := {}
	for group in [36, 60, 80][Cfg.quality]:
		var a := rng.randf() * TAU
		var r := shore(a) + rng.randf_range(10.0, 32.0)
		var kinds := [CORALS[rng.randi() % CORALS.size()], CORALS[rng.randi() % CORALS.size()], CORALS[rng.randi() % CORALS.size()]]
		for i in rng.randi_range(6, 13):
			var p := Vector2.from_angle(a) * r + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.3, 3.2)
			var y := height(p.x, p.y)
			if absf(p.x) > 98.0 or absf(p.y) > 98.0 or y > -1.4:
				continue
			var s := rng.randf_range(0.6, 1.5)
			var k: String = kinds[rng.randi() % 3]
			if not spots.has(k):
				spots[k] = []
			spots[k].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * minf(s, (-0.4 - y) / 1.6)), Vector3(p.x, y - 0.12, p.y)))
	for k in spots:
		var src := Catalog.scene(k)
		for mi in src.find_children("*", "MeshInstance3D", true, false):
			for t in spots[k]:
				var c := MeshInstance3D.new()
				c.mesh = mi.mesh
				c.transform = t
				c.visibility_range_end = [22.0, 32.0, 45.0][Cfg.quality]
				c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(c)
		src.free()
