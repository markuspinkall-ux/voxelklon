class_name Player
extends CharacterBody3D
## Eigene Figur in Ich-Sicht oder die Figur eines Mitspielers.

const EYE := 1.62
const REACH := 3.4

var game: Game
var peer := 1
var local := false
var hp := 100.0          # negativ: tot, Betrag = Sekunden bis zur Rückkehr
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_pitch := 0.0
var flags := 0
var weapon_index := 0
var shape: CollisionShape3D

# Eigene Figur
var cam: Camera3D
var hand: Node3D
var lamp: SpotLight3D
var guns := {}
var owned := {"pick": true}
var mag := {}
var ammo := {}
var fire_t := 0.0
var reload_t := 0.0
var swing := 0.0
var kick := 0.0
var shake := 0.0
var bob := 0.0
var send_t := 0.0
var pitch := 0.0
var look: Node = null
var building := false
var piece := 0
var yaw_step := 0.0
var ghost: Node3D
var ghost_type := ""
var ghost_mat: StandardMaterial3D
var spot := {}
var hurt := 0.0
var hurt_dir := 0.0
var hitmark := 0.0
var frozen := false
var spread_heat := 0.0

# Mitspieler
var model: Node3D
var label: Label3D
var skel: Skeleton3D
var bones := {}
var held := {}
var phase_walk := 0.0
var speed := 0.0
var last := Vector3.ZERO

func _ready() -> void:
	collision_layer = Catalog.L_PLAYER
	collision_mask = Catalog.SOLID
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.4
	shape = CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.35
	s.height = 1.8
	shape.shape = s
	shape.position.y = 0.9
	add_child(shape)
	net_pos = position
	last = position
	if local:
		_setup_local()
	elif game.visual:
		_setup_remote()

func set_label(t: String) -> void:
	if label:
		label.text = t

func alive() -> bool:
	return hp > 0.0

func weapon() -> String:
	return Catalog.WEAPON_ORDER[weapon_index]

# --- Mitspieler anzeigen ----------------------------------------------------------

func _setup_remote() -> void:
	model = Catalog.scene("boxer")
	model.rotation.y = PI
	add_child(model)
	for k in model.find_children("*", "Skeleton3D", true, false):
		skel = k
	if skel:
		for n in ["thigh.L", "thigh.R", "shin.L", "shin.R"]:
			var i := _bone("DEF-" + n)
			if i >= 0:
				bones[n] = [i, skel.get_bone_pose_rotation(i), skel.get_bone_global_pose(i).basis.orthonormalized()]
	for w in Catalog.WEAPON_ORDER:
		var g := Catalog.scene(w)
		add_child(g)
		g.position = Vector3(0.12, 1.36, -0.5)
		if w == "pick":
			g.position = Vector3(0.12, 1.3, -0.42)
			g.rotation_degrees.x = -20
		held[w] = g
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.15
	label.pixel_size = 0.004
	label.font_size = 48
	label.outline_size = 12
	label.no_depth_test = true
	add_child(label)

func _bone(n: String) -> int:
	# Godot ersetzt je nach Import Punkte in Knochennamen
	for c in [n, n.replace(".", "_")]:
		var i := skel.find_bone(c)
		if i >= 0:
			return i
	return -1

func _swing_bone(n: String, ang: float) -> void:
	if not bones.has(n):
		return
	var b: Array = bones[n]
	# Drehung um die Querachse der Figur, umgerechnet in den Knochen
	var g: Basis = b[2]
	var axis := (g.inverse() * Vector3.RIGHT).normalized()
	skel.set_bone_pose_rotation(b[0], b[1] * Quaternion(axis, ang))

func _show_remote(dt: float) -> void:
	position = position.lerp(net_pos, minf(1, dt * 12)) if position.distance_to(net_pos) < 5 else net_pos
	rotation.y = lerp_angle(rotation.y, net_yaw, minf(1, dt * 14))
	if model == null:
		return
	var v := (position - last) / maxf(dt, 0.001)
	last = position
	speed = lerpf(speed, minf(Vector2(v.x, v.z).length(), 9), minf(1, dt * 8))
	var fwd := signf((global_basis.inverse() * v).z + 0.3) * -1.0
	phase_walk += dt * speed * 1.9
	var amp := minf(speed * 0.16, 0.75)
	if skel:
		var s := sin(phase_walk) * fwd
		_swing_bone("thigh.L", s * amp)
		_swing_bone("thigh.R", -s * amp)
		_swing_bone("shin.L", maxf(0, cos(phase_walk)) * amp * 1.3)
		_swing_bone("shin.R", maxf(0, -cos(phase_walk)) * amp * 1.3)
	for w in held:
		held[w].visible = w == weapon() and alive()
		if w != "pick":
			held[w].rotation.x = net_pitch
	model.rotation.x = lerpf(model.rotation.x, 0.0 if alive() else PI / 2, minf(1, dt * 6))
	model.position.y = 0.0 if alive() else 0.2
	label.modulate = Color.WHITE if alive() else Color(1, 0.4, 0.4)

