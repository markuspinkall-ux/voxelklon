extends "res://tests/netz.gd"
## Mitspieler für tests/konto.sh. --schritt nennt, was er tut:
## gast    spielt ohne Konto und hinterlässt Holz
## neu     registriert sich auf demselben Rechner, übernimmt den Stand und bleibt, bis ein anderer Rechner ihn ablöst
## doppelt legt ein zweites Konto an und bekommt den Namen des ersten Spielers nicht
## umzug   loggt sich auf einem neuen Rechner ein, findet alles vor und meldet sich ab
## chef    ist Admin, meldet im Spiel einen Fehler, sperrt den Störer und entsperrt ihn wieder
## stoerer fliegt durch die Sperre aus dem Spiel und erfährt den Grund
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
	var hud: Hud = main.hud
	check(Account.changed.is_connected(hud._refresh_account_buttons), "Kontenmenü erhält Rangänderungen")
	main.leave()
	await menu_there()
	check(not is_instance_valid(hud) or not Account.changed.is_connected(hud._refresh_account_buttons), "Altes Kontenmenü wird vom Kontosignal getrennt")
	Account.changed.emit()
	var old := Account.token
	await Account.logout()
	check(not Account.on() and not FileAccess.file_exists(Account.PATH) and main.menu.guest_signs.visible, "abgemeldet")
	Account.token = old
	check((await Account.ticket()).code == "abgemeldet" and not Account.on(), "der alte Schlüssel gilt nicht mehr")

func press(b: Control, n: String) -> void:
	part(b, n).pressed.emit()

func there(b: Control, n: String) -> bool:
	return await until(func(): return is_instance_valid(b) and part(b, n) != null, 10)

## Steht das irgendwo auf der Tafel?
func shows(b: Control, t: String) -> bool:
	return await until(func(): return b.find_children("*", "Label", true, false).any(func(l): return l.is_visible_in_tree() and t in l.text), 10)

