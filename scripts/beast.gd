class_name Beast
extends Crab
## Schlangen und Krokodile. Wer ihnen zu nahe kommt oder sie angreift, wird gejagt. In Häuser kommen sie nicht.

const KINDS := ["snake", "crocodile", "goat", "komodo", "doberman", "skeleton", "salt_giant"]
const NAME := {"snake": "Schlange", "crocodile": "Krokodil", "goat":"Ziege", "komodo":"Komodowaran", "doberman":"Marine-Wachhund", "skeleton":"Skelett", "salt_giant":"Salzriese"}
const SNAKES := 4                # auf jeder Insel
const CROC := 45                 # Prozent: so oft hat eine Insel an einem Spieltag ein Krokodil
const FAR := 80.0                # ab hier sieht es niemand mehr, gezeichnet wird es bis 75 m
const SHY := 30.0                # so weit weg von allen Spielern taucht es aus dem Meer auf oder darin unter
const DEEP := -2.6               # hier ist es ganz unter Wasser
const HITS := {"snake": 2, "crocodile": 7, "goat":3, "komodo":5, "doberman":4, "skeleton":100, "salt_giant":240}      # Hiebe mit dem Speer
const SEES := {"snake": 3.6, "crocodile": 8.0, "goat":5.5, "komodo":6.0, "doberman":9.0}
const SPEED := {"snake": 2.7, "crocodile": 4.3, "goat":3.3, "komodo":2.7, "doberman":4.0}
const REACH := {"snake": 1.3, "crocodile": 2.3, "goat":0.0, "komodo":1.5, "doberman":1.3}
const DAMAGE := {"snake": 100.0 / 3.0, "crocodile": 38.0, "goat":0.0, "komodo":21.0, "doberman":16.0, "skeleton":14.0, "salt_giant":24.0}
const PAUSE := {"snake": 2.4, "crocodile": 2.2, "goat":2.0, "komodo":2.5, "doberman":2.0}
const LEASH := {"snake": 16.0, "crocodile": 34.0, "goat":22.0, "komodo":25.0, "doberman":24.0}

## Feste, weltspezifische Populationen auf normalen Inseln, auch nach einem Neustart.
static func island_population(world: int, nr: int, kind: String) -> int:
	var chance := 75 if kind == "goat" else 60
	var maximum := 3 if kind == "goat" else 2
	if posmod(hash([world, nr, kind]), 100) >= chance:
		return 0
	return 1 + posmod(hash([world, nr, kind, "group"]), maximum)

var kind := "snake"
var home := Vector3.ZERO
var prey := 0          # wen es gerade jagt
var bite_t := 0.0      # Biss läuft, dann steht es
var dead := false
var leaving := false  # heute lebt hier keins: Es geht ins Meer und verschwindet dort

func max_hp()->float:return float(HITS[kind])

func _shape() -> Vector3:
	if kind=="goat":return Vector3(.65,.95,1.35)
	if kind=="komodo":return Vector3(.75,.65,2.7)
	if kind=="doberman":return Vector3(.48,.9,1.1)
	return Vector3(0.6, 0.35, 1.5) if kind == "snake" else Vector3(1.1, 0.8, 3.4)

func _ready() -> void:
	super()
	home = position
	hp = HITS[kind]
	if kind=="komodo" and anim and anim.has_animation("walk"):
		anim.get_animation("walk").loop_mode=Animation.LOOP_LINEAR
		anim.play("walk")
		anim.speed_scale=0.0

func _model() -> String:
	return kind

func _animate(moved: float, dt: float) -> void:
	bite_t = maxf(0.0, bite_t - dt)
	if anim == null or dead:
		return
	if kind=="komodo":
		if anim.current_animation!="walk" and anim.has_animation("walk"):anim.play("walk")
		anim.speed_scale=clampf(moved/1.7,.35,1.8) if moved>.15 else 0.0
		return
	if kind in ["goat","doberman"]:
		anim.speed_scale=clampf(moved/1.7,.35,1.8) if moved>.25 else .45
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
		if anim:anim.speed_scale = 0.0
		t.tween_property(model, "rotation:z", PI * 0.9, 0.35)
		t.tween_interval(2.5)
	t.tween_property(model, "position:y", -1.2, 1.5)
	t.tween_callback(queue_free)

## Damage from the equipped weapon determines the number of hits.
func hurt(dmg: float, by: Vector3) -> void:
	hp -= dmg / float(Catalog.ITEMS.spear.dmg)
	angry = 12.0
	wait = 0.0
	if kind=="goat":
		goal=isle.at(position.x+(position-by).normalized().x*8.0,position.z+(position-by).normalized().z*8.0)
		return
	var near := 25.0
	for p in game.players.values():
		if _huntable(p) and p.net_pos.distance_to(by) < near:
			near = p.net_pos.distance_to(by)
			prey = p.peer

func _huntable(p: Player) -> bool:
	return game.stats.has(p.peer) and game.stats[p.peer].alive and not game.aboard(p.peer) and not game.boat_of(p.peer) and not game.housed(p.net_pos) and not game.neutral_at(p.net_pos) and (kind!="doberman" or (isle.form.has("navy") and NavyGuard.intruder(game,p,isle)))

func think(dt: float) -> void:
	angry -= dt
	pinch -= dt
	wait -= dt
	bite_t = maxf(0.0, bite_t - dt) if model == null else bite_t
	if kind=="goat":
		_goat_think(dt)
		return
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

func _goat_think(dt:float)->void:
	var nearby:Player=null
	for p in game.players.values():
		if _huntable(p) and p.net_pos.distance_to(position)<SEES.goat:
			nearby=p
			break
	if nearby:
		var away:Vector3=(position-nearby.net_pos).normalized()
		goal=isle.at(position.x+away.x*7.0,position.z+away.z*7.0)
		angry=3.0
	elif position.distance_to(goal)<.5 or wait< -12.0:
		goal=isle.at(home.x+game.rng.randf_range(-6,6),home.z+game.rng.randf_range(-6,6))
		wait=game.rng.randf_range(1,4)
	if position.distance_to(home)>LEASH.goat:goal=home
	if nearby or wait<=0.0 or angry>0.0:
		if not _step(goal,SPEED.goat if angry>0.0 else .7,dt):goal=home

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
	if (to.y < (-1.1 if kind == "crocodile" else 0.1) and not (kind == "crocodile" and (leaving or to.y > position.y))) or game.housed(to, 0.5) or (kind=="doberman" and (not game.navy_at(to) or NavyOutpost.occupied(isle,Vector2(to.x,to.z)-isle.mid,.35))) or game.neutral_at(to):
		return false
	position = to
	rotation.y = lerp_angle(rotation.y, atan2(step.x, step.z), minf(1.0, dt * 6.0))
	return true
