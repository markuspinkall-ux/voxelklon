class_name DayNight
extends Node3D
## Während der Vorbereitung wandert die Sonne zum Horizont, angegriffen wird nachts.

var sun := DirectionalLight3D.new()
var we := WorldEnvironment.new()
var sky := ProceduralSkyMaterial.new()
var lamps: Array = []
var night := 0.0

func _ready() -> void:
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
	e.fog_density = 0.0016
	e.ssao_enabled = Cfg.quality > 1
	e.glow_enabled = Cfg.quality > 0
	e.glow_intensity = 0.5
	we.environment = e
	add_child(we)
	_apply(0.0)

func update(g: Game, dt: float) -> void:
	var want := 0.0
	match g.phase:
		Game.LOBBY: want = 0.15
		Game.BUILD: want = pow(1.0 - g.time_left / g.phase_len, 1.6)
		Game.WAVE, Game.PAUSE, Game.LOST: want = 1.0
		Game.WON: want = 0.2
	var old := night
	night = move_toward(night, want, dt * 0.15)
	if absf(night - old) > 0.00001:
		_apply(night)

func _apply(n: float) -> void:
	# 0 = Vormittag, 0.75 = Abendrot, 1 = Mondnacht
	var dusk := smoothstep(0.35, 0.78, n) * (1.0 - smoothstep(0.82, 1.0, n))
	var dark := smoothstep(0.72, 1.0, n)
	sun.rotation_degrees = Vector3(lerpf(-52, -7, minf(n / 0.85, 1.0)) if dark < 0.5 else -48.0, -35 + n * 40, 0)
	sun.light_color = Color(1, 0.95, 0.86).lerp(Color(1, 0.55, 0.28), dusk).lerp(Color(0.55, 0.68, 1.0), dark)
	sun.light_energy = lerpf(1.25, 0.9, dusk) * absf(1.0 - dark * 2.0) * lerpf(1.0, 0.38, dark)
	var e := we.environment
	e.ambient_light_color = Color(0.62, 0.7, 0.82).lerp(Color(0.62, 0.48, 0.5), dusk).lerp(Color(0.34, 0.42, 0.6), dark)
	e.ambient_light_energy = lerpf(0.6, 0.62, dark)
	sky.sky_top_color = Color(0.16, 0.36, 0.68).lerp(Color(0.25, 0.25, 0.45), dusk).lerp(Color(0.015, 0.025, 0.07), dark)
	sky.sky_horizon_color = Color(0.6, 0.72, 0.82).lerp(Color(0.95, 0.52, 0.3), dusk).lerp(Color(0.06, 0.09, 0.16), dark)
	sky.ground_horizon_color = sky.sky_horizon_color
	sky.ground_bottom_color = sky.sky_horizon_color * 0.5
	sky.sun_angle_max = 8.0
	e.fog_light_color = sky.sky_horizon_color
	for l in lamps:
		l.light_energy = 2.2 * smoothstep(0.4, 0.8, n)
