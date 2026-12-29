class_name Beast
extends Crab
## Schlangen und Krokodile. Wer ihnen zu nahe kommt oder sie angreift, wird gejagt. In Häuser kommen sie nicht.

const KINDS := ["snake", "crocodile"]
const NAME := {"snake": "Schlange", "crocodile": "Krokodil"}
const SNAKES := 4                # auf jeder Insel
const CROC := 45                 # Prozent: so oft hat eine Insel an einem Spieltag ein Krokodil
const FAR := 80.0                # ab hier sieht es niemand mehr, gezeichnet wird es bis 75 m
const SHY := 30.0                # so weit weg von allen Spielern taucht es aus dem Meer auf oder darin unter
const DEEP := -2.6               # hier ist es ganz unter Wasser
const HITS := {"snake": 2, "crocodile": 7}      # Hiebe mit dem Speer
const SEES := {"snake": 3.6, "crocodile": 8.0}
const SPEED := {"snake": 2.7, "crocodile": 4.3}
const REACH := {"snake": 1.3, "crocodile": 2.3}
const DAMAGE := {"snake": 100.0 / 3.0, "crocodile": 38.0}
const PAUSE := {"snake": 2.4, "crocodile": 2.2}
const LEASH := {"snake": 16.0, "crocodile": 34.0}

var kind := "snake"
var home := Vector3.ZERO
var prey := 0          # wen es gerade jagt
var bite_t := 0.0      # Biss läuft, dann steht es
var dead := false
var leaving := false  # heute lebt hier keins: Es geht ins Meer und verschwindet dort

func _shape() -> Vector3:
	return Vector3(0.6, 0.35, 1.5) if kind == "snake" else Vector3(1.1, 0.8, 3.4)

func _ready() -> void:
	super()
	home = position
	hp = HITS[kind]

func _model() -> String:
	return kind

func _animate(moved: float, dt: float) -> void:
	bite_t = maxf(0.0, bite_t - dt)
	if anim == null or dead:
		return
	if kind == "snake":
		anim.speed_scale = 0.35 + moved * 1.6
	elif bite_t > 0.0:
		return
	else:
		var want := ("swim" if position.y < Terrain.WATER - 0.45 else "run") if moved > 0.4 else ("sleep" if angry <= 0.0 and id % 2 == 0 else "idle")
		anim.speed_scale = clampf(moved / 1.9, 0.45, 2.3) if want in ["run", "swim"] else 1.0
		if anim.current_animation != want:
			anim.play(want, 0.3)

func bite() -> void:
	bite_t = 1.0
	if model == null:
		return
	if kind == "crocodile":
		anim.play("bite", 0.1)
		anim.speed_scale = 2.4
	else:
		var t := create_tween()
		t.tween_property(model, "position", Vector3(0, 0.12, 0.7), 0.12)
		t.tween_property(model, "position", Vector3.ZERO, 0.3)

func die() -> void:
	dead = true
	collision_layer = 0
	if model == null:
		return queue_free()
	var t := create_tween()
	if kind == "crocodile":
		anim.play("die", 0.1)
		anim.speed_scale = 1.4   # die Todesrolle, danach bleibt es auf dem Rücken liegen
		t.tween_interval(1.3)
		t.tween_property(model, "rotation:z", PI, 0.5)
		t.parallel().tween_property(model, "position:y", 0.62, 0.5)
		t.tween_interval(4.0)
	else:
		anim.speed_scale = 0.0
		t.tween_property(model, "rotation:z", PI * 0.9, 0.35)
		t.tween_interval(2.5)
	t.tween_property(model, "position:y", -1.2, 1.5)
	t.tween_callback(queue_free)

## dmg: ein Speerhieb zählt als einer, die Faust weniger. Bei Schlangen reicht jeder Schlag.
func hurt(dmg: float, by: Vector3) -> void:
	hp -= 1.0 if kind == "snake" and dmg < 100.0 else dmg / float(Catalog.ITEMS.spear.dmg)
	angry = 12.0
	wait = 0.0
	var near := 25.0
	for p in game.players.values():
		if _huntable(p) and p.net_pos.distance_to(by) < near:
			near = p.net_pos.distance_to(by)
			prey = p.peer

