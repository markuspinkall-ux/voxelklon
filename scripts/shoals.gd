class_name Shoals
extends Node3D
## Fischschwärme im flachen Wasser und über den Riffen der Insel, an der man gerade ist. Reine Zierde: Sie haben keinen Körper, deshalb trifft
## sie kein Speer, und jeder Rechner lässt seine eigenen schwimmen. Die Fische zum Jagen stehen in fish.gd.

const COUNT := 20            # die ersten beiden Drittel an den Riffen, die übrigen dicht am Ufer
const AT_REEF := 12
const KINDS := {   # Länge in Metern, Fische je Schwarm, Tempo, wie weit der Schwarm auseinandergeht
	"tang_yellow": {"len": 0.22, "n": [26, 42, 60], "speed": 0.55, "wide": 1.7},
	"tang_blue": {"len": 0.23, "n": [22, 34, 48], "speed": 0.55, "wide": 1.6},
	"idol": {"len": 0.21, "n": [10, 15, 20], "speed": 0.45, "wide": 1.3},
	"clownfish": {"len": 0.12, "n": [10, 15, 20], "speed": 0.3, "wide": 0.95},
}
const OUT := [4.5, 9.0]      # Abstand vom Ufer: 0,6 bis 1,2 m Wasser
const REEF_OUT := 17.5       # weiter hinaus ziehen auch die Riffschwärme nicht: 2,3 m Wasser
const SHY := 2.6             # wer näher kommt, scheucht sie auf
const AWAY := 42.0           # weiter weg stehen sie still und man sieht sie nicht
const NEAR := 11.0           # weiter weg genügt jedes dritte Bild
const MIN_DEEP := 0.45       # flacher wird es ihnen nie
const MAX_DEEP := 2.3        # ab hier drängt es sie zurück ins Flache

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float warm = 0.0;
void vertex() {
	float k = clamp(VERTEX.z + 0.5, 0.0, 1.0);   // Modell ist 1 lang: 0 am Maul, 1 am Schwanz
	VERTEX.x += sin(INSTANCE_CUSTOM.x - k * 3.6) * (0.012 + k * k * 0.085);
	VERTEX.x += sin(INSTANCE_CUSTOM.y) * COLOR.r * 0.05 * sign(VERTEX.x);   // Brustflossen
}
void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	// Unter Wasser ist das Licht im Spiel fast ohne Rot, so nah an der Oberfläche leuchten die Farben aber noch
	EMISSION = ALBEDO * vec3(0.62, 0.2, 0.06) * warm;
	ROUGHNESS = 0.4;
	SPECULAR = 0.4;
}
"""

class Shoal:
	var kind := ""
	var reef: Reef                     # leer: zieht am Ufer entlang
	var floor_up := 0.0                # so hoch ist der Fels unter dem Schwarm
	var owed := 0.0                    # Zeit, die er in der Ferne noch nachholt
	var show: MultiMeshInstance3D
	var mid := Vector3.ZERO
	var goal := Vector3.ZERO
	var way := Vector3.FORWARD
	var scare := 0.0
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var slot := PackedVector3Array()   # Platz im Schwarm, x quer, y Höhe von 0 bis 1, z längs
	var beat := PackedFloat32Array()
	var size := PackedFloat32Array()

var game: Game
var isle: Terrain
var shoals: Array[Shoal] = []
var clock := 0.0
var turn := 0        # zählt die Bilder
var mats: Array[ShaderMaterial] = []
var threats: Array[Vector4] = []    # Ort und Abstand, den sie halten

static func kinds() -> Array:
	return KINDS.keys().filter(func(k): return Catalog.has_model(k))

func _ready() -> void:
	var have := kinds()
	if have.is_empty():
		set_process(false)
		return
	var sh := Shader.new()
	sh.code = CelLook.shader_code(SHADER)
	var looks := {}
	for k in have:
		var src := Catalog.scene(k)
		var mesh: Mesh = src.find_children("*", "MeshInstance3D", true, false)[0].mesh
		src.free()
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tex", mesh.surface_get_material(0).albedo_texture)
		looks[k] = [mesh, mat]
		mats.append(mat)
	for i in COUNT:
		var s := Shoal.new()
		s.kind = have[i % have.size()]
		var n: int = KINDS[s.kind].n[Cfg.quality]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true   # ohne eigene Farbe verrechnet der einfache Grafikweg den Takt mit der Eckpunktfarbe
		mm.mesh = looks[s.kind][0] # do not swap a live MultiMesh between incompatible mesh LODs
		mm.instance_count = n
		s.show = MultiMeshInstance3D.new()
		s.show.multimesh = mm
		s.show.material_override = looks[s.kind][1]
		s.show.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.show.custom_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 6, 16))
		s.show.visibility_range_end = AWAY
		s.show.visible = false
		add_child(s.show)
		for j in n:
			var a := randf() * TAU
			var r := sqrt(randf())
			s.slot.append(Vector3(cos(a) * r * 0.65, randf(), sin(a) * r))
			s.beat.append(randf() * TAU)
			s.size.append(KINDS[s.kind].len * randf_range(0.8, 1.15))
			s.pos.append(Vector3.ZERO)
			s.vel.append(Vector3.ZERO)
		shoals.append(s)

## Auf eine Insel setzen: je zwei Schwärme an einem Riff, die übrigen rund um die Küste
func settle(on: Terrain) -> void:
	isle = on
	var turn := randf() * TAU
	for i in shoals.size():
		var s := shoals[i]
		if i < AT_REEF:
			s.reef = isle.reefs()[i % Reef.COUNT]
			place(s, _over(s.reef))
		else:
			s.reef = null
			place(s, isle.coast_at(turn + (i - AT_REEF + randf_range(-0.3, 0.3)) * TAU / (shoals.size() - AT_REEF), randf_range(OUT[0], OUT[1])))

## Ein Ort über dem Riff, auf der Seite zum Ufer
func _over(r: Reef) -> Vector3:
	var p := isle.mid + r.spot(randf_range(-0.85, 0.85), randf_range(-0.9, (REEF_OUT - r.out) / r.wide))
	return isle.at(p.x, p.y)

func place(s: Shoal, at: Vector3) -> void:
	s.mid = at
	s.scare = 0.0
	_roam(s)
	_ground(s)
	for j in s.pos.size():
		s.pos[j] = _want(s, j, isle.ground(at.x, at.z))
		s.vel[j] = s.way * 0.1
		_render_fish(s,j)
	s.show.position = s.mid
	s.show.visible = false

func _roam(s: Shoal, side := 0.0) -> void:
	if s.reef:
		s.goal = _over(s.reef)
		if side != 0.0:   # auf der Flucht: ans andere Ende
			var p := isle.mid + s.reef.spot(clampf(wrapf(isle.angle_of(s.mid) - s.reef.turn, -PI, PI) * s.reef.far / s.reef.long + signf(side) * 0.7, -1.2, 1.2), randf_range(-0.8, 0.0))
			s.goal = isle.at(p.x, p.y)
		return
	if side == 0.0:
		side = randf_range(0.08, 0.2) * (1.0 if randf() < 0.5 else -1.0)
	s.goal = isle.coast_at(isle.angle_of(s.mid) + side, randf_range(OUT[0], OUT[1]))

func _ground(s: Shoal) -> void:
	s.floor_up = s.reef.lump(Vector2(s.mid.x, s.mid.z) - isle.mid) * 0.8 + 0.3 if s.reef else 0.0

func _outward(p: Vector3) -> Vector3:
	return ((p - Vector3(isle.mid.x, 0, isle.mid.y)) * Vector3(1, 0, 1)).normalized()

## Erlaubte Höhe über dem Grund und unter der Oberfläche
func _level(ground: float, k: float) -> float:
	var low := ground + 0.16
	return lerpf(low, maxf(Terrain.WATER - 0.22, low), k)

## Platz eines Fischs, der Schwarm wogt dabei langsam. Über Felsen und Korallen zieht er höher.
func _want(s: Shoal, j: int, ground: float) -> Vector3:
	var o := s.slot[j]
	var wide: float = KINDS[s.kind].wide * (0.75 if s.scare > 0.0 else 1.0)
	var t := clock * 0.35 + j * 1.7
	var p := s.mid + Vector3(-s.way.z, 0, s.way.x) * (o.x + sin(t) * 0.22) * wide + s.way * (o.z + cos(t * 0.8) * 0.25) * wide * 1.4
	p.y = _level(minf(ground + s.floor_up, Terrain.WATER - 0.9) if s.reef else ground, clampf(o.y * 0.8 + 0.1 + sin(t * 0.7) * 0.1, 0.0, 1.0))
	return p

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not game.ready_to_play or cam == null:
		return
	var near := game.isle_of(cam.global_position)
	if near.state == Terrain.AWAKE and near != isle:
		settle(near)
	if isle == null or isle.state != Terrain.AWAKE:
		for s in shoals:
			s.show.hide()
		return
	dt = minf(dt, 0.1)
	clock += dt
	turn += 1
	var warm := (1.0 if cam.global_position.y < Terrain.WATER else 0.15) * _daylight()
	for m in mats:
		m.set_shader_parameter("warm", warm)
	threats.clear()
	for p in game.players.values():
		if p.position.y < Terrain.WATER + 0.3:
			threats.append(Vector4(p.position.x, p.position.y, p.position.z, SHY))
	for b in game.boats.values():
		threats.append(Vector4(b.position.x, Terrain.WATER, b.position.z, 2.4))
	for b in game.ships.values():
		threats.append(Vector4(b.position.x, Terrain.WATER, b.position.z, 7.0))
	for s in shoals:
		var d := s.mid.distance_to(cam.global_position)
		if d > AWAY + 4.0:
			s.show.hide()
			continue
		s.owed += dt
		if s.show.visible and d > NEAR and s.scare <= 0.0 and (turn + shoals.find(s)) % 3 != 0:
			continue
		_swim(s, minf(s.owed, 0.1))
		s.owed = 0.0
		s.show.show()

func _daylight() -> float:
	return lerpf(1.0, 0.08, smoothstep(0.5, 1.0, game.env.night)) * lerpf(1.0, 0.6, game.weather.cloud)

func _swim(s: Shoal, dt: float) -> void:
	var kind: Dictionary = KINDS[s.kind]
	s.scare -= dt
	for q in threats:
		var d := (s.mid - Vector3(q.x, 0, q.z)) * Vector3(1, 0, 1)
		if s.scare <= 0.4 and d.length() < q.w + 0.6:   # an der Küste entlang fliehen, auf die Seite, auf der sie schon sind
			s.scare = 1.6
			var out := _outward(s.mid)
			_roam(s, 0.16 if Vector3(-out.z, 0, out.x).dot(d) >= 0.0 else -0.16)
	var to := (s.goal - s.mid) * Vector3(1, 0, 1)
	if to.length() < 0.8:
		_roam(s)
		to = (s.goal - s.mid) * Vector3(1, 0, 1)
	var dir := to.normalized()
	if isle.height(s.mid.x, s.mid.z) > Terrain.WATER - MIN_DEEP - 0.15:   # eine Landzunge im Weg: außen herum
		dir = (dir + _outward(s.mid) * 1.6).normalized()
	if dir.length_squared() < 0.01:
		dir = s.way if s.way.length_squared() > 0.01 else Vector3.FORWARD
	s.way = s.way.slerp(dir, minf(1.0, dt * (4.0 if s.scare > 0.0 else 0.9))) if s.way.dot(dir) > -0.98 else (s.way + Vector3(dir.z, 0, -dir.x) * 0.2).normalized()
	var pace: float = kind.speed * (3.6 if s.scare > 0.0 else 0.8 + sin(clock * 0.4 + s.slot[0].x * 9.0) * 0.35)
	s.mid += s.way * pace * dt
	s.show.position = s.mid
	_ground(s)
	var near: Array[Vector2] = []   # nur wer den Schwarm erreichen kann, zählt für die einzelnen Fische
	var reach: Array[float] = []
	for q in threats:
		if Vector2(s.mid.x - q.x, s.mid.z - q.z).length() < q.w + 5.0:
			near.append(Vector2(q.x, q.z))
			reach.append(q.w)
	var top: float = kind.speed * (5.0 if s.scare > 0.0 else 2.2)
	var agile := minf(1.0, dt * (6.0 if s.scare > 0.0 else 2.2))
	var cruise := s.way * pace
	for j in s.pos.size():
		var p := s.pos[j]
		var ground := isle.ground(p.x, p.z)
		var push := (_want(s, j, ground) - p) * 1.6
		for i in near.size():
			var d := Vector2(p.x, p.z) - near[i]
			var l := d.length()
			if l < reach[i]:
				var off := Vector3(d.x, 0, d.y) / maxf(l, 0.05)
				var into := (cruise + push).dot(off)
				if into < 0.0:   # der Schwarm wartet hinter dem Schwimmer: außen herum statt an ihm vorbei
					var side := Vector3(-off.z, 0, off.x)
					push += -off * into + side * (-into if push.dot(side) >= 0.0 else into)
				push += off * (reach[i] - l) * 7.5
		if ground > Terrain.WATER - MIN_DEEP:
			push += _outward(p) * 1.5
		elif ground < Terrain.WATER - MAX_DEEP:   # am Rand des Schwarms abgetrieben: zurück Richtung Ufer
			push += _outward(p) * (ground + MAX_DEEP) * 6.0
		var v := s.vel[j].lerp((cruise + push).limit_length(top), agile)
		s.vel[j] = v
		p += v * dt
		p.y = clampf(p.y, ground + 0.16, maxf(Terrain.WATER - 0.22, ground + 0.16))
		s.pos[j] = p
		var flat := Vector2(v.x, v.z).length()
		s.beat[j] = fmod(s.beat[j] + dt * (4.0 + flat * 13.0), TAU)
		_render_fish(s,j)

## Let Godot pack the transform and custom channels; their buffer layouts
## differ across rendering backends. Never upload uninitialized transforms.
func _render_fish(s: Shoal, j: int) -> void:
	var v := s.vel[j]
	var flat := Vector2(v.x,v.z).length()
	var dir := Vector3(v.x,clampf(v.y,-flat*.4,flat*.4),v.z) if flat>.03 else s.way
	if not dir.is_finite() or dir.length_squared()<.0001:
		dir = Vector3.FORWARD
	var relative := s.pos[j]-s.mid
	var mm := s.show.multimesh
	if not relative.is_finite() or relative.length()>8.0:
		mm.set_instance_transform(j,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
		return
	var b := Basis.looking_at(dir) * s.size[j]
	mm.set_instance_transform(j,Transform3D(b,relative))
	mm.set_instance_color(j,Color.WHITE)
	mm.set_instance_custom_data(j,Color(s.beat[j],fmod(clock*5.0+j,TAU),0.0,1.0))