func show_fire(w: int, ends: PackedVector3Array) -> void:
	var n: String = Catalog.WEAPON_ORDER[w]
	if n == "pick":
		game.fx.sound("swing", position)
		return
	var from := position + Vector3(0, 1.4, 0) - global_basis.z * 1.0
	for e in ends:
		if e.is_finite():
			game.fx.tracer(from, e, Catalog.WEAPONS[n].get("trace", Color(1, 0.85, 0.5)))
	game.fx.flash(from)
	game.fx.sound(n, from)

# --- Eigene Figur ------------------------------------------------------------------

func _setup_local() -> void:
	cam = Camera3D.new()
	cam.position.y = EYE
	cam.fov = Cfg.fov
	cam.near = 0.04
	cam.far = 260
	add_child(cam)
	cam.make_current()
	hand = Node3D.new()
	cam.add_child(hand)
	for w in Catalog.WEAPON_ORDER:
		var g := Catalog.scene(w)
		hand.add_child(g)
		guns[w] = g
		for m in g.find_children("*", "MeshInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	guns["pick"].position = Vector3(0.42, -0.55, -0.75)
	guns["pick"].rotation_degrees = Vector3(-18, 12, 8)
	for w in Catalog.WEAPON_ORDER.slice(1):
		guns[w].position = Catalog.WEAPONS[w].pos
	lamp = SpotLight3D.new()
	lamp.spot_range = 32
	lamp.spot_angle = 30
	lamp.light_energy = 5
	lamp.light_color = Color(1, 0.96, 0.86)
	lamp.position = Vector3(0.1, -0.1, 0)
	lamp.visible = false
	cam.add_child(lamp)
	ghost_mat = StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	reset_gear()

func reset_gear() -> void:
	owned = {"pick": true}
	for w in Catalog.WEAPON_ORDER.slice(1):
		mag[w] = 0
		ammo[w] = 0
	weapon_index = 0
	building = false

func on_got(type: String) -> void:
	var d: Dictionary = Catalog.THINGS[type]
	var g: String = d.gives
	Sfx.play("pickup", 0.05)
	if Catalog.WEAPONS.has(g):
		var w: Dictionary = Catalog.WEAPONS[g]
		if owned.has(g):
			ammo[g] += w.pack
			game.message.emit("Munition für %s" % w.name, Color.WHITE)
		else:
			owned[g] = true
			mag[g] = w.mag
			ammo[g] += w.pack
			select(Catalog.WEAPON_ORDER.find(g))
			game.message.emit("%s gefunden" % w.name, Color(0.7, 1, 0.8))
	elif g == "ammo":
		for k in ammo:
			ammo[k] += Catalog.WEAPONS[k].pack
		game.message.emit("Munition für alle Waffen", Color.WHITE)
	elif g == "heal":
		game.message.emit("Verbandskasten benutzt", Color.WHITE)
	else:
		game.message.emit("+%d %s" % [d.amount, Catalog.RES[g]], Color(0.85, 0.9, 1))

func on_hurt(from: Vector3) -> void:
	if not local:
		return
	hurt = 1.0
	shake = 0.4
	var d := global_basis.inverse() * (from - position)
	hurt_dir = atan2(d.x, -d.z)
	Sfx.play("hurt", 0.1)

func select(i: int) -> void:
	i = clampi(i, 0, Catalog.WEAPON_ORDER.size() - 1)
	if owned.has(Catalog.WEAPON_ORDER[i]):
		if i != weapon_index:
			reload_t = 0.0
			fire_t = 0.25
		weapon_index = i
		set_building(false)

func set_building(v: bool) -> void:
	building = v
	if not v and ghost:
		ghost.queue_free()
		ghost = null
		ghost_type = ""

func _unhandled_input(e: InputEvent) -> void:
	if not local or frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if e is InputEventMouseMotion:
		var k := 0.0022 * Cfg.sensitivity
		rotation.y -= e.relative.x * k
		pitch = clampf(pitch - e.relative.y * k, -1.5, 1.5)
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: _wheel(-1)
			MOUSE_BUTTON_WHEEL_DOWN: _wheel(1)
			MOUSE_BUTTON_LEFT:
				if building:
					_place()
			MOUSE_BUTTON_RIGHT:
				if building:
					yaw_step += PI / 12 if not Input.is_key_pressed(KEY_SHIFT) else -PI / 12
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7: select(e.physical_keycode - KEY_1)
			KEY_B, KEY_Q: set_building(not building)
			KEY_R:
				if building:
					yaw_step += PI / 12 if not Input.is_key_pressed(KEY_SHIFT) else -PI / 12
				else:
					_reload()
			KEY_E:
				if is_instance_valid(look) and look is Thing and alive():
					game.srv_use.rpc_id(1, look.id)
			KEY_X:
				if is_instance_valid(look) and look is Thing and look.def.kind == "build" and alive():
					game.srv_demolish.rpc_id(1, look.id)
			KEY_F: lamp.visible = not lamp.visible
			KEY_G: game.srv_ready.rpc_id(1)

func _wheel(d: int) -> void:
	if building:
		piece = posmod(piece + d, Catalog.BUILD_BAR.size())
	else:
		var n := Catalog.WEAPON_ORDER.size()
		for k in n:
			var i := posmod(weapon_index + d * (k + 1), n)
			if owned.has(Catalog.WEAPON_ORDER[i]):
				select(i)
				return

func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

func _physics_process(dt: float) -> void:
	shape.disabled = not alive()
	if not local:
		if not game.visual or game.is_server:
			# Für Treffer zählt auf dem Server die gemeldete Position
			position = net_pos if not game.visual else position
		return
	var active := alive() and not frozen and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and game.ready_to_play
	var wish := Vector3.ZERO
	if active or bot_wish != Vector3.ZERO:
		wish = Vector3(_key(KEY_D) - _key(KEY_A), 0, _key(KEY_S) - _key(KEY_W))
		wish = global_basis * wish.normalized() + bot_wish
	var sprint := Input.is_physical_key_pressed(KEY_SHIFT) and not building
	var sp := 7.4 if sprint else 4.9
	if position.y < Terrain.WATER - 0.4:
		sp *= 0.55
	var acc := 45.0 if is_on_floor() else 12.0
	velocity.x = move_toward(velocity.x, wish.x * sp, acc * dt)
	velocity.z = move_toward(velocity.z, wish.z * sp, acc * dt)
	if is_on_floor():
		if active and Input.is_physical_key_pressed(KEY_SPACE):
			velocity.y = 5.4
	else:
		velocity.y -= 15.0 * dt
	if alive() and game.ready_to_play:
		move_and_slide()
	if position.y < -30:
		position = game.spawn_point(peer)
	send_t -= dt
	if send_t <= 0.0 and game.ready_to_play:
		send_t = 0.05
		game.srv_state.rpc_id(1, position, rotation.y, pitch, weapon_index, int(building))
	_aim_at()
	fire_t -= dt
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0:
			var w := weapon()
			var n: int = mini(Catalog.WEAPONS[w].mag - mag[w], ammo[w])
			mag[w] += n
			ammo[w] -= n
	if active and not building and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if weapon() == "pick" or Catalog.WEAPONS[weapon()].has("auto") or not trigger_held:
			attack()
		trigger_held = true
	else:
		trigger_held = false

var trigger_held := false
var bot_wish := Vector3.ZERO   # nur für automatische Tests

func _ray(length: float, mask: int) -> Dictionary:
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * length, mask)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

