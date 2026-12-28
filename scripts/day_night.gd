class_name DayNight
extends Node3D
## Tag und Nacht. n läuft von 0 (heller Tag) über Abendrot bis 1 (Mondnacht).

var sun := DirectionalLight3D.new()
var we := WorldEnvironment.new()
var sky := ShaderMaterial.new()
var night := 0.0
var diving := false
var cave := 0.0   # 1: im Stollen, dort leuchten nur die Lampen

## Das Himmelsfoto umspannt die halbe Runde und wird für die andere Hälfte gespiegelt, so gibt es keine Naht.
## Abends sieht man es, wie es ist. Am Tag geben seine Wolken weisse Wolken vor blauem Himmel.
const SKY := """
shader_type sky;
uniform sampler2D photo : source_color, filter_linear, repeat_disable;
uniform vec3 top : source_color;
uniform vec3 horizon : source_color;
uniform float dusk = 0.0;
uniform float dark = 0.0;
float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 c = mix(horizon, top, pow(h, 0.55));
	float turn = atan(EYEDIR.x, -EYEDIR.z) / PI + TIME * 0.0004;
	float u = abs(fract(turn * 0.5 + 0.25) * 2.0 - 1.0);
	float up = asin(clamp(h, 0.0, 1.0)) / 1.35;
	vec3 p = textureLod(photo, vec2(u, 0.95 - up * 0.95), 0.0).rgb;
	float edge = 1.0 - smoothstep(0.7, 1.0, up);
	float cloud = smoothstep(-0.2, 0.22, p.r - p.b) * edge * smoothstep(0.02, 0.2, up);
	c = mix(c, vec3(1.0, 0.98, 0.96) * mix(1.0, 0.1, dark), cloud * 0.9 * (1.0 - dusk));
	c = mix(c, mix(top, p, edge), dusk);
	if (LIGHT0_ENABLED) {
		float d = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		float disc = smoothstep(0.99955, 0.9997, d) * (1.0 - cloud * 0.6) + pow(d, 400.0) * 0.35 * (1.0 - dark) + pow(d, 24.0) * 0.12;
		c += LIGHT0_COLOR * disc * mix(1.0, 0.8, dark);
	}
	if (dark > 0.0 && !AT_CUBEMAP_PASS) {
		vec3 g = EYEDIR * 160.0, cell = floor(g);
		float s = step(0.9965, hash(cell)) * smoothstep(0.5, 0.1, length(fract(g) - 0.5));
		c += s * dark * dark * smoothstep(0.02, 0.25, h) * (1.0 - cloud);
	}
	COLOR = c;
}
"""

func _ready() -> void:
	sky.shader = Shader.new()
	sky.shader.code = SKY
	sky.set_shader_parameter("photo", load("res://ui/himmel.jpg"))
	sun.shadow_enabled = Cfg.quality > 0
	sun.directional_shadow_max_distance = 60.0 if Cfg.quality < 2 else 90.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = sky
	e.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_density = 0.0011
	e.fog_sky_affect = 0.0
	e.ssao_enabled = Cfg.quality > 1
	e.glow_enabled = Cfg.quality > 0
	e.glow_intensity = 0.5
	we.environment = e
	add_child(we)
	_apply(0.0)

func update(g: Game) -> void:
	var t := g.daytime()
	var n := smoothstep(0.55, 0.72, t) if t < 0.85 else 1.0 - smoothstep(0.9, 1.0, t)
	var cam := get_viewport().get_camera_3d()
	var under := cam != null and cam.global_position.y < Terrain.WATER - 0.05
	var deep := cam != null and g.isle_of(cam.global_position).inside_mine(cam.global_position)
	cave = move_toward(cave, float(deep), get_process_delta_time() * 1.5)
	we.environment.ambient_light_energy = lerpf(0.85, 0.22, cave)
	if absf(night - n) > 0.0005 or under != diving:
		night = n
		_apply(n)
		diving = under
		_dive()

func _apply(n: float) -> void:
	# 0 = Vormittag, 0.75 = Abendrot, 1 = Mondnacht
	var dusk := smoothstep(0.35, 0.78, n) * (1.0 - smoothstep(0.82, 1.0, n))
	var dark := smoothstep(0.72, 1.0, n)
	sun.rotation_degrees = Vector3(lerpf(-52, -7, minf(n / 0.85, 1.0)) if dark < 0.5 else -48.0, -35 + n * 40, 0)
	sun.light_color = Color(1, 0.95, 0.86).lerp(Color(1, 0.7, 0.52), dusk).lerp(Color(0.55, 0.68, 1.0), dark)
	sun.light_energy = lerpf(1.0, 0.85, dusk) * absf(1.0 - dark * 2.0) * lerpf(1.0, 0.38, dark)
	var e := we.environment
	e.ambient_light_color = Color(0.62, 0.7, 0.82).lerp(Color(0.62, 0.48, 0.5), dusk).lerp(Color(0.34, 0.42, 0.6), dark)
	var top := Color(0.08, 0.34, 0.76).lerp(Color(0.33, 0.5, 0.72), dusk).lerp(Color(0.012, 0.02, 0.06), dark)
	var horizon := Color(0.5, 0.74, 0.92).lerp(Color(0.62, 0.52, 0.68), dusk).lerp(Color(0.05, 0.08, 0.15), dark)
	for e_ in [["top", top], ["horizon", horizon], ["dusk", dusk], ["dark", dark]]:
		sky.set_shader_parameter(e_[0], e_[1])
	e.fog_light_color = horizon

## Unter Wasser: blauer Dunst, gedämpfter Ton
func _dive() -> void:
	var e := we.environment
	var day := lerpf(1.0, 0.16, smoothstep(0.5, 1.0, night))
	e.fog_density = 0.055 if diving else 0.0011
	e.fog_sky_affect = 1.0 if diving else 0.0
	if diving:
		e.fog_light_color = Color(0.03, 0.3, 0.42) * day
		e.ambient_light_color = Color(0.35, 0.75, 0.85)
	Sfx.muffle(diving)
