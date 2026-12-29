extends Node
## Netzwerkfehler und IPv4-Fallback ohne echten Kontoserver testen.
class FakeAccount extends "res://scripts/account.gd":
	var requests: Array[Dictionary] = []
	var fail_write := false

	func _post(base: String, what: String, data: Dictionary, host: String, authority := "", timeout := PATIENCE) -> Array:
		requests.append({"base": base, "what": what, "host": host, "authority": authority, "keys": data.keys()})
		await get_tree().process_frame
		if host == "":
			return [HTTPRequest.RESULT_TIMEOUT, 0, [], PackedByteArray()]
		if fail_write and what == "registrieren":
			return [HTTPRequest.RESULT_TIMEOUT, 0, [], PackedByteArray()]
		return [HTTPRequest.RESULT_SUCCESS, 200, [], '{"ok":true}'.to_utf8_buffer()]

func _ready() -> void:
	var fake := FakeAccount.new()
	Net.args["forum"] = "https://localhost:9443/hijacked-ship"
	add_child(fake)
	var failures := 0
	var d := await fake._call("einloggen", {"username": "test", "password": "testpass"})
	if not d.ok or fake.requests.size() != 3:
		printerr("FEHLER: Verbindungsprüfung mit alternativer IP")
		failures += 1
	else:
		var first: Dictionary = fake.requests[0]
		var second: Dictionary = fake.requests[1]
		var third: Dictionary = fake.requests[2]
		if first.what != "info" or second.what != "info" or not first.keys.is_empty() or not second.keys.is_empty() or third.what != "einloggen" or third.host != "localhost" or third.authority != "localhost:9443" or not third.base.ends_with(":9443/hijacked-ship") or third.base == first.base:
			printerr("FEHLER: Fallback muss Domain, Port und Pfad behalten; Zugangsdaten nur einmal senden")
			failures += 1
	fake.requests.clear()
	fake.fail_write = true
	d = await fake._call("registrieren", {"username": "test", "password": "testpass"})
	if d.ok or fake.requests.size() != 1 or not "bereits angelegt" in d.fehler:
		printerr("FEHLER: Registrierung nach Timeout nicht wiederholen")
		failures += 1
	d = fake._decode([HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR, 0, [], PackedByteArray()], "einloggen")
	if d.ok or not "TLS" in d.fehler:
		printerr("FEHLER: TLS-Fehler muss erkennbar sein")
		failures += 1
	d = fake._decode([HTTPRequest.RESULT_SUCCESS, 401, [], '{"ok":false,"code":"falsch","fehler":"Passwort falsch"}'.to_utf8_buffer()], "einloggen")
	if d.ok or d.code != "falsch":
		printerr("FEHLER: API-Ablehnung muss erhalten bleiben")
		failures += 1
	print("ERGEBNIS Konto-Verbindung: %d Fehler" % failures)
	get_tree().quit(mini(failures, 1))
