extends Node
## Konto beim Forum von Hijacked Ship (Ordner forum). Passwort und E-Mail gehen nur über HTTPS an das Forum. Auf dem Rechner bleibt
## ein zufälliger Schlüssel. Der Spielserver bekommt eine Kennung, die einmal gilt, und fragt damit beim Forum nach.

signal changed
const PATH := "user://konto.cfg"
const PATIENCE := 30.0
const PROBE_TIMEOUT := 7.0
const SERVER_TIMEOUT := 10.0
var forum_route := {}
var route_until := 0
var token := ""
var id := 0
var user := ""
var role := ""
var needed := false     # Server: Mitspielen nur mit Konto, sobald das Forum einmal geantwortet hat
var retry := 0.0

func _ready() -> void:
	set_process(Net.dedicated and address() != "")
	if Net.dedicated:
		needed = Net.preview_server or (address() != "" and FileAccess.file_exists("user://konto_noetig"))
		return
	var f := ConfigFile.new()
	if f.load(PATH) == OK and f.get_value("konto", "forum", "") == address():   # nie an ein anderes Forum schicken
		token = str(f.get_value("konto", "token", ""))
		id = int(f.get_value("konto", "id", 0))
		user = str(f.get_value("konto", "name", ""))
		role = str(f.get_value("konto", "rolle", ""))

## Adresse des Forums, leer ohne Forum. Ein Server ohne eigene Einstellungsdatei (Tests, LAN) braucht keine Konten
func address() -> String:
	var a: String = Net.args.get("forum", OS.get_environment("HIJACKED_SHIP_FORUM"))
	if a == "":
		a = Net.forum
	if a == "" and (not Net.dedicated or Net.args.has("config")):
		for l in FileAccess.get_file_as_string("res://ui/forum.txt").split("\n"):
			if l.begins_with("http"):
				a = l
	a = a.strip_edges().trim_suffix("/")
	var here := a.begins_with("http://127.0.0.1:") or a.begins_with("http://localhost:")
	return a if a.begins_with("https://") or here else ""

func on() -> bool:
	return token != ""

func title() -> String:
	return user + {"admin": ", Admin", "moderator": ", Moderator"}.get(role, "")

# --- Anfragen ----------------------------------------------------------------------

## Transportfehler sind keine Ablehnung von Benutzername oder Passwort. Keine Zugangsdaten protokollieren.
func _transport_error(r: Array, what: String) -> Dictionary:
	var reason: String
	match int(r[0]):
		HTTPRequest.RESULT_CANT_RESOLVE: reason = "DNS-Auflösung fehlgeschlagen"
		HTTPRequest.RESULT_CANT_CONNECT: reason = "Verbindung zum Kontoserver fehlgeschlagen (Port 443, Firewall oder Netzwerk)"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: reason = "HTTPS-Zertifikat oder TLS-Verbindung fehlgeschlagen (Systemdatum und Zertifikate prüfen)"
		HTTPRequest.RESULT_TIMEOUT: reason = "Zeitüberschreitung"
		HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED: reason = "Unerwartete HTTP-Weiterleitung"
		HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE: reason = "Verbindung unterbrochen oder keine Antwort"
		HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED, HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH: reason = "Unvollständige oder beschädigte HTTP-Antwort"
		_: reason = "HTTP-Verbindungsfehler"
	var detail := "%s (Netzwerkcode %s, HTTP %s)" % [reason, r[0], r[1]]
	print("Konto-API / %s: %s" % [what, detail])
	return {"ok": false, "code": "keine_antwort", "fehler": detail + ". Prüfe die Verbindung zum Forum."}

