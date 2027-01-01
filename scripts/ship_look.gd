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
uniform bool deck_lanterns = false;
uniform bool hide_outer_shell = false;
uniform bool plain = false;   // nachgebaute Teile: schon in Metern, ohne Zierleisten und Ausschnitte
varying vec3 at;
varying vec3 up;
varying flat float below;   // 1: Kamera im Laderaum, 2: in der Koje
void vertex() {
	vec3 e = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz * 2.2;
	below = plain ? 0.0 : (abs(e.x) < 3.2 && e.y < 4.1 && e.y > 1.0 && abs(e.z) < 7.2 ? 1.0 : (abs(e.x) < 3.0 && e.y > 4.0 && e.y < 7.0 && e.z < -4.1 && e.z > -9.8 ? 2.0 : 0.0));
	at = VERTEX * (plain ? 1.0 : 2.2);   // ShipDeck.SIZE
	up = NORMAL;
}
bool arch(float x, float y, float half_, float low, float high) {
	float k = clamp((y - high + half_ * 0.55) / (half_ * 0.55), 0.0, 1.0);
	return y > low && y < high && abs(x) < half_ * sqrt(1.0 - k * k * 0.98);
}
// Luke, Tür der Koje und Fenster
bool open(vec3 p) {
	if (abs(p.x) < 0.62 && p.z > 1.6 && p.z < 4.9 && p.y > 3.8 && p.y < 4.4) return true;
	if (p.z > -4.45 && p.z < -3.95 && arch(p.x, p.y, 0.52, 4.0, 5.9)) return true;
	if (p.z < -9.7 && (arch(abs(p.x) - 1.89, p.y, 0.53, 6.2, 7.36) || arch(abs(p.x) - 0.67, p.y, 0.53, 6.2, 7.36))) return true;
	if (abs(p.x) > 2.2 && p.z < -7.6) {
		float lean = (6.4 - p.y) * 0.16;
		if (arch(p.z + 9.82 - lean, p.y, 0.33, 5.95, 7.12) || arch(p.z + 9.04 - lean, p.y, 0.33, 5.82, 6.93) || arch(p.z + 8.24 - lean, p.y, 0.33, 5.62, 6.76)) return true;
	}
	if (abs(p.x) > 2.3 && p.y > 2.2 && p.y < 2.95 && (abs(p.z + 2.25) < 0.36 || abs(p.z - 0.5) < 0.36 || abs(p.z - 5.8) < 0.36)) return true;   // Schussluken, siehe ShipDeck.GUNS
	return false;
}
// Exact bounds of the three connected lantern meshes in ship.glb (metres).
bool stern_lantern(vec3 p) {
	return (abs(p.x)<0.50 && p.y>9.15 && p.z<-10.56 && p.z>-11.28)
		|| (abs(abs(p.x)-2.509)<0.50 && p.y>8.80 && p.z<-10.27 && p.z>-10.99);
}
void fragment() {
	if (hide_outer_shell && FRONT_FACING && at.y < (at.z > 7.0 ? 4.95 : 4.27)) discard;
	if (deck_lanterns && stern_lantern(at)) {
		vec3 o = texture(old, UV).rgb;
		// Keep the original painted metal and glass; never sample wood or its normals.
		float glass_height = at.y - (abs(at.x)<0.50 ? 9.157 : 8.813);
		float glass = smoothstep(0.38,0.42,glass_height)*(1.0-smoothstep(1.13,1.18,glass_height));
		float shine = smoothstep(0.15,0.55,dot(o,vec3(0.333)));
		ALBEDO = mix(o*vec3(0.75,0.71,0.62),mix(o,vec3(0.96,0.65,0.24),0.65),glass*0.75);
		METALLIC = mix(0.75,0.0,glass);
		ROUGHNESS = mix(0.48,0.28,glass);
		EMISSION = vec3(0.9,0.48,0.12)*glass*(0.2+shine*0.35);
	} else {
	if (!plain && !spar && open(at)) discard;
	vec3 n = normalize(up);
	vec3 a = abs(n);
	vec3 o = plain ? vec3(0.3) : texture(old, UV).rgb;
	float gold = smoothstep(0.44, 0.54, o.g / max(o.r, 0.01)) * smoothstep(0.02, 0.08, o.r - o.b * 2.4) * smoothstep(0.05, 0.2, o.g);
	bool room = (below == 1.0 && at.y < 4.35) || (below == 2.0 && at.z < -4.0 && at.y < 7.1);
	if (room) gold = 0.0;   // die Zierfarbe von außen soll innen nicht durchscheinen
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
	c *= mix(0.62, 1.0, smoothstep(0.0, 3.2, at.y));   // nasses Holz am Kiel
	ALBEDO = c;
	ROUGHNESS = mix(0.82, 0.42, gold);
	METALLIC = gold * 0.45;
	SPECULAR = room ? 0.08 : 0.35;
	if (room) ROUGHNESS = 1.0;
	m = m * 2.0 - 1.0;
	mat3 view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	view /= length(view[0]);
	NORMAL = normalize(NORMAL + (FRONT_FACING ? 1.0 : -1.0) * (view * (t * m.x + b * m.y)) * 0.9);
	}
}
"""

const CLOTH := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;   // das Modell hat zwei Lagen Tuch, sie würden sich fleckig beschatten
uniform sampler2D cloth : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloth_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dye : source_color = vec3(1.0);
uniform float reef = 0.0;   // unteres Segel aufgeholt, damit man vom Steuer aus voraus sieht
uniform float furl = 0.0;   // obere Segel aufgeholt, ohne Fahrt
varying vec3 at;
void vertex() {
	at = VERTEX;
	float yard = VERTEX.y < 6.0 ? 6.35 : (VERTEX.y < 10.1 ? 10.2 : 12.3);
	float k = VERTEX.y < 6.0 ? reef : furl * 0.75;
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
	vec2 uv = at.xy * 3.4;
	float weave = texture(cloth, uv).r;
	float k = abs(fract(at.x / 0.62 + 0.5) - 0.5) * 0.62;   // Bahnen, in der Mitte vernäht
	float seam = 1.0 - smoothstep(0.012, 0.022, k);
	float stitch = step(0.45, fract(at.y * 14.0)) * (1.0 - smoothstep(0.003, 0.006, abs(k - 0.014)));
	float dirt = noise(at.xy * 1.1) * 0.6 + noise(at.xy * 4.3) * 0.4;
	vec3 c = mix(vec3(0.76, 0.68, 0.52), vec3(0.55, 0.45, 0.3), smoothstep(0.42, 0.9, dirt) * 0.75);
	c *= 0.62 + weave * 0.85;
	c *= 1.0 - seam * 0.2 - stitch * 0.3;
	ALBEDO = c * dye;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	BACKLIGHT = vec3(0.3, 0.25, 0.17);
	if (dot(NORMAL, VIEW) < 0.0) {   // die Felder des Modells zeigen mal nach vorn, mal nach hinten
		NORMAL = -NORMAL;
	}
	vec3 m = texture(cloth_n, uv).xyz * 2.0 - 1.0;
	mat3 view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	view /= length(view[0]);
	NORMAL = normalize(NORMAL + view * vec3(m.x + sign(fract(at.x / 0.62 + 0.5) - 0.5) * seam * 0.35, m.y, 0.0) * 0.7);
}
"""

