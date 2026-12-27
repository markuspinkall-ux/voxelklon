class_name Crab
extends StaticBody3D
## Krabbe am Strand. Der Server bewegt sie, die Clients zeigen sie nur an.

var id := 0
var game: Game
var hp := Catalog.CRAB_HP
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var model: Node3D
var goal := Vector3.ZERO
var wait := 0.0
var angry := 0.0
var pinch := 0.0
var flash := 0.0
var walk := 0.0

func _ready() -> void:
	collision_layer = Catalog.L_CRAB
	collision_mask = 0
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.75, 0.45, 0.65)
	c.shape = b
	c.position.y = 0.22
	add_child(c)
	net_pos = position
	goal = position
	if game.visual:
		model = Catalog.scene("crab")
		add_child(model)
		for mi in model.find_children("*", "GeometryInstance3D", true, false):
			mi.visibility_range_end = 75.0

func _process(dt: float) -> void:
	if not game.is_server:
		position = position.lerp(net_pos, minf(1, dt * 12))
		rotation.y = lerp_angle(rotation.y, net_yaw, minf(1, dt * 10))
	if model:
		var moved := minf(position.distance_to(_last) / maxf(dt, 0.001), 4.0)
		_last = position
		walk += moved * dt * 14.0
		model.position.y = absf(sin(walk)) * 0.025 * minf(moved, 1.5)
		model.rotation.z = sin(walk) * 0.05 * minf(moved, 1.5)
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
	var a := Vector2(p.x, p.z).angle()
	var r := clampf(Vector2(p.x, p.z).length(), 0.0, 96.0)
	var s := game.terrain.shore(a)
	r = clampf(r, s - 11.0, s + 1.5)
	var d := Vector2.from_angle(a) * r
	return game.terrain.at(d.x, d.y)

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
	position = game.terrain.at(to.x, to.z)
	# Krabben laufen seitwärts, angreifende von vorn
	rotation.y = lerp_angle(rotation.y, atan2(step.x, step.z) + (0.0 if angry > 0.0 else PI / 2), minf(1.0, dt * 8.0))