func _decode(r: Array, what: String) -> Dictionary:
	if r[0] != HTTPRequest.RESULT_SUCCESS:
		return _transport_error(r, what)
	var d = JSON.parse_string(r[3].get_string_from_utf8())
	if not d is Dictionary or not d.get("ok") is bool:
		return {"ok": false, "code": "keine_schnittstelle", "fehler": "Der Kontoserver hat keine gültige API-Antwort geliefert (HTTP %s)." % r[1]}
	if d.ok and (int(r[1]) < 200 or int(r[1]) >= 300):
		return {"ok": false, "code": "keine_schnittstelle", "fehler": "Unerwarteter HTTP-Status %s vom Kontoserver." % r[1]}
	if not d.ok:
		d.merge({"code": "", "fehler": "Das Forum hat abgelehnt."})
		d.fehler = str(d.fehler)
	return d

## Vor dem Senden von Zugangsdaten die Verbindung prüfen. Nur info ist beliebig wiederholbar.
## Direkte IP-Adressen behalten den Host-Header und die TLS-Prüfung des ursprünglichen Domainnamens.
func _probe(a: String) -> Dictionary:
	var route := {"base": a, "host": "", "authority": "", "forum": a}
	var r := await _post(a, "info", {}, "", "", PROBE_TIMEOUT)
	if r[0] == HTTPRequest.RESULT_SUCCESS:
		return {"route": route, "result": _decode(r, "info")}
	var first := _transport_error(r, "info")
	# Weiterleitungen nicht umgehen; nie Zugangsdaten an ein anderes Ziel weiterleiten.
	if not a.begins_with("https://") or r[0] == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
		return {"route": {}, "result": first}
	var authority := a.trim_prefix("https://").get_slice("/", 0)
	var host := authority.get_slice(":", 0)
	# Die IP-Alternative ist für DNS-Namen gedacht (keine IP-Literale oder Benutzerinformationen).
	var hostname := RegEx.new()
	hostname.compile("^[a-zA-Z0-9.-]+(:[0-9]+)?$")
	if hostname.search(authority) == null or host.is_valid_ip_address():
		return {"route": {}, "result": first}
	var suffix := a.substr(("https://" + authority).length())
	var port_suffix := authority.substr(host.length())
	IP.clear_cache(host)
	var attempts: Array[String] = []
	# Ein dedizierter Server kann sein eigenes öffentliches Forum oft nicht über den Router erreichen.
	if Net.dedicated:
		var local := "https://127.0.0.1" + port_suffix + suffix
		r = await _post(local, "info", {}, host, authority, PROBE_TIMEOUT)
		if r[0] == HTTPRequest.RESULT_SUCCESS:
			var d := _decode(r, "info")
			return {"route": {"base": local, "host": host, "authority": authority, "forum": a}, "result": d}
		attempts.append("Lokal: Netzwerkcode %s" % r[0])
	for kind in [IP.TYPE_IPV4, IP.TYPE_IPV6]:
		var family := "IPv4" if kind == IP.TYPE_IPV4 else "IPv6"
		var lookup := IP.resolve_hostname_queue_item(host, kind)
		if lookup == IP.RESOLVER_INVALID_ID:
			attempts.append(family + ": DNS nicht verfügbar")
			continue
		var deadline := Time.get_ticks_msec() + 3000
		while IP.get_resolve_item_status(lookup) == IP.RESOLVER_STATUS_WAITING and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		var ip := IP.get_resolve_item_address(lookup) if IP.get_resolve_item_status(lookup) == IP.RESOLVER_STATUS_DONE else ""
		IP.erase_resolve_item(lookup)
		if ip == "":
			attempts.append(family + ": keine Adresse")
			continue
		var literal := "[" + ip + "]" if ":" in ip else ip
		var base := "https://" + literal + port_suffix + suffix
		r = await _post(base, "info", {}, host, authority, PROBE_TIMEOUT)
		if r[0] == HTTPRequest.RESULT_SUCCESS:
			var d := _decode(r, "info")
			return {"route": {"base": base, "host": host, "authority": authority, "forum": a}, "result": d}
		attempts.append("%s: Netzwerkcode %s" % [family, r[0]])
		_transport_error(r, "info " + family)
	first.fehler += " Alternativen: " + "; ".join(attempts) + "."
	return {"route": {}, "result": first}

