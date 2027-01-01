class_name SaltGiant
extends NightSkeleton
## Inselboss: nie auf Startinseln oder in geschützten Gebieten, nur mit seetüchtigem Schiff.

const HP := 240.0
const SPEED_GIANT := 2.2
const REACH_GIANT := 2.8

static func foreign_island(g: Game, t: Terrain) -> bool:
	return t != null and not g._is_home(t) and not t.form.has("harbor") and not t.form.has("navy")

static func hunter(g: Game, p: Player) -> bool:
	if not NightSkeleton.eligible(g, p) or not foreign_island(g, g.isle_of(p.net_pos)):
		return false
	var ship := g.crew_ship(g.crew_of(p.peer))
	return ship != null and ship.data.stage >= Catalog.SHIP.size() and not ship.data.has("sinking")

func _shape() -> Vector3:
	return Vector3(1.7, 3.3, 1.05)

func _model() -> String:
	return "salt_giant"

func _bar_height() -> float:
	return 3.65

func _animate(moved: float, dt: float) -> void:
	bite_t = maxf(0.0, bite_t - dt)
	if dead or not anim:
		return
	# Die Vorlage liefert einen einzelnen Motion-Clip; beim Gehen und Schlagen ergänzen
	# wir die Animation durch eine kurze Körperbewegung, ohne das Skinning zu verändern.
	anim.speed_scale = 1.65 if bite_t > 0 else (1.2 if moved > .25 else .65)
	var bob := sin(float(Time.get_ticks_msec()) * .010) * .06 if moved > .25 else 0.0
	var lunge := sin(clampf(bite_t / 1.0, 0.0, 1.0) * PI) if bite_t > 0 else 0.0
	model.position = Vector3(0, bob, lunge * .34)
	model.rotation.x = lunge * .16

func _clear_path(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.15, to + Vector3.UP * 1.15, Catalog.SOLID)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func think(dt: float) -> void:
	if dead or not foreign_island(game, isle):
		return
	pinch -= dt
	if model == null:
		bite_t = maxf(0.0, bite_t - dt)
	var target: Player = null
	var distance := 42.0
	for p in game.players.values():
		var d: float = p.net_pos.distance_to(position)
		if d < distance and game.isle_of(p.net_pos) == isle and hunter(game, p):
			target = p
			distance = d
	if not target:
		prey = 0
		return
	prey = target.peer
	var direction := (target.net_pos - position) * Vector3(1, 0, 1)
	if direction.length() < .05:
		return
	rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1.0, dt * 7.0))
	if distance < REACH_GIANT and _clear_path(position, target.net_pos):
		if pinch <= 0.0:
			pinch = 2.6
			game.beast_bites(self, target)
		return
	if bite_t > 0:
		return
	for angle in [0.0, .7, -.7, 1.4, -1.4]:
		var step := direction.normalized().rotated(Vector3.UP, angle) * minf(SPEED_GIANT * dt, direction.length())
		var to := isle.at(position.x + step.x, position.z + step.z)
		if to.y <= .4 or absf(to.y - position.y) >= .45 or game.housed(to, .9) or game.isle_of(to) != isle:
			continue
		var clear := true
		var side := step.normalized().rotated(Vector3.UP, PI / 2) * .65
		for offset in [-side, Vector3.ZERO, side]:
			if not _clear_path(position + offset, to + offset + step.normalized() * .55):
				clear = false
				break
		if clear:
			position = to
			return
