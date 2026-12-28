extends "res://tests/netz.gd"
## Mitspieler für tests/konto.sh. --schritt nennt, was er tut:
## gast    spielt ohne Konto und hinterlässt Holz
## neu     registriert sich auf demselben Rechner, übernimmt den Stand und bleibt, bis ein anderer Rechner ihn ablöst
## doppelt legt ein zweites Konto an und bekommt den Namen des ersten Spielers nicht
## umzug   loggt sich auf einem neuen Rechner ein, findet alles vor und meldet sich ab
## falsch  ohne Konto oder mit einer erfundenen Kennung kommt man nicht hinein
const PASS := "geheim123"

func _ready() -> void:
	main = get_node("/root/Main")
	await call("s_" + Net.args.schritt)
	print("ERGEBNIS %s: %d Fehler" % [Net.args.schritt, fails])
	get_tree().quit(mini(fails, 1))

func part(page: Control, n: String) -> Node:
	return page.find_child(n, true, false)

func menu_there() -> bool:
	return await until(func(): return main.menu and Net.link == Net.ON and not Net.info.is_empty(), 20)

func inside() -> bool:
	if not await until(func(): return main.game and (main.game.lobby or main.game.ready_to_play), 30):
		return false
	if main.game.lobby:
		main.game.srv_found.rpc_id(1, "Crew")
	if not await until(func(): return main.game and main.game.ready_to_play and main.game.players.has(main.game.me), 30):
		return false
	g = main.game
	p = g.players[g.me]
	await wait(0.5)
	return true

func fill(page: Control, values: Dictionary) -> String:
	for k in values:
		part(page, k).text = values[k]
	part(page, "los").pressed.emit()
	await until(func(): return not is_instance_valid(page) or not part(page, "los").disabled, 15)
	return part(page, "fehler").text if is_instance_valid(page) and part(page, "fehler").visible else ""

func s_gast() -> void:
	Cfg.player_name = "Anna"
	Cfg.look = {"model": "captain", "hat": "own", "tone": 4, "vest": 0}
	Cfg.save()
	check(await menu_there() and not Net.info.account, "Server ohne Forum verlangt kein Konto")
	Net.enter()
	check(await inside(), "spielt als Gast")
	g.srv_inv.rpc_id(1, "drop", 0)   # ohne Pistole ist der Rucksack wiederzuerkennen
	check(await until(func(): return g.bag.count("pistol") == 0 and g.bag.count("blueprint") == 1, 5), "hat etwas verändert")

func s_neu() -> void:
	check(await menu_there() and Net.info.account, "Server verlangt ein Konto")
	var m: Menu = main.menu
	m._play()
	await wait(0.3)
	check(main.game == null and m.enter_box.visible and m.pop.visible, "Beitreten ohne Konto öffnet das Einloggen")
	check("falsch" in await fill(m.enter_box, {"name": "Anna", "passwort": "stimmt nicht"}), "falsches Passwort wird gemeldet")
	m._open(m.join_box)
	var form := {"email": "anna@beispiel.de", "name": "Anna.B", "passwort": PASS, "noch_einmal": "anders123"}
	check("stimmen nicht" in await fill(m.join_box, form), "ungleiche Passwörter werden gemeldet")
	form.noch_einmal = PASS
	check("Datenschutz" in await fill(m.join_box, form), "Zustimmung ist Pflicht")
	part(m.join_box, "zustimmung").button_pressed = true
	check(await fill(m.join_box, form) == "" and Account.on() and Account.user == "Anna.B" and (Account.id == 1) == (Account.role == "admin"), "registriert, nur das erste Konto ist Admin")
	check(m.get_children().any(func(c): return c is CharPanel and c.name_edit.text == "Anna"), "danach legt man den Namen im Spiel fest")
	check(not m.pop.visible and not m.guest_signs.visible and part(m.who, "abmelden") != null and part(m.join_box, "passwort").text == "", "Menü zeigt das Konto und vergisst das Passwort")
	check(Cfg.player_name == "Anna" and Cfg.look.model == "captain", "Charakter bleibt")
	var text := FileAccess.get_file_as_string(Account.PATH) + FileAccess.get_file_as_string(Cfg.PATH)
	check(Account.token in text and not PASS in text, "gespeichert ist nur der Schlüssel, nicht das Passwort")
	m._play()
	check(await inside(), "Beitreten mit Konto")
	check(g.bag.count("pistol") == 0 and g.bag.count("blueprint") == 1 and g.roster[g.me].name == "Anna", "Rucksack aus der Zeit ohne Konto ist da")
	print("SCHRITT drin")
	check(await until(func(): return main.menu != null and "anderen Rechner" in main.menu.notice, 90), "ein zweiter Rechner löst den ersten ab")
	check(Account.on(), "angemeldet bleibt er trotzdem")

