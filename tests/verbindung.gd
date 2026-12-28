extends Node
## Mitspieler, dessen Server mitten im Spiel ausfällt und wiederkommt. Siehe tests/netz.sh
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FEHLER  ") + what)
	fails += int(not ok)

func until(f: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + secs * 1000
	while Time.get_ticks_msec() < end:
		if f.call():
			return true
		await get_tree().create_timer(0.05).timeout
	return false

func _ready() -> void:
	var main := get_node("/root/Main")
	Net.wanted = false   # --join will sofort mitspielen, hier geht es um das Menü
	check(await until(func(): return main.menu and "nicht erreichbar" in main.menu.status.text, 20), "Menü meldet: Server nicht erreichbar")
	printerr("SERVER AN")
	check(await until(func(): return main.menu and Net.link == Net.ON and "Gerade spielt niemand" in main.menu.status.text, 25), "Menü verbindet sich von selbst")
	Net.enter()
	check(await until(func(): return main.game and main.game.lobby, 10), "Wer neu ist, wählt ein Bündnis")
	main.game.srv_found.rpc_id(1, "")
	check(await until(func(): return main.game and main.game.ready_to_play, 10), "Mitspielen führt ins Spiel")
	printerr("SERVER AUS")
	check(await until(func(): return main.menu and Net.wanted, 60), "Abbruch führt ins Menü")
	printerr("SERVER AN")
	check(await until(func(): return main.game and main.game.ready_to_play, 40), "Nach dem Ausfall geht es von selbst weiter")
	print("ERGEBNIS V: %d Fehler" % fails)
	get_tree().quit(mini(fails, 1))
