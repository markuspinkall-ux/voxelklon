extends "res://tests/runden.gd"
## Zu Fuß durch den Einmaster: Bug, Anker, Laderaum, Koje, Ausguck, Steuer.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/an_bord.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	await wait(0.5)
	g.save_path = ""
	put(g.isle_of(g.big.position).coast_at(PI / 2 - g.big.rotation.y, -2.0) + Vector3.UP * 0.2)
	g.srv_use(g.big.id, 8)
	await wait(0.3)
	check(g.aboard(1) and g.helmsman() == 0, "An Bord")
	await _on_deck()
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

## An Deck zu einem Ort im Schiff laufen, geradeaus wie ein Spieler
func _walk(to: Vector3, secs := 6.0) -> bool:
	for i in int(secs * 20):
		var d := to - p.deck
		d.y = 0.0
		if d.length() < 0.35:
			break
		p.bot_wish = g.big.global_basis * d.normalized()
		await wait(0.05)
	p.bot_wish = Vector3.ZERO
	await wait(0.2)
	if p.deck.distance_to(to) >= 0.8:
		print("WEG nach ", to, " endet bei ", p.deck)
	return p.deck.distance_to(to) < 0.8

## Einmal durchs ganze Schiff, zu Fuß
func _on_deck() -> void:
	check(await _walk(Vector3(2.0, ShipDeck.MAIN, 0.8)) and await _walk(Vector3(2.0, ShipDeck.MAIN, 5.2)) and await _walk(ShipDeck.ANCHOR), "Zu Fuß zum Bug")
	check(ShipDeck.spot(p.deck) == "anchor", "Am Anker")
	p._use_deck()
	check(g.big.data.get("anchor", false), "Anker geworfen")
	check(await _walk(Vector3(0, ShipDeck.MAIN, 6.0)) and await _walk(Vector3(-1.4, ShipDeck.MAIN, 4.0)) and await _walk(Vector3(-1.4, ShipDeck.MAIN, 1.0)), "Um die Luke herum")
	check(await _walk(Vector3(0, ShipDeck.MAIN, 1.1)) and await _walk(Vector3(0, ShipDeck.HOLD, 5.6)), "Die Treppe hinunter")
	check(await _walk(Vector3(1.4, ShipDeck.HOLD, 4.5)) and await _walk(Vector3(1.4, ShipDeck.HOLD, -3.0)), "Durch den Laderaum")
	await _walk(Vector3(5.0, 0, -3.0), 1.5)
	check(p.deck.x < 2.6 and p.deck.y > 1.3, "Die Bordwand hält")
	check(await _walk(Vector3(1.4, ShipDeck.HOLD, 5.6)) and await _walk(Vector3(0, ShipDeck.HOLD, 5.6)) and await _walk(Vector3(0, ShipDeck.MAIN, 1.0)), "Wieder hinauf")
	check(await _walk(Vector3(1.0, ShipDeck.MAIN, 0.5)) and await _walk(Vector3(1.0, ShipDeck.MAIN, -2.2)) and await _walk(Vector3(0, ShipDeck.MAIN, -3.2)) and await _walk(Vector3(0, 4.4, -6.0)), "In die Koje des Kapitäns")
	check(await _walk(Vector3(0, ShipDeck.MAIN, -3.0)) and await _walk(Vector3(1.0, ShipDeck.MAIN, -2.0)) and await _walk(Vector3(2.4, ShipDeck.MAIN, -1.6)), "Zu den Wanten")
	check(ShipDeck.spot(p.deck) == "climb", "Hier geht es hinauf")
	p._use_deck()
	p.bot_wish = Vector3(0, 0, -1)
	while p.climb >= 0.0:
		await wait(0.02)
	p.bot_wish = Vector3.ZERO
	await wait(0.4)
	check(p.climb < 0.0 and p.deck.distance_to(ShipDeck.NEST) < 0.6, "Im Ausguck, %.1f m über dem Meer" % (p.position.y - Terrain.WATER))
	await _walk(Vector3(6, 0, 0), 1.5)
	check(p.deck.y > 12.5, "Die Brüstung hält")
	g.srv_sails()
	check(g.big.data.sails == false, "Segel eingeholt")
	g.srv_sails()
	p._use_deck()
	p.bot_wish = Vector3(0, 0, 1)
	await wait(0.1)
	while p.climb >= 0.0:
		await wait(0.02)
	p.bot_wish = Vector3.ZERO
	await wait(0.4)
	check(p.deck.y < 4.6 and p.climb < 0.0, "Wieder an Deck")
	check(await _walk(Vector3(2.45, ShipDeck.MAIN, -2.2)) and await _walk(Vector3(2.45, 6.0, -4.6)) and await _walk(ShipDeck.HELM), "Die Treppe zum Achterdeck")
	p._use_deck()
	check(g.helmsman() == 1, "Am Steuer")
	await wait(0.2)
	var from := g.big.position
	p.bot_wish = Vector3(0, 0, -1)
	await wait(3.0)
	check(g.big.position.distance_to(from) < 0.1, "Der Anker hält das Schiff")
	p.bot_wish = Vector3(0, 0, 1)
	await wait(1.5)
	p.bot_wish = Vector3.ZERO
	p._use_deck()
	p.deck = ShipDeck.ANCHOR
	g.srv_anchor()
	check(g.helmsman() == 0 and not g.big.data.anchor, "Anker eingeholt")
	await _helm()
	p.bot_wish = Vector3(0, 0, -1)
	await wait(6.0)
	p.bot_wish = Vector3.ZERO
	p._use_deck()
	from = g.big.position
	await wait(3.0)
	check(g.helmsman() == 0 and g.big.position.distance_to(from) > 15.0, "Ohne Steuermann hält das Schiff Kurs, %d m in 3 Sekunden" % g.big.position.distance_to(from))
	check(await _walk(Vector3(2.45, 6.0, -4.6)) and p.position.distance_to(g.big.to_global(p.deck)) < 0.2, "Dabei läuft man an Deck umher")
	await _helm()

