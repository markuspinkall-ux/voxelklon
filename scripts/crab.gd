class_name Crab
extends StaticBody3D
## Krabbe am Strand. Der Server bewegt sie, die Clients zeigen sie nur an.

var id := 0
var game: Game
var isle: Terrain        # die Insel, auf der sie lebt
var hp := Catalog.CRAB_HP
var health_meter

func max_hp()->float:return Catalog.CRAB_HP
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var model: Node3D
var goal := Vector3.ZERO
var wait := 0.0
var angry := 0.0
var pinch := 0.0
var flash := 0.0
var anim: AnimationPlayer
var pace := 0.0

func _ready() -> void:
	collision_layer = Catalog.L_CRAB
	collision_mask = 0
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = _shape()
	c.shape = b
	c.position.y = b.size.y / 2.0
	add_child(c)
	net_pos = position
	goal = position
	if game.visual and not self is NightSkeleton:
		health_meter=preload("res://scripts/creature_meter.gd").new()
		health_meter.setup(_shape().y+.25)
		add_child(health_meter)
	if game.visual and Catalog.has_model(_model()):
		model = Catalog.scene(_model())
		add_child(model)
		anim = model.find_child("AnimationPlayer", true, false)
		if anim:
			for n in anim.get_animation_list():
				anim.get_animation(n).loop_mode = Animation.LOOP_NONE if n in ["bite", "die"] else (Animation.LOOP_PINGPONG if n == "move" else Animation.LOOP_LINEAR)
			anim.play(anim.get_animation_list()[0])
			anim.seek(randf() * 2.0)
		for mi in model.find_children("*", "GeometryInstance3D", true, false):
			mi.visibility_range_end = 75.0

func _shape() -> Vector3:
	return Vector3(0.75, 0.45, 0.65)

func _model() -> String:
	return "crab"

func _animate(moved: float, _dt: float) -> void:
	anim.speed_scale = moved * 1.3

func _process(dt: float) -> void:
	if health_meter:health_meter.update_hp(hp,max_hp())
	if not game.is_server:
		position = position.lerp(net_pos, minf(1, dt * 12))
		rotation.y = lerp_angle(rotation.y, net_yaw, minf(1, dt * 10))
	if model:
		var moved := minf(position.distance_to(_last) / maxf(dt, 0.001), 4.0)
		_last = position
		pace = lerpf(pace, moved, minf(1.0, dt * 8.0))   # Meldungen kommen stoßweise
		_animate(pace, dt)
		flash = maxf(0.0, flash - dt * 4.0)
		model.scale = Vector3.ONE * (1.0 + flash * 0.15)

var _last := Vector3.ZERO

func hurt(dmg: float, by: Vector3) -> void:
	hp -= dmg
	wait = 0.0
	angry = 6.0 if game.rng.randf() < 0.6 else 0.0
	if angry == 0.0:
		_flee(by)

func _flee(from: Vector3) -> void:
	var away := (position - from) * Vector3(1, 0, 1)
	goal = _beach(position + away.normalized().rotated(Vector3.UP, game.rng.randf_range(-0.9, 0.9)) * 7.0)

## Nächster Punkt auf dem Strandstreifen
func _beach(p: Vector3) -> Vector3:
	return isle.coast_at(isle.angle_of(p), clampf(isle.from_mid(p) - isle.shore(isle.angle_of(p)), -11.0, 1.5))

func think(dt: float) -> void:
	angry -= dt
	pinch -= dt
	wait -= dt
	var near: Player = null
	var dist := 9.0
	for id_ in game.players:
		var p: Player = game.players[id_]
		if game.stats.has(id_) and game.stats[id_].alive and p.net_pos.distance_to(position) < dist:
			dist = p.net_pos.distance_to(position)
			near = p
	var speed := 0.7
	if near and angry > 0.0:
		goal = near.net_pos
		speed = 3.1
		if dist < 1.3:
			goal = position
			if pinch <= 0.0:
				pinch = 1.4
				game.hurt_player(near.peer, 6.0, position)
	elif near and dist < 3.6:
		if goal.distance_to(near.net_pos) < 4.0:
			_flee(near.net_pos)
		speed = 2.7
		wait = 0.0
	elif position.distance_to(goal) < 0.3:
		if wait < -20.0:
			wait = game.rng.randf_range(1.0, 5.0)
		elif wait <= 0.0:
			goal = _beach(position + Vector3(game.rng.randf_range(-6, 6), 0, game.rng.randf_range(-6, 6)))
			wait = -21.0
	if wait > 0.0:
		return
	var step := (goal - position) * Vector3(1, 0, 1)
	if step.length() < 0.05:
		return
	var to := position + step.normalized() * minf(speed * dt, step.length())
	position = isle.at(to.x, to.z)
	# Krabben laufen seitwärts, angreifende von vorn
	rotation.y = lerp_angle(rotation.y, atan2(step.x, step.z) + (0.0 if angry > 0.0 else PI / 2), minf(1.0, dt * 8.0))
