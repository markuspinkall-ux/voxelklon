class_name Sea
extends Node3D
## Das Meer bis zum Horizont. Es wandert mit der Kamera, die Wellen bleiben dabei an ihrem Ort.

var mat_: ShaderMaterial

const SEA := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D ripple : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float light = 1.0;
uniform vec4 boats[8];   // Ort (x, z), Drehung, 1 wenn belegt: Im Boot steht kein Wasser
uniform vec4 ships[4];   // dasselbe für die Einmaster: Unter Deck bleibt es trocken
varying vec3 w;
void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float near = 1.0 - smoothstep(150.0, 400.0, length(VERTEX.xz));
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
	for (int i = 0; i < 4; i++) {
		vec2 d = w.xz - ships[i].xy;
		if (ships[i].w > 0.5 && dot(d, d) < 110.0) {
			float s = sin(ships[i].z), c = cos(ships[i].z);
			vec2 q = vec2(d.x * c - d.y * s, d.x * s + d.y * c) / 1.1;
			float k = max((q.y > 2.0 ? (q.y - 2.0) * 1.12 : 2.0 - q.y) - 3.5, 0.0);
			if (abs(q.x) < 2.32 - k * k * 0.07) discard;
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
	mat_ = mat
	for e in [[242.0, 120, 0.0], [5000.0, 1, -0.12]]:   # nah mit Wellen, dahinter glatt bis zum Horizont
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(e[0], e[0])
		pm.subdivide_width = e[1]
		pm.subdivide_depth = e[1]
		pm.material = mat
		mi.mesh = pm
		mi.position.y = Terrain.WATER + e[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
