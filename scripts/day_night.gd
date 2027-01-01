class_name DayNight
extends Node3D
## Tag und Nacht. n läuft von 0 (heller Tag) über Abendrot bis 1 (Mondnacht).

var sun := DirectionalLight3D.new()
var we := WorldEnvironment.new()
var sky := ShaderMaterial.new()
var night := 0.0
var diving := false
var gloom := 0.0  # Wolkendecke, von Weather
var cave := 0.0   # 1: im Stollen, dort leuchten nur die Lampen

## Gezeichneter, nahtloser Himmel: helle Cumuluswolken mit farbigen Schatten.
## Der alte Tag-/Nacht- und Wetterzyklus sowie die Wasserbeleuchtung bleiben erhalten.
const SKY := """
shader_type sky;
uniform vec3 top : source_color;
uniform vec3 horizon : source_color;
uniform float dusk = 0.0;
uniform float dark = 0.0;
uniform float gloom = 0.0;
uniform float flash = 0.0;
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)), dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + vec2(1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}
float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
// Discrete cumulus banks in angular coordinates, no perspective-stretched noise.
float rnd(float x) { return fract(sin(x * 91.73 + 17.11) * 43758.5453); }
float ellipse(vec2 p, vec2 c, vec2 r) {
	return length((p-c)/r)-1.0;
}
float soft_union(float a, float b, float k) {
	float t = clamp(0.5 + 0.5 * (b-a)/k, 0.0, 1.0);
	return mix(b,a,t)-k*t*(1.0-t);
}
float cloud_density(vec2 p, float seed) {
	// Flattened lower edge, rounded overlapping domes of different heights.
	float d = ellipse(p,vec2(0.0,0.12),vec2(0.92,0.19));
	d = soft_union(d,ellipse(p,vec2(-0.57,0.32),vec2(0.37,0.29)),0.13);
	d = soft_union(d,ellipse(p,vec2(-0.25,0.49),vec2(0.35,0.43)),0.14);
	d = soft_union(d,ellipse(p,vec2(0.13,0.55 + rnd(seed+3.0)*0.20),vec2(0.40,0.46)),0.15);
	d = soft_union(d,ellipse(p,vec2(0.48,0.32),vec2(0.34,0.29)),0.13);
	d = soft_union(d,ellipse(p,vec2(0.80,0.16),vec2(0.25,0.13)),0.10);
	return max(d + (vnoise(p*10.0+seed)-0.5)*0.035, -p.y-0.015);
}
vec2 cloud_bank(float az, float el, float count, float base, float height, float width, float seed) {
	float cell = az*count/6.2831853;
	float nearest = floor(cell);
	vec2 result = vec2(0.0);
	for (int offset=-1; offset<=1; offset++) {
		float slot = nearest+float(offset);
		float key = mod(slot,count)+seed;
		if (rnd(key+31.0)<0.32) { continue; }
		float shift = 0.5+(rnd(key+2.0)-0.5)*0.24;
		float x = (cell-slot-shift)*6.2831853/count;
		float size = mix(0.77,1.20,rnd(key+5.0));
		float y = el-base-(rnd(key+11.0)-0.5)*height*0.55;
		vec2 p = vec2(x/(width*size),y/(height*size));
		p.x *= rnd(key+3.0)>0.5 ? 1.0 : -1.0;
		float d = cloud_density(p,key);
		float mask = (1.0-smoothstep(-0.035,0.025,d))*smoothstep(0.0,0.025,el);
		float shade = smoothstep(0.16,0.38,p.y+vnoise(p*3.1+key)*0.18);
		float light = mix(0.40,1.0,shade);
		if (mask > result.x) { result = vec2(mask,light); }
	}
	return result;
}
void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 c = mix(horizon, top, pow(h, 0.50));
	float az = atan(EYEDIR.z,EYEDIR.x) + TIME*0.0014;
	float el = asin(clamp(EYEDIR.y,-1.0,1.0));
	vec2 banks = cloud_bank(az,el,18.0,0.045,0.065,0.12,12.0);
	vec2 mid = cloud_bank(az,el,11.0,0.16,0.14,0.22,151.0);
	vec2 high = cloud_bank(az,el,7.0,0.39,0.25,0.34,321.0);
	vec2 zenith = cloud_bank(az,el,4.0,0.85,0.24,0.40,451.0);
	if(mid.x>banks.x) { banks=mid; }
	if(high.x>banks.x) { banks=high; }
	if(zenith.x>banks.x) { banks=zenith; }
	float cloud = banks.x;
	vec3 shade = vec3(0.58,0.70,0.84);
	vec3 cream = vec3(1.0,0.97,0.91);
	vec3 cloud_color = mix(shade,cream,banks.y);
	cloud_color = mix(cloud_color, vec3(1.0, 0.64, 0.39), dusk * 0.45);
	cloud_color = mix(cloud_color, vec3(0.065, 0.095, 0.17), dark * 0.94);
	c = mix(c, cloud_color, cloud);
	if (LIGHT0_ENABLED) {
		float d = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		float disc = (1.0 - gloom) * smoothstep(0.99955, 0.9997, d) * (1.0 - cloud * 0.6) + pow(d, 400.0) * 0.35 * (1.0 - dark) + pow(d, 24.0) * 0.12;
		c += LIGHT0_COLOR * disc * mix(1.0, 0.8, dark);
	}
	if (dark > 0.0 && !AT_CUBEMAP_PASS) {
		vec3 g = EYEDIR * 160.0, cell = floor(g);
		float s = step(0.9965, hash(cell)) * smoothstep(0.5, 0.1, length(fract(g) - 0.5));
		c += (1.0 - gloom) * s * dark * dark * smoothstep(0.02, 0.25, h) * (1.0 - cloud);
	}
	if (gloom > 0.0) {   // geschlossene Wolkendecke, zieht langsam vorbei
		vec2 storm_q = EYEDIR.xz / (h + 0.18) * 1.4 + TIME * 0.012;
		float storm_noise = vnoise(storm_q) * 0.5 + vnoise(storm_q * 2.1 + 3.0) * 0.28 + vnoise(storm_q * 4.3 - TIME * 0.02) * 0.15 + vnoise(storm_q * 9.0) * 0.07;
		vec3 deck = mix(vec3(0.30, 0.34, 0.39), vec3(0.66, 0.70, 0.74), storm_noise) * mix(1.0, 0.62, gloom * gloom);
		deck = mix(vec3(0.55, 0.60, 0.64), deck, smoothstep(0.0, 0.25, h)) * mix(1.0, 0.07, dark) * mix(1.0, 0.75, dusk);
		c = mix(c, deck + flash * vec3(0.24, 0.27, 0.36) * (0.3 + storm_noise), smoothstep(0.0, 0.75, gloom));
	}
	COLOR = c;
}
"""

