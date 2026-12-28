class_name ShipLook
## Holz und Segeltuch des Einmasters. Die 4K-Texturen liegen nach dem Ort im Schiff auf, nicht nach den UVs
## des Modells. So laufen die Planken in voller Schärfe über den ganzen Rumpf. Die alte Textur sagt nur noch,
## wo Zierleisten und dunkle Stellen sind.

const WOOD := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D old : source_color, filter_linear_mipmap;
uniform sampler2D hull : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D hull_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D deck : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D deck_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pole : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pole_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool spar = false;
varying vec3 at;
varying vec3 up;
void vertex() {
	at = (vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}
void fragment() {
	vec3 n = normalize(up);
	vec3 a = abs(n);
	vec3 o = texture(old, UV).rgb;
	float gold = smoothstep(0.44, 0.54, o.g / max(o.r, 0.01)) * smoothstep(0.02, 0.08, o.r - o.b * 2.4) * smoothstep(0.05, 0.2, o.g);
	vec3 t = vec3(0.0, 0.0, 1.0);   // Richtung der Planken
	vec3 b = vec3(0.0, 1.0, 0.0);
	vec3 c;
	vec3 m;
	if (spar && a.y < 0.75) {   // Mast und Rahen: Maserung der Länge nach
		vec2 uv = a.x > a.z ? vec2(at.z, -at.y) : vec2(at.x, -at.y);
		t = a.x > a.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		c = texture(pole, uv * 0.8).rgb * vec3(1.75, 1.22, 0.8);
		m = texture(pole_n, uv * 0.8).xyz;
	} else if (n.y > 0.72) {   // begehbar
		vec2 uv = at.zx * 0.55;
		b = vec3(-1.0, 0.0, 0.0);
		c = texture(deck, uv).rgb * vec3(0.78, 0.69, 0.62);
		m = texture(deck_n, uv).xyz;
	} else {
		if (a.z > max(a.x, a.y)) {
			t = vec3(1.0, 0.0, 0.0);
		}
		vec2 uv = vec2(t.x > 0.5 ? at.x : at.z, a.y > 0.85 ? at.x : -at.y) * 0.5;
		c = texture(hull, uv).rgb * vec3(1.9, 1.6, 1.38);
		m = texture(hull_n, uv).xyz;
	}
	float grain = dot(c, vec3(0.34));
	c = mix(c, vec3(0.78, 0.47, 0.12) * (0.35 + grain * 1.5), gold * 0.9);
	c *= mix(0.62, 1.0, smoothstep(0.0, 1.6, at.y));   // nasses Holz am Kiel
	ALBEDO = c;
	ROUGHNESS = mix(0.82, 0.42, gold);
	METALLIC = gold * 0.45;
	SPECULAR = 0.35;
	m = m * 2.0 - 1.0;
	mat3 view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	NORMAL = normalize(NORMAL + (FRONT_FACING ? 1.0 : -1.0) * (view * (t * m.x + b * m.y)) * 0.9);
}
"""

const CLOTH := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;   // das Modell hat zwei Lagen Tuch, sie würden sich fleckig beschatten
uniform sampler2D cloth : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloth_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float reef = 0.0;   // unteres Segel aufgeholt, damit man vom Steuer aus voraus sieht
uniform float furl = 0.0;   // obere Segel aufgeholt, ohne Fahrt
varying vec3 at;
void vertex() {
	at = VERTEX;
	float yard = VERTEX.y < 6.6 ? 6.35 : (VERTEX.y < 10.35 ? 10.2 : 12.3);
	float k = VERTEX.y < 6.6 ? reef : furl * 0.75;
	VERTEX.y = yard - (yard - VERTEX.y) * mix(1.0, 0.12, k);
	VERTEX.z += (1.0 - smoothstep(0.0, 0.5, yard - VERTEX.y)) * k * 0.1 * sin(at.y * 9.0);
}
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = vec4(hash(i), hash(i + vec2(1.0, 0.0)), hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)));
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}
void fragment() {
	vec2 uv = at.xy * 1.6;
	float weave = texture(cloth, uv).r;
	float k = abs(fract(at.x / 0.62 + 0.5) - 0.5) * 0.62;   // Bahnen, in der Mitte vernäht
	float seam = 1.0 - smoothstep(0.012, 0.022, k);
	float stitch = step(0.45, fract(at.y * 14.0)) * (1.0 - smoothstep(0.003, 0.006, abs(k - 0.014)));
	float dirt = noise(at.xy * 1.1) * 0.6 + noise(at.xy * 4.3) * 0.4;
	vec3 c = mix(vec3(0.76, 0.68, 0.52), vec3(0.55, 0.45, 0.3), smoothstep(0.42, 0.9, dirt) * 0.75);
	c *= 0.62 + weave * 0.85;
	c *= 1.0 - seam * 0.2 - stitch * 0.3;
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	BACKLIGHT = vec3(0.3, 0.25, 0.17);
	if (dot(NORMAL, VIEW) < 0.0) {   // die Felder des Modells zeigen mal nach vorn, mal nach hinten
		NORMAL = -NORMAL;
	}
	vec3 m = texture(cloth_n, uv).xyz * 2.0 - 1.0;
	mat3 view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	NORMAL = normalize(NORMAL + view * vec3(m.x + sign(fract(at.x / 0.62 + 0.5) - 0.5) * seam * 0.35, m.y, 0.0) * 0.7);
}
"""

static var mats := {}

## Wie weit die Segel aufgeholt sind, 0 bis 1
static func trim(cloth: ShaderMaterial, reef: float, furl: float) -> void:
	cloth.set_shader_parameter("reef", reef)
	cloth.set_shader_parameter("furl", furl)

static func _mat(code: String, set_: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	for k in set_:
		m.set_shader_parameter(k, set_[k] if not set_[k] is String else load("res://textures/ship_%s.jpg" % set_[k]))
	return m

## Liefert das Segeltuch. Jedes Schiff hat sein eigenes, denn jedes setzt seine Segel für sich.
static func apply(model: Node3D) -> ShaderMaterial:
	var cloth: ShaderMaterial = null
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var o: StandardMaterial3D = mi.mesh.surface_get_material(i)
			if not mats.has(o.resource_name):
				mats[o.resource_name] = _mat(CLOTH, {"cloth": "sail", "cloth_n": "sail_n"}) if o.resource_name == "Material.002" else _mat(WOOD, {
					"old": o.albedo_texture, "spar": o.resource_name == "Upperr1",
					"hull": "hull", "hull_n": "hull_n", "deck": "deck", "deck_n": "deck_n", "pole": "mast", "pole_n": "mast_n"})
			var m: ShaderMaterial = mats[o.resource_name]
			if o.resource_name == "Material.002":
				if cloth == null:
					cloth = m.duplicate()
				m = cloth
			mi.set_surface_override_material(i, m)
	return cloth