## Fenster des Modells: Mitten der vier Bögen am Heck, Ort (z, y) der Seitenfenster
const STERN := [-1.89, -0.67, 0.67, 1.89]
const FLANK := [[-9.8, 6.53], [-9.02, 6.37], [-8.2, 6.19]]

static var mats := {}
static var plain_mat: ShaderMaterial

## Holz für nachgebaute Teile
static func plain() -> ShaderMaterial:
	if plain_mat == null:
		plain_mat = _mat(WOOD, {"plain": true, "hull": "hull", "hull_n": "hull_n", "deck": "deck", "deck_n": "deck_n", "pole": "mast", "pole_n": "mast_n"})
	return plain_mat

## Wie weit die Segel aufgeholt sind, 0 bis 1
static func trim(cloth: ShaderMaterial, reef: float, furl: float) -> void:
	cloth.set_shader_parameter("reef", reef)
	cloth.set_shader_parameter("furl", furl)

static func _mat(code: String, set_: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = CelLook.shader_code(code)
	for k in set_:
		m.set_shader_parameter(k, set_[k] if not set_[k] is String else load("res://textures/ship_%s.jpg" % set_[k]))
	return m

## Liefert das Segeltuch. Jedes Schiff hat sein eigenes, denn jedes setzt seine Segel für sich.
static func apply(model: Node3D) -> ShaderMaterial:
	var cloth: ShaderMaterial = null
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var o: StandardMaterial3D = mi.mesh.surface_get_material(i)
			var key:=o.resource_name+("/deck" if mi.name=="deck" else "")
			if not mats.has(key):
				mats[key] = _mat(CLOTH, {"cloth": "sail", "cloth_n": "sail_n"}) if o.resource_name == "Material.002" else _mat(WOOD, {
					"old": o.albedo_texture, "spar": o.resource_name == "Upperr1", "deck_lanterns": mi.name=="deck",
					"hull": "hull", "hull_n": "hull_n", "deck": "deck", "deck_n": "deck_n", "pole": "mast", "pole_n": "mast_n"})
			var m: ShaderMaterial = mats[key]
			if o.resource_name == "Material.002":
				if cloth == null:
					cloth = m.duplicate()
				m = cloth
			mi.set_surface_override_material(i, m)
	return cloth