func _huntable(p: Player) -> bool:
	return game.stats.has(p.peer) and game.stats[p.peer].alive and not game.aboard(p.peer) and not game.boat_of(p.peer) and not game.housed(p.net_pos)

func think(dt: float) -> void:
	angry -= dt
	pinch -= dt
	wait -= dt
	bite_t = maxf(0.0, bite_t - dt) if model == null else bite_t
	var p: Player = game.players.get(prey)
	if p == null or not _huntable(p) or position.distance_to(home) > LEASH[kind] or (angry <= 0.0 and p.net_pos.distance_to(position) > SEES[kind] * 1.8):
		prey = 0
		p = null
		for o in game.players.values():
			if _huntable(o) and o.net_pos.distance_to(position) < SEES[kind] and o.net_pos.distance_to(home) < LEASH[kind]:
				p = o
				prey = o.peer
				angry = 4.0
				game.warn_beast(o.peer, self)
				break
	if bite_t > 0.0:
		return
	if leaving and p == null and (game.unseen(position) or (position.y < DEEP + 0.3 and game.players.values().all(func(o): return o.net_pos.distance_to(position) > SHY))):
		game.crabs.erase(id)
		queue_free()
		return
	var speed := 0.6
	if p == null and kind == "crocodile" and (leaving or position.y < -1.1):
		_wade(dt)
		return
	if p:
		speed = SPEED[kind]
		goal = p.net_pos
		if _strike(p, dt):
			return
	elif position.distance_to(goal) < 0.4 or angry > 0.0:
		angry = 0.0
		if wait < -30.0:
			wait = game.rng.randf_range(2.0, 9.0)
		elif wait <= 0.0:
			goal = isle.at(home.x + game.rng.randf_range(-7, 7), home.z + game.rng.randf_range(-7, 7))
			wait = -31.0
	if p == null and wait > 0.0:
		return
	if not _step(goal, speed, dt) and p == null:
		goal = position

## Vom Land ins tiefe Wasser oder von dort an Land. Ist ein Haus im Weg, sucht es sich eine andere Stelle am Ufer.
func _wade(dt: float) -> void:
	angry = 0.0
	wait = 0.0
	if not leaving:
		goal = home
	elif goal.y >= DEEP:
		var deep := game._deep(isle, isle.angle_of(position) + game.rng.randf_range(-0.5, 0.5))
		goal = deep if deep != Vector3.INF else position
	if not _step(goal, 1.6, dt):
		goal = position
		var spot := isle.coast_at(isle.angle_of(position) + game.rng.randf_range(-0.5, 0.5), -4.0)
		if not leaving and not game.housed(spot, 3.0):
			home = spot

## Beißt zu, sobald der Gejagte nah genug ist. Stimmt auch, wenn es gerade ausholt.
func _strike(p: Player, dt: float) -> bool:
	if Vector2(p.net_pos.x - position.x, p.net_pos.z - position.z).length() >= REACH[kind]:
		return false
	rotation.y = lerp_angle(rotation.y, atan2(p.net_pos.x - position.x, p.net_pos.z - position.z), minf(1.0, dt * 6.0))
	if pinch <= 0.0 and absf(p.net_pos.y - position.y) < 2.0:
		pinch = PAUSE[kind]
		game.beast_bites(self, p)
	return true

## Ein Schritt auf ein Ziel zu. Falsch, wenn Wasser oder ein Haus im Weg ist.
func _step(to_: Vector3, speed: float, dt: float) -> bool:
	var step := (to_ - position) * Vector3(1, 0, 1)
	if step.length() < 0.05:
		return true
	var to := isle.at(position.x + step.normalized().x * speed * dt, position.z + step.normalized().z * speed * dt)
	if (to.y < (-1.1 if kind == "crocodile" else 0.1) and not (kind == "crocodile" and (leaving or to.y > position.y))) or game.housed(to, 0.5):
		return false
	position = to
	rotation.y = lerp_angle(rotation.y, atan2(step.x, step.z), minf(1.0, dt * 6.0))
	return true