func _aim_at() -> void:
	look = null
	if alive():
		var h := _ray(REACH + 0.6, Catalog.SOLID | Catalog.L_PICKUP | Catalog.L_ALIEN)
		if not h.is_empty() and h.collider is Thing:
			look = h.collider
	if building:
		_update_ghost()

func attack() -> void:
	if fire_t > 0.0 or reload_t > 0.0 or not alive():
		return
	var n := weapon()
	var w: Dictionary = Catalog.WEAPONS[n]
	if n != "pick" and mag[n] <= 0:
		fire_t = 0.3
		Sfx.play("empty")
		_reload()
		return
	fire_t = w.rate
	var ends := PackedVector3Array()
	var hits := {}
	if n == "pick":
		swing = 1.0
		Sfx.play("swing", 0.1)
		var h := _ray(REACH, Catalog.SOLID | Catalog.L_ALIEN)
		if not h.is_empty():
			if h.collider is Thing:
				game.srv_melee.rpc_id(1, h.collider.id)
			elif h.collider is Alien:
				hits[h.collider.id] = [h.collider.id, 1, false]
	else:
		mag[n] -= 1
		kick = minf(kick + 1.0, 1.6)
		pitch = minf(pitch + w.kick, 1.5)
		Sfx.play(n, 0.05)
		var from := cam.global_position
		var muzzle: Vector3 = guns[n].to_global(w.muzzle)
		spread_heat = minf(spread_heat + 0.25, 1.0)
		for i in w.pellets:
			var a := randf() * TAU
			var r: float = sqrt(randf()) * w.spread * (1.0 + spread_heat)
			var dir := (-cam.global_basis.z + cam.global_basis.x * cos(a) * r + cam.global_basis.y * sin(a) * r).normalized()
			var to: Vector3 = from + dir * w.range
			var q := PhysicsRayQueryParameters3D.create(from, to, Catalog.SOLID | Catalog.L_ALIEN)
			var h := get_world_3d().direct_space_state.intersect_ray(q)
			if not h.is_empty():
				to = h.position
				if h.collider is Alien:
					var al: Alien = h.collider
					var head: bool = to.y - al.global_position.y > al.def.height * 0.78
					var e: Array = hits.get(al.id, [al.id, 0, false])
					e[1] += 1
					e[2] = e[2] or head
					hits[al.id] = e
					game.fx.puff(to, Color(0.35, 0.85, 0.4), 4)
				elif i % 3 == 0:
					game.fx.puff(to, Color(0.55, 0.5, 0.42), 4)
			ends.append(to)
			game.fx.tracer(muzzle, to, w.get("trace", Color(1, 0.85, 0.5)))
		game.fx.flash(muzzle)
	if not hits.is_empty():
		hitmark = 1.0
		Sfx.play("hit", 0.05)
	if n != "pick" or not hits.is_empty():
		game.srv_fire.rpc_id(1, weapon_index, cam.global_position, ends, hits.values())

