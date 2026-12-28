extends "res://tests/runden.gd"
## Folgen der Brecher: Wasser im Laderaum, Rutschen an Deck.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/brecher.gd

var s: Thing

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	await wait(0.5)
	g.save_path = ""
	g.battle.calm = 1e9
	s = g.big
	g._board(1, s)
	await wait(0.3)
	var beach := s.net_pos
	var sea := Vector3.ZERO
	for r in range(150, 1500, 10):
		sea = Vector3(cos(0.4) * r, Catalog.SHIP_Y, sin(0.4) * r)
		if Waves.open(sea.x, sea.z) == 1.0:
			break
	g.cl_halt(s.id, sea, PI - Waves.heading)   # die See kommt von der Seite
	for w in [0, 3]:
		Net.args["wetter"] = str(w)
		_water(0.0)
		await wait(0.2)
		for e in [["An Deck", Vector3(0.9, ShipDeck.MAIN, 0.5), true], ["Unter Deck", Vector3(1.2, ShipDeck.HOLD, 3.5), false], ["In der Koje", Vector3(0, 4.45, -6.0), false]]:
			await _before()
			p.deck = e[1]
			await wait(0.5)
			var from := p.deck
			await wait(3.2)
			var far := p.deck.distance_to(from)
			check(far > 0.8 and absf(p.deck.x) < 3.3 if e[2] else far < 0.1, "%s, Wetter %d: %.1f m gerutscht, Ende bei %s" % [e[0], w, far, p.deck.snappedf(0.1)])
		_water(0.0)
		var top := 0.0
		var last := 0.0
		var hits := 0
		for i in 600:
			await wait(0.2)
			var now: float = s.data.get("water", 0.0)
			hits += int(now > last + 0.02)
			last = now
			top = maxf(top, now)
		print("Wetter %d: Laderaum in 2 Minuten höchstens %d %% voll, am Ende %d %%, %d Brecher" % [w, roundi(top * 100), roundi(last * 100), hits])
		check(hits >= 3 and (top < 0.2 if w == 0 else top > 0.25 and top <= Battle.WASHED + 0.001), "Brecher füllen den Laderaum, versenken das Schiff aber nicht")
	g.cl_halt(s.id, beach, 0.0)
	await wait(35.0)
	check(s.data.get("water", 0.0) == 0.0, "In ruhigem Wasser läuft es ab")
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

func _water(w: float) -> void:
	s.data["water"] = w

## Wartet bis eine Sekunde vor dem nächsten Brecher
func _before() -> void:
	while true:
		var b := Waves.breaker(s.id, s.position)
		if not b.is_empty() and b.since > -1.0 and b.since < -0.8:
			return
		await get_tree().physics_frame
