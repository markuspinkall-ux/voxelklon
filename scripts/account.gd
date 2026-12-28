extends Node
## Konto beim Forum von Hijacked Ship (Ordner forum). Passwort und E-Mail gehen nur über HTTPS an das Forum. Auf dem Rechner bleibt
## ein zufälliger Schlüssel. Der Spielserver bekommt eine Kennung, die einmal gilt, und fragt damit beim Forum nach.

signal changed
const PATH := "user://konto.cfg"
const PATIENCE := 10.0
var token := ""
var id := 0
var user := ""
var role := ""
var needed := false     # Server: Mitspielen nur mit Konto, sobald das Forum einmal geantwortet hat
var retry := 0.0

func _ready() -> void:
	set_process(Net.dedicated and address() != "")
	if Net.dedicated:
		needed = address() != "" and FileAccess.file_exists("user://konto_noetig")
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

## Antwort des Forums. Ohne „ok“ steht in „fehler“, was man dem Spieler sagt, in „code“ der Grund
func _call(what: String, data := {}) -> Dictionary:
	var a := address()
	if a == "":
		return {"ok": false, "code": "kein_forum", "fehler": "Es ist kein Forum eingetragen."}
	var r := await _post(a, what, data, "")
	if r[0] != HTTPRequest.RESULT_SUCCESS and Net.dedicated and a.begins_with("https://"):
		# Steht das Forum auf demselben Rechner, erreicht er sich unter seiner öffentlichen Adresse oft nicht
		var host := a.trim_prefix("https://").get_slice("/", 0)
		r = await _post(a.replace("https://" + host, "https://127.0.0.1"), what, data, host)
	if r[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": "keine_antwort", "fehler": "Das Forum ist gerade nicht erreichbar. Bitte versuche es später noch einmal."}
	var d = JSON.parse_string(r[3].get_string_from_utf8())
	if not d is Dictionary or not d.get("ok") is bool:
		return {"ok": false, "code": "keine_schnittstelle", "fehler": "Das Forum kennt noch keine Konten für das Spiel."}
	if not d.ok:
		d.merge({"code": "", "fehler": "Das Forum hat abgelehnt."})
		d.fehler = str(d.fehler)
	return d

func _post(base: String, what: String, data: Dictionary, host: String) -> Array:
	var h := HTTPRequest.new()
	h.timeout = PATIENCE
	h.max_redirects = 0
	h.body_size_limit = 2 << 20   # Bilder aus dem Forum
	var head := ["Content-Type: application/json"]
	if host != "":
		head.append("Host: " + host)
		h.set_tls_options(TLSOptions.client(null, host))   # das Zertifikat muss trotzdem zum Forum passen
	add_child(h)
	if h.request("%s/index.php?p=api&do=%s" % [base, what], head, HTTPClient.METHOD_POST, JSON.stringify(data)) != OK:
		h.queue_free()
		return [HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray()]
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
		d.fehler = "Das Forum auf dem Server ist älter als dein Spiel und kann das noch nicht. Bitte versuche es später noch einmal."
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
	var d := await _call("pruefen", {"ticket": t.left(64)})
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