func _reload() -> void:
	var n := weapon()
	if n == "pick" or reload_t > 0.0 or ammo[n] <= 0 or mag[n] >= Catalog.WEAPONS[n].mag:
		return
	reload_t = Catalog.WEAPONS[n].reload
	Sfx.play("reload")

# --- Bauen ----------------------------------------------------------------------

func piece_type() -> String:
	return Catalog.BUILD_BAR[piece]

func affordable(type: String) -> bool:
	var c: Dictionary = Catalog.THINGS[type].cost
	for k in c:
		if game.stash.get(k, 0) < c[k]:
			return false
	return true

func find_spot(type: String) -> Dictionary:
	var d: Dictionary = Catalog.THINGS[type]
	var size: Vector3 = d.size
	var yaw := rotation.y + yaw_step
	var h := _ray(7.0, Catalog.SOLID)
	var p: Vector3
	if h.is_empty():
		p = cam.global_position - cam.global_basis.z * 5.0
	else:
		p = h.position
		var t = h.collider
		if t is Thing and d.has("wall") and t.is_wall():
			var ts: Vector3 = t.def.size
			var n: Vector3 = h.normal
			if n.y > 0.7 and t.parent_id == 0:
				# Obendrauf stapeln
				return {"pos": t.position + Vector3.UP * ts.y, "yaw": t.rotation.y, "parent": t.id}
			if absf(n.y) < 0.3 and d.has("found") and t.parent_id == 0:
				# Gefundenes Wandteil an der Wand anbringen
				var loc: Vector3 = t.global_transform.affine_inverse() * p
				var s := 1.0 if (t.global_basis.inverse() * n).z > 0 else -1.0
				var room := maxf(0.0, (ts.x - size.x) / 2)
				var off := Vector3(clampf(loc.x, -room, room), 0, s * (ts.z + size.z + 0.04) / 2)
				return {"pos": t.global_transform * off, "yaw": t.rotation.y + (0.0 if s > 0 else PI), "parent": t.id}
		if t is Thing:
			p = p + h.normal * (size.z / 2 + 0.05)
	if d.has("wall"):
		var snap := _snap_wall(p, yaw, size)
		if not snap.is_empty():
			p = snap[0]
			yaw = snap[1]
	# Unter das tiefere Ende setzen, damit am Hang keine Lücke bleibt
	var ax := Vector3(cos(yaw), 0, -sin(yaw)) * size.x * 0.45
	p.y = minf(game.terrain.height(p.x, p.z), minf(game.terrain.height(p.x + ax.x, p.z + ax.z), game.terrain.height(p.x - ax.x, p.z - ax.z)))
	return {"pos": p, "yaw": yaw, "parent": 0}

