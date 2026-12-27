extends Node
## Misst die Rechenzeit des Servers mit allen Tieren und einem großen Haus.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --bot=res://tests/last.gd
func _ready() -> void:
	await get_tree().create_timer(0.5).timeout
	var g: Game = get_node("/root/Main").game
	for i in 200:
		g._spawn("h_floor", Vector3(i % 20 * 3.0 - 30.0, 25.0, i / 20 * 3.0 - 15.0), 0.0, 0, 1.0, null, 1)
	# Der Zähler der Engine rechnet den Start mit ein, deshalb selbst messen
	var sum := 0
	var top := 0
	for i in 900:
		var t := Time.get_ticks_usec()
		g._physics_process(1.0 / 60.0)
		t = Time.get_ticks_usec() - t
		sum += t
		top = maxi(top, t)
		if i % 60 == 0:
			await get_tree().physics_frame
	print("%d Krabben, %d Fische, %d Dinge: %.2f ms im Mittel, %.2f ms höchstens (Budget 16,7 ms)" % [g.crabs.size(), g.fishes.size(), g.things.size(), sum / 900000.0, top / 1000.0])
	var t0 := Time.get_ticks_usec()
	g.save_path = "user://last_test.dat"
	g.save()
	print("Speichern: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	g._forget()
	get_tree().quit()