## Während Anna spielt: niemand heißt wie Anna
func s_doppelt() -> void:
	await menu_there()
	part(main.menu.join_box, "zustimmung").button_pressed = true
	check(await fill(main.menu.join_box, {"email": "ben@beispiel.de", "name": "Ben.Forum", "passwort": PASS, "noch_einmal": PASS}) == "", "zweites Konto")
	check(Cfg.player_name == "Ben.Forum", "der Benutzername ist der Vorschlag für den Namen")
	for e in [["Spieler", "zuerst einen Namen"], ["AN-NA", "schon jemand"], ["Аnna", "geht nicht"]]:   # das letzte A ist kyrillisch
		Cfg.player_name = e[0]
		main.menu._play()
		check(await until(func(): return main.menu and e[1] in main.menu.notice, 20), "„%s“ wird abgelehnt" % e[0])
		await menu_there()
	Cfg.player_name = "Kalle"
	main.menu._play()
	check(await inside(), "ein freier Name geht")
	var names: Array = g.roster.values().map(func(r): return r.name)
	names.sort()
	check(names == ["Anna", "Kalle"], "im Spiel stehen nur die Namen der Charaktere")
	check(g._name_key("Lilo 10") == g._name_key("lIl0-1O"), "leicht verwechselte Namen gelten als gleich")

func s_umzug() -> void:
	check(await menu_there(), "neuer Rechner")
	check(await fill(main.menu.enter_box, {"name": "anna@beispiel.de", "passwort": PASS}) == "" and Account.on(), "eingeloggt mit E-Mail")
	main.menu._play()
	check(await inside(), "Beitreten")
	check(g.bag.count("pistol") == 0 and g.bag.count("blueprint") == 1, "derselbe Rucksack")
	check(g.roster.size() == 1 and g.roster[g.me].name == "Anna" and g.roster[g.me].look.model == "captain", "derselbe Charakter, nur einmal im Spiel")
	check(Cfg.look.model == "captain" and Cfg.player_name == "Anna", "das Startmenü kennt ihn jetzt auch")
	main.leave()
	await menu_there()
	var old := Account.token
	await Account.logout()
	check(not Account.on() and not FileAccess.file_exists(Account.PATH) and main.menu.guest_signs.visible, "abgemeldet")
	Account.token = old
	check((await Account.ticket()).code == "abgemeldet" and not Account.on(), "der alte Schlüssel gilt nicht mehr")

func s_falsch() -> void:
	check(await menu_there(), "Menü")
	for t in ["", "erfunden"]:
		seek_as(t)
		await until(func(): return main.menu and "abgelaufen" in main.menu.notice, 15)
		check(main.menu != null and "abgelaufen" in main.menu.notice, "Kennung „%s“ wird abgelehnt" % t)
		await menu_there()

## Ein verändertes Spiel: tritt bei und schickt eine eigene Kennung
func seek_as(t: String) -> void:
	main.menu.notice = ""
	Net.info.account = false
	Net.enter()
	main.game.srv_hello.rpc_id(1, "Dieb", Net.version, "", "konto:1", {}, t)
