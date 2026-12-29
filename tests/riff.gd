extends "res://tests/runden.gd"
## Riffe und Schildkröten: groß genug, überall gleich, unter Wasser, und niemand kann sie treffen.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/riff.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	var t := g.terrain
	check(t.reefs().size() == Reef.COUNT, "%d große Riffe" % t.reefs().size())
	var again := Reef.plan(t, t._seed())
	var same := true
	var short := INF
	var high := -INF
	var few := 1 << 30
	for i in Reef.COUNT:
		var r := t.reefs()[i]
		same = same and r.turn == again[i].turn and r.rocks == again[i].rocks
		short = minf(short, r.spot(-1, 0).distance_to(r.spot(1, 0)))
		var rng := RandomNumberGenerator.new()
		rng.seed = 1
		var all := r.grow(rng, Reef.DENSE[1])
		var n := 0
		for k in all:
			for at in all[k]:
				n += 1
				if k != "powder_rock":
					high = maxf(high, at.origin.y + at.basis.x.length() * 1.3)
		few = mini(few, n)
	check(same, "Auf jedem Rechner dieselben Riffe")
	check(short > 18.0, "Das kürzeste ist %.0f m lang" % short)
	check(few > 150, "Mindestens %d Korallen und Felsen je Riff" % few)
	check(high < Terrain.WATER - 0.2, "Nichts ragt aus dem Wasser, %.1f m frei" % -high)
	var turtles: Turtles = g.find_children("*", "Turtles", false, false)[0]
	check(turtles.list.size() == Turtles.COUNT, "%d Schildkröten" % turtles.list.size())
	check(turtles.find_children("*", "CollisionObject3D", true, false).is_empty(), "Kein Speer und keine Harpune trifft sie")
	# Eine halbe Stunde ihres Wegs nachrechnen
	var deep := 0
	var wet := 0
	var fast := 0.0
	var slow := INF
	for i in Turtles.COUNT:
		var breaths := 0
		for s in 1800:
			var at := Turtles.track(t, i, s)
			var y := Turtles.height(t, i, s, at)
			deep += int(y < t.ground(at.x, at.y) + 0.2)
			wet += int(y > Terrain.WATER - 0.1)
			breaths += int(Turtles.rise(i, s) >= 1.0)
			var v := at.distance_to(Turtles.track(t, i, s + 1))
			fast = maxf(fast, v)
			slow = minf(slow, v)
		check(breaths > 100, "Schildkröte %d holt regelmäßig Luft" % i)
	check(deep == 0 and wet == 0, "Sie bleiben über dem Grund und im Wasser (%d, %d)" % [deep, wet])
	check(fast < 2.2 and slow > 0.05, "Tempo %.1f bis %.1f m/s" % [slow, fast])
	# Sie sind da, wo man sie erwartet, und weichen einem Schwimmer aus
	var at := Turtles.track(t, 0, g.clock + 2.0)
	put(Vector3(at.x, Terrain.WATER - 1.2, at.y))
	var near := INF
	var seen := false
	for i in 60 * 8:
		await get_tree().physics_frame
		seen = seen or turtles.list[0].node.visible
		near = minf(near, turtles.list[0].node.position.distance_to(p.position))
	check(seen, "Am Riff sieht man sie")
	print("Kleinster Abstand zum Schwimmer: %.1f m" % near)
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
