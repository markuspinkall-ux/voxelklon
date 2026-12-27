class_name Alien
extends CharacterBody3D
## Gegner. Auf dem Server mit Wegsuche und Angriff, auf Clients nur Anzeige.

var game: Game
var id := 0
var type := ""
var def := {}
var hp := 1.0
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var attacking := false
var slow := 0.0

var model: Node3D
var anim: AnimationPlayer
var limbs := {}
var walk := 0.0
var last := Vector3.ZERO
var flash := 0.0
var shown_hp := 1.0
var dying := -1.0
var meshes: Array = []

# Server
var target := 0          # Spieler oder 0 = Generator
var think := 0.0
var path := PackedVector2Array()
var step := 0
var cool := 0.5
var stuck := 0.0
var side := 0.0
var side_t := 0.0
var grudge := 0
var grudge_t := 0.0
var still := 0.0

func _ready() -> void:
	def = Catalog.ALIENS[type]
	hp = def.hp
	shown_hp = hp
	collision_layer = Catalog.L_ALIEN
	collision_mask = Catalog.SOLID
	floor_max_angle = deg_to_rad(55)
	floor_snap_length = 0.5
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = def.radius
	s.height = def.height
	c.shape = s
	c.position.y = def.height / 2
	add_child(c)
	think = randf() * 0.3
	last = position
	if game.visual:
		_visual()

func _visual() -> void:
	model = Catalog.scene(def.model)
	add_child(model)
	for a in model.find_children("*", "AnimationPlayer", true, false):
		anim = a
	if anim:
		# Sketchfab-Modelle schauen nach +Z, das Spiel rechnet mit -Z
		model.rotation.y = PI
		model.scale = Vector3.ONE * (def.height / 1.7)
		var n: String = anim.get_animation_list()[0]
		anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		anim.play(n)
		anim.seek(randf() * 0.5)
	for n in ["ArmL", "ArmR", "LegL", "LegR"]:
		var l := model.find_child(n, true, false)
		if l:
			limbs[n] = l
	meshes = model.find_children("*", "MeshInstance3D", true, false)
	if def.tint != Color.WHITE:
		for m in meshes:
			var mat: BaseMaterial3D = m.mesh.surface_get_material(0).duplicate()
			mat.albedo_color = def.tint
			m.material_override = mat
	if randf() < 0.5:
		game.fx.sound("growl", position)

func center() -> Vector3:
	return global_position + Vector3.UP * def.height * 0.6

func angry_at(peer: int) -> void:
	if peer > 0:
		grudge = peer
		grudge_t = 6.0

func _process(dt: float) -> void:
	if model == null:
		return
	if dying >= 0.0:
		dying += dt
		model.rotation.x = -minf(1.0, dying * 3.0) * PI / 2 * (-1.0 if anim else 1.0)
		if dying > 2.0:
			position.y -= dt * 0.8
		if dying > 4.0:
			queue_free()
		return
	if not game.is_server:
		position = position.lerp(net_pos, minf(1, dt * 12)) if position.distance_to(net_pos) < 6 else net_pos
		rotation.y = lerp_angle(rotation.y, net_yaw, minf(1, dt * 10))
	var moved := Vector2(position.x - last.x, position.z - last.z).length() / maxf(dt, 0.001)
	last = position
	walk = lerpf(walk, moved, minf(1, dt * 8))
	var t := Time.get_ticks_msec() * 0.001 + id
	if anim:
		anim.speed_scale = clampf(walk / (3.6 * def.height / 1.7), 0.0, 1.8) if not attacking else 1.3
		model.position.z = sin(t * 9.0) * 0.12 if attacking else 0.0
	else:
		var sw := sin(t * walk * 2.6) * minf(walk * 0.25, 0.8)
		for n in limbs:
			var s := 1.0 if n in ["ArmL", "LegR"] else -1.0
			limbs[n].rotation.x = sw * s + (0.9 if attacking and n == "ArmR" else 0.0)
	if hp < shown_hp:
		flash = 0.12
		shown_hp = hp
	if flash > 0.0:
		flash -= dt
		var k := maxf(flash, 0) / 0.12
		model.scale = Vector3.ONE * (def.height / 1.7 if anim else 1.0) * (1.0 + 0.06 * k)

func die() -> void:
	collision_layer = 0
	hp = 0.0
	set_physics_process(false)
	game.fx.sound("die", position)
	game.fx.puff(center(), Color(0.35, 0.85, 0.4), 18)
	if model == null:
		queue_free()
		return
	if anim:
		anim.pause()
	dying = 0.0

# --- Server: denken und laufen ---------------------------------------------------

