class_name Terrain
extends StaticBody3D
## Zufälliges Gelände mit Fluss, Seen und Schlucht. Der Server erzeugt es,
## die Clients bekommen die fertigen Höhen, damit alle dieselbe Karte sehen.

const HALF := 100
const STEP := 2.0
const N := 101
const WATER := -1.9
const LOOKS := [
	[Color(0.24, 0.32, 0.13), Color(0.40, 0.42, 0.20), Color(0.42, 0.34, 0.24)],
	[Color(0.35, 0.30, 0.13), Color(0.48, 0.38, 0.18), Color(0.40, 0.31, 0.22)],
	[Color(0.20, 0.29, 0.17), Color(0.33, 0.38, 0.24), Color(0.36, 0.32, 0.27)],
]
var heights := PackedFloat32Array()
var sites: Array = []   # [Art, Ort, Drehung]
var look := 0
var water_mat: StandardMaterial3D

## Abstand zu einer geschwungenen Linie quer über die Karte
class Course:
	var dir: Vector2
	var offset: float
	var amp: float
	var f1: float
	var p1: float
	var p2: float

	func _init(rng: RandomNumberGenerator, angle: float, off: float, a: float) -> void:
		dir = Vector2.from_angle(angle)
		offset = off
		amp = a
		f1 = rng.randf_range(0.035, 0.055)
		p1 = rng.randf() * TAU
		p2 = rng.randf() * TAU

	func along(p: Vector2) -> float:
		return p.dot(dir)

	func dist(p: Vector2) -> float:
		var u := along(p)
		var v := p.dot(dir.orthogonal())
		var c := offset + sin(u * f1 + p1) * amp * 0.7 + sin(u * f1 * 2.3 + p2) * amp * 0.3
		var slope := amp * 0.7 * f1 * cos(u * f1 + p1)
		return absf(v - c) / sqrt(1.0 + slope * slope)

func generate(map_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed
	look = rng.randi() % LOOKS.size()
	var noise := FastNoiseLite.new()
	noise.seed = map_seed
	noise.frequency = rng.randf_range(0.011, 0.017)
	noise.fractal_octaves = 3
	var tall := rng.randf_range(9.0, 14.0)
	var angle := rng.randf() * TAU
	var river := Course.new(rng, angle, rng.randf_range(36, 48), 8.0)
	var width := rng.randf_range(3.5, 6.0)
	var gorge := Course.new(rng, angle + rng.randf_range(-0.5, 0.5), -rng.randf_range(48, 58), 6.0)
	var gap := rng.randf_range(-25, 25)
	var wall := rng.randf_range(8.0, 12.0)
	heights.resize(N * N)
	for z in N:
		for x in N:
			var p := Vector2(x * STEP - HALF, z * STEP - HALF)
			var h := maxf(noise.get_noise_2d(p.x, p.y) * tall + 1.5, -3.1)
			h *= smoothstep(17.0, 34.0, p.length())
			# Schlucht: ebener Grund, steile Wände, Durchlass in der Mitte und an den Enden
			var u := gorge.along(p)
			var on := (1.0 - smoothstep(48.0, 62.0, absf(u))) * smoothstep(5.0, 13.0, absf(u - gap))
			var gd := gorge.dist(p)
			h = lerpf(h, 0.4, on * (1.0 - smoothstep(4.0, 8.0, gd)))
			h += wall * on * smoothstep(5.0, 8.5, gd) * (1.0 - smoothstep(12.0, 34.0, gd)) * smoothstep(20.0, 30.0, p.length())
			# Rand der Karte
			h += pow(smoothstep(84.0, 104.0, maxf(absf(p.x), absf(p.y))), 2.0) * 18.0
			# Fluss
			h = lerpf(-3.0, h, smoothstep(width, width + 11.0, river.dist(p)))
			heights[z * N + x] = h
	# Hütten und kleine Ruinen auf ebenem Grund
	sites = []
	var kinds := ["hut", "ruin_s", "hut", "hut", "ruin_s", "hut", "hut"]
	for tries in 3000:
		if sites.size() >= kinds.size():
			break
		var p := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(38, 82)
		if absf(p.x) > 80 or absf(p.y) > 80 or river.dist(p) < width + 12.0 or height(p.x, p.y) < WATER + 1.0:
			continue
		if gorge.dist(p) > 5.0 and gorge.dist(p) < 18.0:
			continue
		var free := true
		for s in sites:
			if Vector2(s[1].x, s[1].z).distance_to(p) < 26.0:
				free = false
		if not free:
			continue
		var level := height(p.x, p.y)
		for z in N:
			for x in N:
				var q := Vector2(x * STEP - HALF, z * STEP - HALF)
				var d := q.distance_to(p)
				if d < 11.0:
					heights[z * N + x] = lerpf(level, heights[z * N + x], smoothstep(5.0, 11.0, d))
		sites.append([kinds[sites.size()], Vector3(p.x, level, p.y), rng.randf() * TAU])
	unpack(pack())

func pack() -> Dictionary:
	var b := PackedByteArray()
	b.resize(N * N * 2)
	for i in N * N:
		b.encode_s16(i * 2, roundi(heights[i] * 100))
	return {"h": b, "sites": sites, "look": look}

func unpack(d: Dictionary) -> void:
	heights.resize(N * N)
	for i in N * N:
		heights[i] = d.h.decode_s16(i * 2) / 100.0
	sites = d.sites
	look = d.look
	for s in sites:
		s[1].y = height(s[1].x, s[1].z)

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
			col = col.lerp(Color(0.40, 0.37, 0.33), smoothstep(1.3, 2.4, steep))
			col = col.lerp(Color(0.46, 0.40, 0.28), 1.0 - smoothstep(WATER, WATER + 1.0, p.y))
			var r := Vector2(p.x, p.z).length()
			# Ausgetretener Boden an der Basis
			col = col.lerp(LOOKS[look][2], (1.0 - smoothstep(9.0, 19.0, r + t * 8.0)) * 0.85)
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
	# Unsichtbare Grenze
	for e in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var w := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2, 80, 200) if e.x != 0 else Vector3(200, 80, 2)
		w.shape = bs
		w.position = e * 95.0
		add_child(w)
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
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.09, 0.2, 0.24, 0.8)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.08
	wm.metallic = 0.3
	var wn := NoiseTexture2D.new()
	wn.seamless = true
	wn.as_normal_map = true
	wn.bump_strength = 3.0
	wn.noise = FastNoiseLite.new()
	wm.normal_enabled = true
	wm.normal_texture = wn
	wm.normal_scale = 0.35
	wm.uv1_scale = Vector3(30, 30, 1)
	pm.material = wm
	water.mesh = pm
	water.position.y = WATER
	water_mat = wm
	add_child(water)
	_grass()