func _ready() -> void:
	sky.shader = Shader.new()
	sky.shader.code = SKY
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
	var under := cam != null and g.under(cam.global_position)
	var deep := cam != null and g.isle_of(cam.global_position).inside_mine(cam.global_position)
	cave = move_toward(cave, float(deep), get_process_delta_time() * 1.5)
	var w := g.weather
	we.environment.ambient_light_energy = lerpf(0.85 * lerpf(1.0, 0.8, w.cloud), 0.22, cave) + w.flash * 0.7 * (1.0 - cave)
	sky.set_shader_parameter("flash", w.flash)
	if absf(gloom - w.cloud) > 0.004 or (gloom != w.cloud and w.cloud in [0.0, 1.0]):
		gloom = w.cloud
		_apply(n)
		_dive()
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
	sun.light_energy = lerpf(1.0, 0.12, gloom) * lerpf(1.0, 0.85, dusk) * absf(1.0 - dark * 2.0) * lerpf(1.0, 0.38, dark)
	var e := we.environment
	e.ambient_light_color = Color(0.62, 0.7, 0.82).lerp(Color(0.62, 0.48, 0.5), dusk).lerp(Color(0.34, 0.42, 0.6), dark)
	e.ambient_light_color = e.ambient_light_color.lerp(Color(0.62, 0.66, 0.7) * lerpf(1.0, 0.55, dark), gloom * 0.7)
	var top := Color(0.08, 0.34, 0.76).lerp(Color(0.33, 0.5, 0.72), dusk).lerp(Color(0.012, 0.02, 0.06), dark)
	var horizon := Color(0.5, 0.74, 0.92).lerp(Color(0.62, 0.52, 0.68), dusk).lerp(Color(0.05, 0.08, 0.15), dark)
	var clear_day := (1.0 - dusk) * (1.0 - dark) * (1.0 - gloom)
	var painted_top := top.lerp(Color(0.055, 0.31, 0.72), clear_day)
	var painted_horizon := horizon.lerp(Color(0.27, 0.64, 0.90), clear_day)
	for e_ in [["top", painted_top], ["horizon", painted_horizon], ["dusk", dusk], ["dark", dark]]:
		sky.set_shader_parameter(e_[0], e_[1])
	sky.set_shader_parameter("gloom", gloom)
	e.fog_light_color = horizon.lerp(Color(0.5, 0.55, 0.6) * lerpf(lerpf(1.0, 0.75, dusk), 0.08, dark), gloom)

## Unter Wasser: blauer Dunst, gedämpfter Ton
func _dive() -> void:
	var e := we.environment
	var day := lerpf(1.0, 0.16, smoothstep(0.5, 1.0, night))
	e.fog_density = 0.055 if diving else lerpf(0.0011, 0.0042, gloom * gloom)
	e.fog_sky_affect = 1.0 if diving else 0.0
	if diving:
		e.fog_light_color = Color(0.03, 0.3, 0.42) * day
		e.ambient_light_color = Color(0.35, 0.75, 0.85)
	Sfx.muffle(diving)