func _physics_process(dt: float) -> void:
	if not game.is_server or game.phase != Game.WAVE:
		attacking = false
		return
	think -= dt
	cool -= dt
	slow -= dt
	side_t -= dt
	grudge_t -= dt
	# Höchstens zwei Wegsuchen je Schritt, sonst ruckelt der Server bei großen Wellen
	if think <= 0.0 and game.paths_left > 0:
		game.paths_left -= 1
		think = randf_range(0.9, 1.4)
		_choose()
	var goal := _goal()
	var tp: Player = game.players.get(target)
	var dist := position.distance_to(goal) - (0.35 if target else 0.0)
	if target == 0:
		dist = game.near_core(position) - def.radius
	attacking = false
	var close := false
	if def.has("ranged"):
		close = dist < (def.reach if target else 13.0) and game.sees(center(), _aim(tp))
	else:
		close = dist < def.reach and (target == 0 or absf(position.y - goal.y) < 1.8) and game.sees(center(), _aim(tp))
	if close:
		attacking = true
		_face(goal, dt)
		_move(Vector3.ZERO, dt)
		if cool <= 0.0:
			cool = def.rate
			if def.has("ranged"):
				var from := center() + (goal - position).normalized() * 0.7
				var to := _aim(tp) + Vector3(randf_range(-0.5, 0.5), randf_range(-0.4, 0.4), randf_range(-0.5, 0.5))
				game.fire_bolt(from, (to - from).normalized() * 24.0, def.dmg)
			elif target:
				game.hurt_player(target, def.dmg, position)
			else:
				game.damage_core(def.wall_dmg)
		return
	var dir := _next_dir(goal, tp)
	if side_t > 0.0:
		dir = dir.rotated(Vector3.UP, side)
	# Abstand zu Artgenossen
	for a in game.aliens.values():
		if a != self:
			var d: Vector3 = position - a.position
			d.y = 0
			var r: float = def.radius + a.def.radius + 0.25
			var l := d.length_squared()
			if l < r * r and l > 0.0001:
				dir += d.normalized() * 0.7 * (1.0 - sqrt(l) / r)
	var before := position
	_face(position + dir, dt)
	var wade := 0.6 if position.y < Terrain.WATER - 0.4 else 1.0
	_move(dir.limit_length(1.0) * def.speed * wade * (0.45 if slow > 0.0 else 1.0), dt)
	var got := Vector2(position.x - before.x, position.z - before.z).length()
	if got < def.speed * dt * 0.3:
		stuck += dt
	else:
		stuck = maxf(0.0, stuck - dt * 2)
	still = still + dt if got < 0.004 else 0.0
	var block := _blocker(dir)
	if block and (block.is_wall() or stuck > 0.4):
		attacking = true
		still = 0.0
		if cool <= 0.0:
			cool = minf(def.rate, 1.4)
			game.damage_thing(block, def.wall_dmg)
	elif stuck > 0.8:
		stuck = 0.0
		side = randf_range(0.8, 1.6) * signf(randf() - 0.5)
		side_t = 0.7
	if still > 12.0 or position.y < -15.0:
		# Festgefahren: an anderer Stelle neu anfangen
		still = 0.0
		position = game.landing_spot()
		think = 0.0

func _choose() -> void:
	target = 0
	var best := 26.0 if type != "brute" else 12.0
	var to_core := game.near_core(position)
	for pid in game.players:
		if not game.stats.has(pid) or not game.stats[pid].alive:
			continue
		var d: float = position.distance_to(game.players[pid].net_pos)
		if pid == grudge and grudge_t > 0.0:
			d *= 0.5
		if d < best and d < to_core + 14.0:
			best = d
			target = pid
	var from := _free_cell(game.cell_of(position))
	var to := _free_cell(game.cell_of(_goal()))
	path = game.nav.get_point_path(from, to, true)
	step = 1

func _free_cell(c: Vector2i) -> Vector2i:
	var r: Rect2i = game.nav.region
	c = c.clamp(r.position, r.end - Vector2i.ONE)
	if not game.nav.is_point_solid(c):
		return c
	for k in range(1, 7):
		for x in range(-k, k + 1):
			for y in range(-k, k + 1):
				if maxi(absi(x), absi(y)) == k:
					var q := c + Vector2i(x, y)
					if r.has_point(q) and not game.nav.is_point_solid(q):
						return q
	return c

func _goal() -> Vector3:
	if target and game.players.has(target):
		return game.players[target].net_pos
	target = 0
	# Nächster Punkt neben dem Generator
	var h := Catalog.CORE_SIZE / 2 + Vector3(0.9, 0, 0.9)
	return Vector3(clampf(position.x, -h.x, h.x), 0, clampf(position.z, -h.z, h.z))

func _aim(tp: Player) -> Vector3:
	if target and tp:
		return tp.net_pos + Vector3.UP * 1.2
	# Knapp vor der Oberfläche, sonst verdeckt der Generator sich selbst
	var h := Catalog.CORE_SIZE / 2 + Vector3(0.12, 0, 0.12)
	return Vector3(clampf(position.x, -h.x, h.x), 1.1, clampf(position.z, -h.z, h.z))

func _next_dir(goal: Vector3, tp: Player) -> Vector3:
	var to := goal
	var direct := position.distance_to(goal) < 5.0 and tp != null and game.sees(center(), _aim(tp))
	if not direct:
		while step < path.size() and Vector2(position.x, position.z).distance_to(path[step]) < 0.75:
			step += 1
		if step < path.size():
			to = Vector3(path[step].x, position.y, path[step].y)
	var d := to - position
	d.y = 0
	return d.normalized()

func _blocker(dir: Vector3) -> Thing:
	dir.y = 0
	if dir.length() < 0.1:
		return null
	var from := position + Vector3.UP * 0.7
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * (def.radius + 0.75), Catalog.L_STRUCT)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.collider if not hit.is_empty() and hit.collider is Thing else null

func _face(p: Vector3, dt: float) -> void:
	var d := p - position
	if Vector2(d.x, d.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), minf(1, dt * 8))

func _move(v: Vector3, dt: float) -> void:
	velocity.x = move_toward(velocity.x, v.x, 30 * dt)
	velocity.z = move_toward(velocity.z, v.z, 30 * dt)
	velocity.y = velocity.y - 20 * dt if not is_on_floor() else -0.5
	move_and_slide()
