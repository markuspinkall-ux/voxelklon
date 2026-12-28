class_name Monkey
extends Beast
## Affen laufen umher und klettern auf Palmen. Sie tun niemandem etwas, solange man sie nicht angreift.

const TOP := 4.4         # so hoch geht es am Stamm, darüber beginnt die Krone
const TRUNK := 0.5       # Abstand zur Stammmitte beim Klettern
const RANGE := 18.0      # so weit entfernt sucht er sich die nächste Palme

var tree := 0            # Palme, zu der er will oder auf der er sitzt
var up := 0.0            # Höhe über dem Boden
var target := 0.0

func _shape() -> Vector3:
	return Vector3(0.7, 0.9, 0.7)

func climbing() -> bool:
	return position.y - isle.at(position.x, position.z).y > 0.25

func _clip(words: Array) -> String:
	for w in words:
		for n in anim.get_animation_list():
			if w in n.to_lower():
				return n
	return anim.get_animation_list()[0]

func _animate(moved: float, dt: float) -> void:
	bite_t = maxf(0.0, bite_t - dt)
	if anim == null or dead or bite_t > 0.0:
		return
	var want := _clip(["climb", "walk", "run"]) if climbing() else _clip(["run", "walk"] if moved > 2.0 else ["walk", "run"])
	if moved < 0.15:
		want = _clip(["sit", "idle"])
	anim.speed_scale = clampf(moved / (3.0 if moved > 2.0 else 1.0), 0.5, 2.0) if moved >= 0.15 else 1.0
	if anim.current_animation != want:
		anim.play(want, 0.25)

func bite() -> void:
	bite_t = 0.7
	if anim:
		anim.play(_clip(["attack", "hit", "punch"]), 0.1)

func die() -> void:
	if model and climbing():
		var t := create_tween()
		t.tween_property(self, "position:y", isle.at(position.x, position.z).y, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	super()

func hurt(dmg: float, by: Vector3) -> void:
	super(dmg, by)
	if hp > 0.0 and prey:
		game.warn_beast(prey, self)

func _palm() -> Thing:
	var t: Thing = game.things.get(tree)
	return t if t and t.type == "palm" else null

func _pick_palm() -> void:
	var near := []
	for t in game.things.values():
		if t.type == "palm" and t.id != tree and t.position.distance_to(position) < RANGE and t.position.distance_to(home) < LEASH.monkey:
			near.append(t.id)
	tree = near[game.rng.randi() % near.size()] if not near.is_empty() else 0

func think(dt: float) -> void:
	angry -= dt
	pinch -= dt
	wait -= dt
	bite_t = maxf(0.0, bite_t - dt) if model == null else bite_t
	var p: Player = game.players.get(prey)
	if p == null or not _huntable(p) or angry <= 0.0 or position.distance_to(home) > LEASH.monkey:
		prey = 0
		p = null
	var palm := _palm()
	if up > 0.0 or target > 0.0:
		if palm == null:          # gefällt: er fällt mit
			target = 0.0
			up = maxf(0.0, up - 7.0 * dt)
		else:
			if p:
				target = 0.0
			elif up >= target and target > 0.0 and wait <= 0.0:
				target = 0.0
			up = move_toward(up, target, (3.4 if p else 1.3) * dt)
			rotation.y = lerp_angle(rotation.y, atan2(palm.position.x - position.x, palm.position.z - position.z), minf(1.0, dt * 6.0))
			if target > 0.0 and up < target:
				wait = game.rng.randf_range(8.0, 25.0)   # so lange sitzt er oben
		position.y = isle.at(position.x, position.z).y + up
		if up <= 0.0 and target <= 0.0:
			wait = game.rng.randf_range(2.0, 8.0)
			tree = 0
		return
	if p:
		tree = 0
		if bite_t <= 0.0 and not _strike(p, dt):
			_step(p.net_pos, SPEED.monkey, dt)
		return
	if palm:
		var flat := (palm.position - position) * Vector3(1, 0, 1)
		if flat.length() < TRUNK + 0.15:
			position = isle.at(palm.position.x - flat.normalized().x * TRUNK, palm.position.z - flat.normalized().z * TRUNK)
			target = TOP * palm.scale.y
		elif not _step(palm.position, 1.3, dt):
			tree = 0
		return
	if wait > 0.0:
		return
	if position.distance_to(goal) < 0.4 or goal.distance_to(home) > LEASH.monkey:
		if game.rng.randf() < 0.5:
			_pick_palm()
		goal = isle.at(home.x + game.rng.randf_range(-12, 12), home.z + game.rng.randf_range(-12, 12))
		wait = game.rng.randf_range(1.0, 5.0)
	elif not _step(goal, 1.3, dt):
		goal = position