## Diagnose ohne Benutzername, Passwort oder Token. Ein erfolgreicher Weg wird kurz wiederverwendet.
func diagnose() -> String:
	var a := address()
	if a == "":
		return "Es ist kein Forum eingetragen."
	var p := await _probe(a)
	if p.result.ok:
		forum_route = p.route
		route_until = Time.get_ticks_msec() + 120000
		return "Konto-API erreichbar (HTTPS-Verbindung erfolgreich)." if a.begins_with("https://") else "Konto-API erreichbar (lokaler Test)."
	forum_route = {}
	return str(p.result.fehler)

## Antwort des Forums. Keine automatische Wiederholung von Schreibanfragen nach unklarer Übertragung.
func _call(what: String, data := {}) -> Dictionary:
	var a := address()
	if a == "":
		return {"ok": false, "code": "kein_forum", "fehler": "Es ist kein Forum eingetragen."}
	var route := {"base": a, "host": "", "authority": "", "forum": a}
	if a.begins_with("https://"):
		if forum_route.get("forum") == a and Time.get_ticks_msec() < route_until:
			route = forum_route
		else:
			var p := await _probe(a)
			if not p.result.ok:
				return p.result
			route = p.route
			forum_route = route
			route_until = Time.get_ticks_msec() + 120000
			if what == "info":
				return p.result
	var r := await _post(route.base, what, data, route.host, route.authority, SERVER_TIMEOUT if Net.dedicated else PATIENCE)
	if r[0] != HTTPRequest.RESULT_SUCCESS:
		forum_route = {}
		var d := _transport_error(r, what)
		if what == "registrieren" and r[0] in [HTTPRequest.RESULT_TIMEOUT, HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE]:
			d.fehler += " Das Konto könnte bereits angelegt worden sein. Versuche dich zuerst einzuloggen."
		return d
	return _decode(r, what)

func _post(base: String, what: String, data: Dictionary, host: String, authority := "", timeout := PATIENCE) -> Array:
	var h := HTTPRequest.new()
	h.timeout = timeout
	h.max_redirects = 0
	h.body_size_limit = 2 << 20   # Bilder aus dem Forum
	var head := ["Content-Type: application/json"]
	if host != "":
		head.append("Host: " + authority)
		h.set_tls_options(TLSOptions.client(null, host))   # niemals Zertifikatsprüfung abschalten
	add_child(h)
	var err := h.request("%s/index.php?p=api&do=%s" % [base, what], head, HTTPClient.METHOD_POST, JSON.stringify(data))
	if err != OK:
		h.queue_free()
		print("Konto-API: HTTP-Anfrage konnte nicht gestartet werden (Fehler %d)" % err)
		return [HTTPRequest.RESULT_REQUEST_FAILED, 0, [], PackedByteArray()]
	var r: Array = await h.request_completed
	h.queue_free()
	return r

# --- Spieler -----------------------------------------------------------------------

## Fehlertext oder leer
func register(name_: String, email: String, password: String) -> String:
	return _enter(await _call("registrieren", {"username": name_, "email": email, "password": password, "terms": true}))

func login(name_: String, password: String) -> String:
	return _enter(await _call("einloggen", {"username": name_, "password": password}))

func _enter(d: Dictionary) -> String:
	if not d.ok:
		return d.fehler
	if not d.has("token"):
		return str(d.get("hinweis", "Bitte logge dich jetzt ein."))
	token = str(d.token)
	_take(d.konto)
	return ""

