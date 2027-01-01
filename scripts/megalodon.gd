class_name Megalodon
extends Node3D
## Server-authoritative second arena. A telegraphed charge can miss a moving ship.
enum {HUNT, WINDUP, LUNGE, RECOVER, DEAD}
const HP := 32
const MORE := 10
const LENGTH := 42.0
const NOSE := LENGTH * 0.46
const LOOT := [["gold", 110, 150], ["ball", 12, 16], ["wood", 14, 20], ["ore", 8, 12]]
var game: Game
var zone: Dictionary
var hp := HP
var top := HP
var crowd := 1
var mode := HUNT
var mode_t := 0.0
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_speed := 0.0
var prey := 0
var side := 1.0
var aim := Vector3.ZERO
var bitten := false
var model: Node3D
var animation: AnimationPlayer

func _ready() -> void:
	net_pos = Vector3(zone.mid.x, 0, zone.mid.y)
	position = net_pos
	if game.visual:
		model = load("res://models/megalodon.glb").instantiate()
		model.scale = Vector3.ONE * (LENGTH / 35.1926)
		model.position.y = -2.0
		add_child(model)
		for a in model.find_children("*", "AnimationPlayer", true, false):
			animation = a
			break
		if animation and animation.has_animation("ArmatureAction"):
			animation.get_animation("ArmatureAction").loop_mode = Animation.LOOP_LINEAR
			animation.play("ArmatureAction")

func shown() -> bool:
	return mode != DEAD or mode_t < 4.0

func grips(_s: Thing) -> bool:
	return false

func sway(s: Thing) -> Vector2:
	if s.id == prey and mode == RECOVER and bitten:
		return Vector2(0, -side * 0.12 * exp(-mode_t * 2.0) * sin(mode_t * 8.0))
	return Vector2.ZERO

func report() -> Array:
	return [net_pos, net_yaw, mode, mode_t, hp, top, prey, net_speed, side, bitten]

func follow(d: Array) -> void:
	net_pos = d[0]
	net_yaw = d[1]
	mode = d[2]
	mode_t = d[3]
	hp = d[4]
	top = d[5]
	prey = d[6]
	net_speed = d[7]
	side = d[8]
	bitten = d[9]

func _target() -> Thing:
	var best: Thing = null
	for s in game.zones.fighters(zone.nr):
		if s.data.get("aboard", []).is_empty() or s.data.has("sinking") or Zones.edge(zone, s.net_pos) > 0.0:
			continue
		if best == null or s.net_pos.distance_to(net_pos) < best.net_pos.distance_to(net_pos):
			best = s
	return best

func _state(m: int) -> void:
	mode = m
	mode_t = 0.0

func _flat(p: Vector3) -> Vector3:
	return Vector3(p.x, 0, p.z)

func _clamp(p: Vector3) -> Vector3:
	var d := Vector2(p.x, p.z) - Vector2(zone.mid)
	d = d.limit_length(float(zone.r) - 5.0)
	return Vector3(zone.mid.x + d.x, 0, zone.mid.y + d.y)

func _turn(to: Vector3, dt: float) -> void:
	var delta := to - net_pos
	if delta.length_squared() > 0.01:
		net_yaw = lerp_angle(net_yaw, atan2(delta.x, delta.z), minf(1, dt * 3.0))

func _move(to: Vector3, speed: float, dt: float) -> void:
	var old := net_pos
	_turn(to, dt)
	net_pos = _clamp(net_pos.move_toward(to, speed * dt))
	net_speed = (net_pos - old).length() / maxf(dt, 0.001)