func s_chef() -> void:
	await menu_there()
	await fill(main.menu.enter_box, {"name": "Anna.B", "passwort": PASS})
	check(Account.staff() and main.menu.staff_sign.is_visible_in_tree() and main.menu.member_signs.visible, "Schilder für Forum und Verwaltung")
	main.menu._play()
	check(await inside() and await until(func(): return g.roster.size() == 2, 60), "beide spielen")
	main.hud._open_chat(true)
	check(main.hud.chat_panel.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Chat lässt sich öffnen")
	main.hud._send_chat("Ahoi Kalle")
	main.hud._open_chat(false)
	check(await until(func(): return g.chat_history.any(func(e): return e.name == "Kalle" and e.text == "Ahoi Anna"), 20), "Weltchat empfängt die Nachricht des Mitspielers")
	check(g.chat_history.any(func(e): return e.name == "Anna" and e.text == "Ahoi Kalle"), "Chat-Nachricht des Senders mit authentischem Charakternamen")
	main.hud._show_pause(true)
	await main.hud._open_board(ForumPanel.new())
	var b: Board = main.hud.board
	check(b != null and not main.hud.pause.visible and await there(b, "neu"), "Forum im Spiel")
	check("Version 9.9.9: Test" in part(b, "neuigkeit").text, "die neueste Ankündigung steht oben")
	press(b, "neuigkeit")
	check(await shows(b, "• Papageien"), "Ankündigung im Spiel lesen")
	b.back()
	await there(b, "neu")
	press(b, "neu")
	press(b, "senden")
	check(await until(func(): return b.note.visible, 5) and "Titel" in b.note.text and part(b, "titel") != null, "ohne Titel geht es nicht, der Text bleibt stehen")
	part(b, "titel").text = "Krokodil steckt fest"
	part(b, "text").text = "Es steckt im Felsen."
	press(b, "senden")
	check(await there(b, "antwort") and await shows(b, "Es steckt im Felsen.") and await shows(b, "Version " + Net.version), "Fehler gemeldet, mit Spielversion")
	part(b, "antwort").text = "Danke!"
	press(b, "senden")
	check(await shows(b, "Danke!"), "geantwortet")
	b.back()
	check(await there(b, "themen") and await shows(b, "Krokodil steckt fest") and await shows(b, "1 Antwort"), "steht in der Liste")
	b.back()
	check(main.hud.board == null, "Esc schließt das Forum")
	await main.hud._open_board(StaffPanel.new())
	b = main.hud.board
	check(await shows(b, "Ben.Forum  (Kalle)") and await shows(b, "gerade im Spiel"), "Verwaltung zeigt Konto und Charakter")
	part(b, "suche").text_submitted.emit("kall")
	check(await until(func(): return b.wanted == "kall" and part(b, "Sperren") != null and b.find_children("Sperren", "Button", true, false).size() == 1 and not b.find_children("*", "Label", true, false).any(func(l): return "Anna.B" in l.text), 10), "Suche nach dem Charakternamen")
	# erst sperren, wenn der Störer seine Versuche hinter sich hat (Zeichen: Er schaut nach oben)
	check(await until(func(): return g.players.values().any(func(o): return o != p and o.net_pitch > 0.7), 60), "der Störer ist so weit")
	press(b, "Sperren")
	part(b, "grund").text = "Beleidigung"
	press(b, "sperren")
	check(await there(b, "Entsperren") and await shows(b, "Grund: Beleidigung"), "gesperrt")
	check(await until(func(): return g.roster.size() == 1, 20), "der Gesperrte fliegt raus")
	await wait(12)   # so lange liest er den Grund
	press(b, "Entsperren")
	check(await there(b, "Sperren"), "entsperrt")
	var created := await Account._call("registrieren", {"username": "Loeschtest", "email": "loesch@beispiel.de", "password": PASS, "terms": true})
	check(created.ok, "Testkonto angelegt")
	if created.ok:
		var target := int(created.konto.id)
		var bad := await Account._call("konto_loeschen", {"token": Account.token, "konto": target, "bestaetigung": "falsch"})
		check(not bad.ok, "Löschung ohne richtige Bestätigung abgelehnt")
		var staff := b as StaffPanel
		staff.wanted = "Loeschtest"
		staff.show_list(1)
		check(await shows(b, "Loeschtest") and await there(b, "Löschen"), "Admin sieht Konto-Löschknopf")
		press(b, "Löschen")
		check(await there(b, "konto_loeschen") and part(b, "konto_loeschen").disabled, "Löschen muss bestätigt werden")
		part(b, "loesch_name").text = "Loeschtest"
		part(b, "loesch_name").text_changed.emit("Loeschtest")
		press(b, "konto_loeschen")
		check(await until(func(): return not staff.inside, 10), "Admin löscht Testkonto")
		var rejected := await Account._call("ich", {"token": created.token})
		check(not rejected.ok, "Gelöschtes Konto hat keinen gültigen Token mehr")
		var state := await Account.states([target])
		check(state.get(target, {}).get("geloescht", false), "Server erkennt gelöschte Konten")

func s_stoerer() -> void:
	await menu_there()
	if not Account.on():
		await Account.login("Ben.Forum", PASS)
	check(Account.on() and not Account.staff() and not main.menu.staff_sign.visible, "Mitglied sieht keine Verwaltung")
	main.menu._play()
	check(await inside(), "spielt")
	g.srv_who.rpc_id(1)
	g.srv_kick.rpc_id(1, 1)
	await wait(1.0)
	check(g.staff_list.is_empty(), "Mitglied erfährt keine Konten und wirft niemanden raus")
	var denied := await Account._call("konto_loeschen", {"token": Account.token, "konto": 1, "bestaetigung": "Anna.B"})
	check(not denied.ok, "Mitglied darf keine Konten löschen")
	check(await until(func(): return g.chat_history.any(func(e): return e.name == "Anna" and e.text == "Ahoi Kalle"), 20), "Globale Nachricht auch auf anderer Insel")
	g.srv_chat.rpc_id(1, "Ahoi Anna")
	g.srv_chat.rpc_id(1, "Spamtest")
	await wait(1.0)
	check(not g.chat_history.any(func(e): return e.text == "Spamtest"), "Server bremst Chat-Spam")
	p.pitch = 0.8
	check(await until(func(): return main.menu != null and "gesperrt" in main.menu.notice, 90), "fliegt durch die Sperre raus")
	await menu_there()
	main.menu._play()
	check(await until(func(): return main.menu != null and "Beleidigung" in main.menu.notice, 20), "beim nächsten Versuch steht der Grund da")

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