func _take(k: Dictionary) -> void:
	id = int(k.id)
	user = str(k.name)
	role = str(k.rolle)
	if Cfg.account != id:   # wer auf diesem Rechner zuerst ein Konto hat, behält Name und Aussehen, das nächste beginnt neu
		if Cfg.account != 0 or Cfg.player_name == "Spieler":
			Cfg.player_name = user.left(16)
		if Cfg.account != 0:
			Cfg.look = {}
		Cfg.account = id
		Cfg.save()
	_keep()
	changed.emit()

func _keep() -> void:
	var f := ConfigFile.new()
	for e in [["forum", address()], ["token", token], ["id", id], ["name", user], ["rolle", role]]:
		f.set_value("konto", e[0], e[1])
	f.save(PATH)
	if OS.get_name() == "Linux":
		FileAccess.set_unix_permissions(PATH, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)

## Auf diesem Rechner sofort, beim Forum sobald es antwortet
func logout() -> void:
	var old := token
	_forget()
	await _call("ausloggen", {"token": old})

func _forget() -> void:
	token = ""
	id = 0
	user = ""
	role = ""
	DirAccess.remove_absolute(PATH)
	changed.emit()

## Ist die Anmeldung noch gültig? Holt auch einen neuen Rang
func refresh() -> void:
	if not on():
		return
	var with := token
	var d := await _call("ich", {"token": with})
	if token != with:
		return
	if d.ok:
		_take(d.konto)
	elif d.code == "abgemeldet":
		_forget()

func early_release() -> Dictionary:
	if not on():
		return {}
	return await _call("vorab_release", {"token": token})

func ticket() -> Dictionary:
	if not on():
		return {"ok": false, "code": "abgemeldet", "fehler": "Zum Mitspielen auf diesem Server brauchst du ein Konto. Logge dich ein oder registriere dich."}
	var d := await _call("ticket", {"token": token})
	if not d.ok and d.code == "abgemeldet":
		_forget()
	return d

func staff() -> bool:
	return on() and role in ["admin", "moderator"]

## Für Forum und Verwaltung. then bekommt die Antwort, solange es die Seite noch gibt, von der sie kam
func ask(what: String, data: Dictionary, then: Callable) -> void:
	var with := token
	var all := data.duplicate()
	all.token = with
	var d := await _call(what, all)
	if not d.ok and d.code == "abgemeldet" and token == with:
		_forget()
	if not d.ok and d.code == "unbekannt":
		d.fehler = "Die Forum-API unter %s kennt die Aktion %s nicht. Aktualisiere das Forum mit server_forum.py; prüfe danach die API-Version." % [address(), what]
	if then.is_valid():
		then.call(d)

# --- Server ------------------------------------------------------------------------

## Fragt das Forum, bis es einmal geantwortet hat. Vorher spielt man wie bisher ohne Konto, danach nur noch mit
func _process(dt: float) -> void:
	retry -= dt
	if needed or retry > 0.0:
		return
	retry = 60.0
	if (await _call("info")).ok:
		needed = true
		FileAccess.open("user://konto_noetig", FileAccess.WRITE)
		print("Forum gefunden: Mitspielen nur noch mit Konto")

func check(t: String) -> Dictionary:
	var d := await _call("pruefen", {"ticket": t.left(64), "preview": Net.preview_server})
	if d.ok and Net.preview_server and not d.get("preview_allowed", false):
		return {"ok": false, "code": "vorab", "fehler": "Der Vorabzugang wurde nicht bestätigt."}
	if d.ok and (not d.get("konto") is Dictionary or int(d.konto.get("id", 0)) <= 0):
		return {"ok": false, "code": "", "fehler": "Das Forum hat unverständlich geantwortet."}
	return d

## Rang und Sperre der Konten, die gerade spielen: Nummer → {rolle, gesperrt}. Leer, wenn das Forum nicht antwortet
func states(ids: Array) -> Dictionary:
	var out := {}
	var d := await _call("konten", {"ids": ids})
	if d.ok and d.get("konten") is Array:
		for k in d.konten:
			out[int(k.id)] = k
	return out