func think(dt: float) -> void:
	if not game.is_server:
		return
	mode_t += dt
	if mode == DEAD:
		net_speed = 0.0
		position = net_pos + Vector3.DOWN * minf(mode_t * 2.5, 40.0)
		if mode_t > 15.0:
			game.zones._all("cl_beast", [zone.nr, false])
		return
	var s := _target()
	if s == null:
		net_speed = 0
		_state(HUNT)
		prey = 0
		return
	if prey != s.id:
		prey = s.id
		side = 1.0 if (net_pos - s.net_pos).dot(Vector3(cos(s.net_yaw), 0, -sin(s.net_yaw))) >= 0 else -1.0
		_state(HUNT)
	var n := 0
	for ship in game.zones.fighters(zone.nr):
		n += ship.data.get("aboard", []).size()
	if n > crowd:
		hp += MORE * (n - crowd)
		top += MORE * (n - crowd)
		crowd = n
	var center := _flat(s.net_pos)
	var right := Vector3(cos(s.net_yaw), 0, -sin(s.net_yaw))
	match mode:
		HUNT:
			var spot := _clamp(center + right * side * 48.0)
			if spot.distance_to(center) < 33.0:
				side *= -1.0
				spot = _clamp(center + right * side * 48.0)
			_move(spot, 12.0, dt)
			if net_pos.distance_to(spot) < 3.0:
				_state(WINDUP)
				aim = center
				bitten = false
				game._say_crew(s.crew, "Der Megalodon holt zum Biss aus! Weicht aus oder feuert auf ihn!", Color(1, .5, .35))
		WINDUP:
			net_speed = 0
			_turn(aim, dt)
			if mode_t >= 2.5:
				_state(LUNGE)
		LUNGE:
			# Keep the initial aim: steering away can evade this bite.
			_move(aim, 24.0, dt)
			var mouth := net_pos + Vector3(sin(net_yaw), 0, cos(net_yaw)) * NOSE
			var contact := Vector3(mouth.x, s.position.y + 2.05, mouth.z)
			if ShipDeck.gap(s.position, s.rotation.y, contact) < 2.2:
				bitten = true
				game.battle._hit(s, contact, -1)
				game._say_crew(s.crew, "Megalodon-Biss! Repariert den Rumpf!", Color(1, .5, .35))
				_state(RECOVER)
			elif mode_t > 2.4 or net_pos.distance_to(aim) < NOSE - 4.0:
				_state(RECOVER)
		RECOVER:
			_move(_clamp(center + right * side * 55.0), 8.0, dt)
			if mode_t > 7.0:
				_state(HUNT)
	position = net_pos
	rotation.y = net_yaw

func struck(p: Vector3) -> bool:
	if hp <= 0 or mode == DEAD:
		return false
	var q := (p - net_pos).rotated(Vector3.UP, -net_yaw)
	# Body, head and dorsal fin; not an enormous invisible spherical hitbox.
	return pow(q.x / 6.0, 2) + pow((q.y + 1.5) / 5.5, 2) + pow(q.z / 20.0, 2) <= 1.0 or (absf(q.x) < 1.1 and q.y > 0 and q.y < 6.0 and absf(q.z) < 4.0)

func wound(_p: Vector3, by: int) -> void:
	if not game.is_server or hp <= 0:
		return
	var s: Thing = game.ships.get(by)
	if s == null or s.crew != game.zones.state[zone.nr].crew:
		return
	hp -= 1
	game.zones.stir(zone.nr)
	if hp == 0:
		_state(DEAD)
		game.zones.won(zone.nr)
		# Permanent crew entitlement for the VOC ship.
		game.crews[s.crew]["megalodon_blueprint_unlocked"] = true
		game.battle.stow(s, LOOT)
		game._share_crews()
		game.save()
		game._say_crew(s.crew, "Der Megalodon ist besiegt! VOC-Blaupause freigeschaltet. Am eigenen Bauplantisch die Blaupause in die Hand nehmen und E drücken.", Color(1, .9, .5))
		for o in s.data.aboard:
			game._one(o, "cl_sound", ["win", game.players[o].net_pos])

func _process(dt: float) -> void:
	if not game.is_server:
		mode_t += dt
		position = position.lerp(net_pos + Vector3.DOWN * (minf(mode_t * 2.5, 40.0) if mode == DEAD else 0.0), minf(dt * 10.0, 1.0))
		rotation.y = lerp_angle(rotation.y, net_yaw, minf(dt * 10.0, 1.0))
	if animation:
		animation.speed_scale = 1.8 if mode == LUNGE else (0.25 if mode == DEAD else 0.8)
