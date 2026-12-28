class_name Spring
## Die Quelle: ein Becken aus bemoosten Felsen, in das Wasser aus einem Spalt rinnt.

const LEVEL := 0.16   # Wasserspiegel
const FROM := Vector3(0.05, 1.02, -0.78)   # hier tritt das Wasser aus
const DOWN := Vector3(0.02, LEVEL, -0.3)   # und hier fällt es hinein
## Fels, Ort, Größe, Drehung
const ROCKS := [
	["rock01", Vector3(-0.75, 0.25, -1.3), 0.62, 0.4], ["rock04", Vector3(0.1, 0.45, -1.3), 0.62, 2.2], ["rock02", Vector3(0.95, 0.2, -1.2), 0.55, 1.1],
	["rock03", Vector3(-0.1, 1.05, -1.25), 0.5, 5.1], ["rock06", Vector3(-1.4, 0.1, -0.45), 0.6, 0.1], ["rock05", Vector3(1.42, 0.08, -0.35), 0.56, 0.2],
	["rock03", Vector3(-1.34, 0.06, 0.5), 0.6, 2.6], ["rock01", Vector3(-0.85, 0.02, 1.12), 0.44, 1.9], ["rock06", Vector3(1.3, 0.08, 0.55), 0.52, 2.9],
	["rock04", Vector3(0.82, 0.0, 1.15), 0.44, 4.0], ["rock05", Vector3(0.0, -0.02, 1.36), 0.42, 1.6], ["rock03", Vector3(2.05, -0.08, 0.5), 0.3, 0.9], ["rock04", Vector3(-1.85, -0.08, 1.2), 0.28, 3.0],
]

const POOL := """
shader_type spatial;
render_mode depth_draw_always;
varying vec2 at;
void vertex() { at = VERTEX.xz; }
void fragment() {
	vec2 q = at - vec2(%.2f, %.2f);
	float d = length(q);
	float ring = sin(d * 34.0 - TIME * 7.0) * exp(-d * 2.2);
	vec2 lap = vec2(sin(at.x * 9.0 + TIME * 1.3) + sin(at.y * 13.0 - TIME), cos(at.y * 10.0 + TIME * 1.1) + sin(at.x * 14.0 + TIME * 0.8)) * 0.035;
	vec3 n = normalize(vec3(q / max(d, 0.02) * ring * 0.35 + lap, 1.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(n.x, n.z, n.y, 0.0)).xyz);
	float foam = smoothstep(0.24, 0.05, d + sin(TIME * 9.0 + q.x * 40.0) * 0.02);
	float edge = smoothstep(0.5, 1.15, length(at));
	ALBEDO = mix(mix(vec3(0.03, 0.16, 0.17), vec3(0.10, 0.27, 0.24), edge), vec3(0.85, 0.95, 0.97), foam * 0.7);
	ALPHA = mix(0.88, 0.6, edge);
	ROUGHNESS = 0.05 + foam * 0.5;
	SPECULAR = 0.6;
}
"""
const FALL := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
void fragment() {
	float s = texture(noise, vec2(UV.x * 0.35, UV.y * 0.4 - TIME * 0.9)).r;
	float t = texture(noise, vec2(UV.x * 0.8 + 0.4, UV.y * 0.7 - TIME * 1.4)).r;
	float side = smoothstep(0.0, 0.35, UV.x) * smoothstep(1.0, 0.65, UV.x);
	ALBEDO = mix(vec3(0.45, 0.68, 0.72), vec3(0.95), smoothstep(0.45, 0.75, s * 0.6 + t * 0.4));
	ALPHA = side * mix(0.35, 0.95, smoothstep(0.3, 0.7, t));
	ROUGHNESS = 0.1;
}
"""
static var pool_mat: ShaderMaterial
static var fall_mat: ShaderMaterial

static func model() -> Node3D:
	if pool_mat == null:
		pool_mat = ShaderMaterial.new()
		pool_mat.shader = Shader.new()
		pool_mat.shader.code = POOL % [DOWN.x, DOWN.z]
		fall_mat = ShaderMaterial.new()
		fall_mat.shader = Shader.new()
		fall_mat.shader.code = FALL
		var nt := NoiseTexture2D.new()
		nt.seamless = true
		nt.width = 128
		nt.height = 128
		nt.noise = FastNoiseLite.new()
		nt.noise.frequency = 0.05
		fall_mat.set_shader_parameter("noise", nt)
	var root := Node3D.new()
	var src := Catalog.scene("moss")
	for r in ROCKS:
		var mi: MeshInstance3D = src.find_child(r[0], true, false).duplicate()
		mi.position = r[1]
		mi.scale = Vector3.ONE * r[2]
		mi.rotation = Vector3(0.12 * sin(r[3] * 3.0), r[3], 0.12 * cos(r[3] * 5.0))
		root.add_child(mi)
	src.free()
	var pool := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.22
	disc.bottom_radius = 1.22
	disc.height = 0.02
	disc.material = pool_mat
	pool.mesh = disc
	pool.position.y = LEVEL
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pool)
	# Rinnsal: ein gebogenes Band vom Spalt ins Becken
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 10
	for i in N + 1:
		var f := float(i) / N
		var p := Vector3(lerpf(FROM.x, DOWN.x, f), lerpf(FROM.y, DOWN.y, f * f), lerpf(FROM.z, DOWN.z, sqrt(f)))
		var wide := lerpf(0.07, 0.13, f)
		for x in 3:
			st.set_uv(Vector2(x * 0.5, f))
			st.set_normal(Vector3(x - 1, 0.3, 1).normalized())
			st.add_vertex(p + Vector3((x - 1) * wide, 0, 0.03 if x == 1 else 0.0))
	for i in N:
		for x in 2:
			var a := i * 3 + x
			for k in [a, a + 1, a + 3, a + 1, a + 4, a + 3]:
				st.add_index(k)
	st.set_material(fall_mat)
	var fall := MeshInstance3D.new()
	fall.mesh = st.commit()
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fall)
	return root
