extends Node
## Misst die Rechenzeit des Servers mit 48 Gegnern gleichzeitig.
func _ready() -> void:
	await get_tree().create_timer(0.5).timeout
	var g: Game = get_node("/root/Main").game
	g._start_wave()
	g.queue = []
	for i in 48:
		g._spawn_alien(["runner", "shooter", "brute"][i % 3], g.landing_spot())
	var sum := 0.0
	var top := 0.0
	for i in 60:
		await get_tree().physics_frame
	var t0 := Time.get_ticks_usec()
	for a in g.aliens.values():
		a._choose()
	print("Wegsuche: %.2f ms je Gegner" % ((Time.get_ticks_usec() - t0) / 48000.0))
	for i in 900:
		await get_tree().physics_frame
		g.stats[1].hp = 100.0
		var t := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sum += t
		top = maxf(top, t)
	print("48 Gegner: %.2f ms im Mittel, %.2f ms höchstens (Budget 16,7 ms)" % [sum / 900, top])
	get_tree().quit()
