extends Node
## Real Breaker.update must create local-only lens droplets once per impact.
func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big and main.game.big.surge):
		await get_tree().physics_frame
	var g: Game = main.game
	var p: Player = g.players[1]
	var s: Thing = g.big
	var hud: Hud = main.hud
	var lens: LensSpray = hud.lens_spray
	g.save_path = ""
	g.battle.calm = 1e9
	p.frozen = true
	s.set_process(false)
	hud.set_process(false)
	assert(lens.get_index() < hud.status_panel.get_index() and lens.get_index() < hud.gear_panel.get_index())
	assert(lens.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	s.net_speed = 3.0
	var b := {"nr":-1001, "since":0.1, "dir":Vector2(1,0), "tall":2.5}
	# On shore the same visual impact must not create drops.
	s.surge.update(b,0.016)
	assert(lens.drops.is_empty())
	g._board(1,s)
	for i in 3: await get_tree().process_frame
	p.deck = Vector3(1.0,ShipDeck.HOLD,0.0)
	b.nr -= 1
	s.surge.update(b,0.016)
	assert(lens.drops.is_empty(), "Hold must remain dry")
	p.deck = Vector3(0,4.45,-6.0)
	b.nr -= 1
	s.surge.update(b,0.016)
	assert(lens.drops.is_empty(), "Cabin must remain dry")
	p.deck = ShipDeck.HELM
	s.net_speed = 0.0
	b.nr -= 1
	s.surge.update(b,0.016)
	assert(lens.drops.is_empty(), "Stationary ship")
	s.net_speed = 3.0
	b.nr -= 1
	b.since = -0.5
	s.surge.update(b,0.016)
	assert(lens.drops.is_empty(), "Wave not yet hit")
	b.since = 0.1
	s.surge.update(b,0.016)
	var count := lens.drops.size()
	assert(count >= 8 and count <= LensSpray.LIMIT, "Open helm receives spray")
	s.surge.update(b,0.016)
	assert(lens.drops.size() == count, "Only once for a given wave")
	lens.set_process(false)
	var before: float = lens.drops[0].at.y
	lens.advance(1.5)
	assert(lens.drops[0].at.y > before, "Drops run downward")
	var sample: ColorRect = lens.drops[0].node
	assert(float(sample.material.get_shader_parameter("run")) > 0.0)
	# Exercise the real GPU shader under the graphical CI runner too.
	for i in 3: await get_tree().process_frame
	for i in 4:
		b.nr -= 1
		s.surge.update(b,0.016)
	assert(lens.drops.size() <= LensSpray.LIMIT)
	lens.set_process(false)
	lens.advance(7.0)
	assert(lens.drops.is_empty(), "Drops expire and are removed")
	assert(not lens.is_processing())
	print("Gischt: Wellenaufprall, Kajütenschutz, Stillstand, Abwärtsbewegung, Ablauf und HUD-Schichtung OK")
	get_tree().quit()
