class_name NightSkeleton
extends Beast
## Nachtgegner. Bewegung, Treffer und Beute werden allein vom Server entschieden.

var bar: Sprite3D
var bar_texture: ImageTexture
var shown_hp := -1
var take := ""
var anim_mode := ""

static func night_at(day_fraction: float) -> bool:
	var hour := fposmod(day_fraction * 24.0 + 6.0, 24.0)
	return hour >= 21.0 or hour < 5.0

static func eligible(g: Game, p: Player) -> bool:
	if not g.stats.has(p.peer) or not g.stats[p.peer].alive or g.aboard(p.peer) or g.boat_of(p.peer):
		return false
	var ground := g.height(p.net_pos.x, p.net_pos.z)
	return ground > .2 and absf(p.net_pos.y - ground) < 2.5 and not g.housed(p.net_pos) and not g.neutral_at(p.net_pos) and not g.navy_at(p.net_pos)

func _shape() -> Vector3:
	return Vector3(.7, 1.85, .55)

func _model() -> String:
	return "skeleton_animated"

func _ready() -> void:
	super()
	if anim and not anim.get_animation_list().is_empty():
		take = anim.get_animation_list()[0]
		anim.seek(0.0, true)
	if not game.visual:
		return
	bar = Sprite3D.new()
	bar.position.y = _bar_height()
	bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bar.pixel_size = .007
	bar.visibility_range_end = 42.0
	bar_texture = ImageTexture.create_from_image(Image.create(128, 16, false, Image.FORMAT_RGBA8))
	bar.texture = bar_texture
	add_child(bar)
	var label := Label3D.new()
	label.text = Beast.NAME[kind]
	label.position.y = _bar_height() + .18
	label.font_size = 34
	label.outline_size = 8
	label.pixel_size = .005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.visibility_range_end = 42.0
	add_child(label)
	_refresh_bar()

func _bar_height() -> float:
	return 2.13

func _refresh_bar() -> void:
	if not bar or shown_hp == roundi(hp):
		return
	shown_hp = clampi(roundi(hp), 0, Beast.HITS[kind])
	var fraction: float = float(shown_hp) / float(Beast.HITS[kind])
	var image := Image.create(128, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color("#231711"))
	image.fill_rect(Rect2i(2, 2, 124, 12), Color("#5d2522"))
	if shown_hp > 0:
		image.fill_rect(Rect2i(2, 2, maxi(1, roundi(124.0 * fraction)), 12), Color("#d6aa46").lerp(Color("#54c65b"), fraction))
	bar_texture.update(image)

func _process(dt: float) -> void:
	super(dt)
	if not dead:
		_refresh_bar()

func _animate(moved: float, dt: float) -> void:
	bite_t = maxf(0.0, bite_t - dt)
	if not anim or dead or take.is_empty():
		return
	# Das gelieferte GLB enthält mehrere Bewegungen in einem einzigen Take.
	var mode := "attack" if bite_t > 0.0 else ("walk" if moved > .25 else "idle")
	var span := Vector2(26.5, 28.1) if mode == "attack" else (Vector2(0.0, 2.8) if mode == "walk" else Vector2(6.0, 10.0))
	anim.speed_scale = 1.6 if mode == "attack" else (clampf(moved / 2.8, .65, 1.5) if mode == "walk" else .85)
	if anim_mode != mode or anim.current_animation_position < span.x or anim.current_animation_position >= span.y:
		anim_mode = mode
		anim.seek(span.x, true)

func bite() -> void:
	bite_t = 1.0
	anim_mode = ""

func hurt(dmg: float, _by: Vector3) -> void:
	hp = maxf(0.0, hp - dmg)

func die() -> void:
	if bar:
		bar.hide()
	for child in get_children():
		if child is Label3D:
			child.hide()
	super()

func _clear_path(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * .85, to + Vector3.UP * .85, Catalog.SOLID)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func think(dt: float) -> void:
	if dead or not night_at(game.daytime()):
		return
	pinch -= dt
	if model == null:
		bite_t = maxf(0.0, bite_t - dt)
	var target: Player = null
	var distance := 48.0
	for p in game.players.values():
		var d: float = p.net_pos.distance_to(position)
		if d < distance and game.isle_of(p.net_pos) == isle and eligible(game, p):
			target = p
			distance = d
	if not target:
		prey = 0
		return
	prey = target.peer
	var direction := (target.net_pos - position) * Vector3(1, 0, 1)
	if direction.length() < .05:
		return
	rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1.0, dt * 10.0))
	if distance < 1.9 and _clear_path(position, target.net_pos):
		if pinch <= 0.0:
			pinch = 1.8
			game.beast_bites(self, target)
		return
	if bite_t > 0.0:
		return
	for angle in [0.0, .7, -.7, 1.4, -1.4]:
		var step := direction.normalized().rotated(Vector3.UP, angle) * minf(2.8 * dt, direction.length())
		var to := isle.at(position.x + step.x, position.z + step.z)
		if to.y > .2 and absf(to.y - position.y) < .45 and not game.housed(to, .45) and not game.neutral_at(to) and not game.navy_at(to) and _clear_path(position, to + step.normalized() * .28):
			position = to
			return