## Rastet an Wandenden ein: gerade weiter oder im Winkel der gewählten Drehung.
func _snap_wall(p: Vector3, yaw: float, size: Vector3) -> Array:
	var best := 1.3
	var out := []
	for t in game.things.values():
		if t.def.kind != "build" or not t.is_wall() or t.parent_id != 0 or t.position.distance_to(p) > 6.0:
			continue
		var tx := Vector3(cos(t.rotation.y), 0, -sin(t.rotation.y))
		for s in [-1.0, 1.0]:
			var e: Vector3 = t.position + tx * s * t.def.size.x / 2
			# Drehung relativ zur Nachbarwand auf 15 Grad runden
			var y: float = t.rotation.y + snappedf(wrapf(yaw - t.rotation.y, -PI, PI), PI / 12)
			var mx := Vector3(cos(y), 0, -sin(y)) * size.x / 2
			for m in [mx, -mx]:
				var c: Vector3 = e + m
				var d := Vector2(c.x - p.x, c.z - p.z).length()
				if d < best and Vector2(c.x - t.position.x, c.z - t.position.z).length() > size.x * 0.5:
					best = d
					out = [c, y]
	return out

func _update_ghost() -> void:
	var type := piece_type()
	if type != ghost_type:
		if ghost:
			ghost.queue_free()
		ghost = Thing.make_model(type)
		for m in ghost.find_children("*", "MeshInstance3D", true, false):
			m.material_override = ghost_mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		game.add_child(ghost)
		ghost_type = type
	spot = find_spot(type)
	spot["why"] = game.check_place(type, spot.pos, spot.yaw, spot.parent, position)
	if spot.why == "" and not affordable(type):
		spot.why = "Nicht genug Material."
	ghost.position = spot.pos
	ghost.rotation.y = spot.yaw
	ghost.visible = alive()
	ghost_mat.albedo_color = Color(0.35, 1, 0.5, 0.45) if spot.why == "" else Color(1, 0.3, 0.25, 0.4)

func _place() -> void:
	if spot.is_empty() or not alive():
		return
	if spot.why != "":
		Sfx.play("deny")
		game.message.emit(spot.why, Color(1, 0.75, 0.5))
		return
	game.srv_build.rpc_id(1, piece_type(), spot.pos, spot.yaw, spot.parent)

func _process(dt: float) -> void:
	if not local:
		if game.visual:
			_show_remote(dt)
		return
	var v := Vector2(velocity.x, velocity.z).length()
	if is_on_floor():
		bob += dt * v * 1.6
	shake = maxf(0, shake - dt)
	kick = lerpf(kick, 0, minf(1, dt * 14))
	hurt = maxf(0, hurt - dt * 1.2)
	hitmark = maxf(0, hitmark - dt * 6)
	spread_heat = maxf(0, spread_heat - dt * 2.5)
	swing = maxf(0, swing - dt * 2.6)
	var down := 0.0 if alive() else 1.0
	cam.rotation = Vector3(pitch + sin(shake * 60) * shake * 0.04, 0, lerpf(cam.rotation.z, down * 1.2, minf(1, dt * 5)))
	cam.position.y = lerpf(cam.position.y, EYE - down * 1.3, minf(1, dt * 6))
	hand.position = Vector3(cos(bob) * 0.006, -absf(sin(bob)) * 0.012, kick * 0.05)
	hand.rotation.x = kick * 0.06
	if reload_t > 0.0:
		var k := sin(PI * clampf(reload_t / Catalog.WEAPONS[weapon()].reload, 0, 1))
		hand.position.y -= k * 0.16
		hand.rotation.x -= k * 0.5
	for w in guns:
		guns[w].visible = w == weapon() and not building and alive()
	guns["pick"].rotation_degrees.x = -18 - sin(swing * PI) * 75