func _process(dt: float) -> void:
	if water_mat:
		water_mat.uv1_offset += Vector3(0.05, 0.12, 0) * dt

const GRASS := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = max(VERTEX.y, 0.0);
	VERTEX.xz += vec2(sin(TIME * 1.6 + w.x * 0.7 + w.z * 0.4), cos(TIME * 1.3 + w.z * 0.6)) * bend * bend * 0.22;
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * COLOR.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }   // Rückseiten so hell wie der Boden
}
"""

## Grasbüschel in Kacheln: nah volle Halme, dahinter eine einfache Fassung, ab rund 60 m keine.
func _grass() -> void:
	var src := Catalog.scene("grass")
	var near: MeshInstance3D = src.find_child("near", true, false)
	var far: MeshInstance3D = src.find_child("far", true, false)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = GRASS
	mat.set_shader_parameter("tex", near.mesh.surface_get_material(0).albedo_texture)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var border: float = [0.0, 20.0, 30.0][Cfg.quality]
	for tz in range(-8, 8):
		for tx in range(-8, 8):
			var xf := []
			for i in [60, 150, 180][Cfg.quality]:
				var x := (tx + rng.randf()) * 12.0
				var z := (tz + rng.randf()) * 12.0
				if Vector2(x, z).length() < 15.0 + rng.randf() * 6.0:
					continue
				var y := height(x, z)
				if y < WATER + 0.3 or absf(height(x + 1, z) - y) > 0.8 or absf(height(x, z + 1) - y) > 0.8:
					continue
				xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.25)), at(x, z)))
			if xf.is_empty():
				continue
			var tints := []
			for i in xf.size():
				tints.append(Color.WHITE.lerp(LOOKS[look][0].lerp(LOOKS[look][1], rng.randf()) * 2.0, 0.75).darkened(0.12).srgb_to_linear())
			for lod in [[near.mesh, 0.0, border], [far.mesh, border, 62.0]]:
				if lod[2] <= lod[1]:
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = lod[0]
				mm.instance_count = xf.size()
				for i in xf.size():
					mm.set_instance_transform(i, xf[i])
					mm.set_instance_color(i, tints[i])
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				mi.material_override = mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_begin = lod[1]
				mi.visibility_range_end = lod[2]
				add_child(mi)
	src.free()
