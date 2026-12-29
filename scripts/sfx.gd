extends Node
## Die meisten Klänge werden beim Start berechnet. Aufnahmen von Tieren, Holz, Wetter und anderem kommen aus sounds/.

const RATE := 22050
const FILES := {"hack": 3, "timber": 1, "bamboo": 3, "bamboo_break": 1, "grass": 3, "effort": 6, "eat": 2, "drink": 2, "parrot": 4, "gull": 3, "cannon": 2, "hull": 2, "plunge": 1, "breaker": 3, "thunder": 2, "rumble": 2}   # Aufnahmen je Klang
var streams := {}

func _ready() -> void:
	seed(7)
	streams["shot"] = make(0.9, func(t): return noise() * exp(-t * 7) * 1.1 + sin(t * 380 * exp(-t * 7)) * exp(-t * 8))
	for n in FILES:
		streams[n] = range(FILES[n]).map(func(i): return load("res://sounds/%s_%d.ogg" % [n, i + 1]))
	streams["crumble"] = make(0.9, func(t): return noise() * exp(-fmod(t, 0.11 + 0.05 * int(t * 5)) * 60) * exp(-t * 4) * 0.8 + sin(t * 1500) * exp(-fmod(t, 0.17) * 70) * exp(-t * 5) * 0.2)
	streams["swing"] = make(0.18, func(t): return noise() * sin(PI * t / 0.18) * 0.12)
	streams["chop"] = make(0.16, func(t): return noise() * exp(-t * 60) * 0.7 + sin(t * 900) * exp(-t * 35) * 0.5)
	streams["stone"] = make(0.2, func(t): return noise() * exp(-t * 70) * 0.6 + sin(t * 9500) * exp(-t * 40) * 0.25 + sin(t * 2300) * exp(-t * 50) * 0.4)
	streams["crack"] = make(0.15, func(t): return noise() * exp(-fmod(t, 0.05) * 90) * exp(-t * 18) * 0.8)
	streams["rustle"] = make(0.35, func(t): return noise() * sin(PI * t / 0.35) * (0.5 + 0.5 * sin(t * 90)) * 0.35)
	streams["break"] = make(0.7, func(t): return noise() * exp(-t * 6) * (0.4 + 0.6 * float(int(t * 40) % 3 == 0)))
	streams["craft"] = make(0.4, func(t): return (noise() * 0.5 + sin(t * 1100)) * exp(-fmod(t, 0.13) * 50) * 0.45)
	streams["build"] = make(0.25, func(t): return (noise() * 0.6 + sin(t * 700)) * exp(-fmod(t, 0.12) * 45) * 0.6)
	streams["deny"] = make(0.18, func(t): return signf(sin(t * TAU * 130)) * exp(-t * 12) * 0.2)
	streams["empty"] = make(0.05, func(t): return noise() * exp(-t * 120) * 0.4)
	streams["harpoon"] = make(0.45, func(t): return noise() * exp(-t * 26) * 0.7 + sin(t * TAU * 150 * exp(-t * 5)) * exp(-t * 13) * 0.7 + noise() * exp(-t * 6) * 0.08)
	streams["hurt"] = make(0.3, func(t): return sin(t * 700 * exp(-t * 4)) * exp(-t * 11) * 0.7 + noise() * exp(-t * 30) * 0.4)
	streams["sizzle"] = make(1.6, func(t): return noise() * (0.6 + 0.4 * sin(t * 71)) * minf(1.0, (1.6 - t) * 1.5) * 0.22)
	streams["done"] = make(0.5, func(t): return sin(t * TAU * (780.0 if t < 0.14 else 1040.0)) * exp(-fmod(t, 0.14 if t < 0.14 else 2.0) * 9) * 0.35)
	streams["splash"] = make(0.6, func(t): return noise() * exp(-t * 7) * minf(1.0, t * 30) * 0.35)
	streams["hiss"] = make(0.7, func(t): return noise() * minf(1.0, t * 14) * exp(-t * 3.2) * (0.7 + 0.3 * sin(t * 260)) * 0.3)
	streams["growl"] = make(1.5, func(t): return (signf(sin(t * TAU * (46.0 + 6.0 * sin(t * 5)))) * 0.35 + sin(t * TAU * 70.0) * 0.4 + noise() * 0.2) * (0.6 + 0.4 * sin(t * TAU * 19)) * sin(PI * t / 1.5) * 0.7)
	var low := [0.0]
	streams["bellow"] = make(4.2, func(t):   # tiefes Brüllen des Riesenkraken
		var f := 38.0 + 17.0 * sin(PI * minf(t / 3.0, 1.0)) + 2.5 * sin(t * 23.0)
		low[0] = lerpf(low[0], noise(), 0.16)
		var body := sin(t * TAU * f) * 0.5 + sin(t * TAU * f * 2.02 + sin(t * 31.0) * 1.5) * 0.3 + sin(t * TAU * f * 3.1) * 0.14
		return (body + low[0] * 0.8) * (0.7 + 0.3 * sin(t * TAU * 13.0)) * smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(2.4, 4.2, t)))
	streams["snap"] = make(0.35, func(t): return noise() * exp(-t * 45) + sin(t * TAU * 95) * exp(-t * 16) * 0.8)
	streams["shark"] = make(1.4, func(t): return sin(t * TAU * (82.0 if fmod(t, 0.7) < 0.35 else 87.0)) * exp(-fmod(t, 0.35) * 5) * 0.7)
	streams["step"] = make(0.09, func(t): return noise() * sin(PI * t / 0.09) * 0.07)
	streams["stage"] = make(1.0, func(t): return sin(t * TAU * [392.0, 523.0, 659.0][mini(int(t * 6), 2)]) * exp(-fmod(t, 0.166 if t < 0.33 else 2.0) * 4) * 0.4)
	streams["win"] = make(1.6, func(t): return sin(t * TAU * [392.0, 494.0, 587.0, 784.0][mini(int(t * 5), 3)]) * exp(-fmod(t, 0.2 if t < 0.6 else 2.0) * 3) * 0.4)

var sea: AudioStreamPlayer
var song: AudioStreamPlayer
var fade: Tween

const SONG := "res://ui/musik.mp3"   # nicht im Repository, siehe tools/musik.sh

## Lied im Startbildschirm, blendet beim Wechsel ins Spiel aus
func music(on: bool) -> void:
	if song == null:
		if not on or DisplayServer.get_name() == "headless" or not ResourceLoader.exists(SONG):
			return
		song = AudioStreamPlayer.new()
		song.stream = load(SONG)
		song.stream.loop = true
		song.bus = "Musik"
		add_child(song)
	if fade:
		fade.kill()
	if on:
		song.volume_db = 0.0
		if not song.playing:
			song.play()
	elif song.playing:
		fade = create_tween()
		fade.tween_property(song, "volume_db", -50.0, 2.0)
		fade.tween_callback(song.stop)

const TUNE := "res://ui/spielmusik.ogg"   # nicht im Repository, siehe tools/musik.sh
const TUNE_DB := -16.0   # deutlich leiser als Geräusche, Tiere und Wetter
var tune: AudioStreamPlayer

## Leise Musik im Spiel, eine Schleife ohne Lücke. Bei Gewitter und im Gefecht tritt sie zurück
func accompany(on: bool, loud := false) -> void:
	if tune == null:
		if not on or DisplayServer.get_name() == "headless" or not ResourceLoader.exists(TUNE):
			return
		tune = AudioStreamPlayer.new()
		tune.stream = load(TUNE)
		tune.stream.loop = true
		tune.bus = "Spielmusik"
		tune.volume_db = -50.0
		add_child(tune)
	if on and not tune.playing:
		tune.volume_db = -50.0
		tune.play()
	var want := -60.0 if not on else TUNE_DB - (8.0 if loud else 0.0)
	tune.volume_db = move_toward(tune.volume_db, want, get_process_delta_time() * (25.0 if not on else 12.0 if tune.volume_db < -25.0 else 4.0))
	if not on and tune.volume_db <= -50.0:
		tune.stop()

## Brandung: gefiltertes Rauschen, das in Wellen an- und abschwillt. Läuft als Schleife.
func surf(on: bool) -> void:
	if sea == null:
		if not on or DisplayServer.get_name() == "headless":
			return
		var low := [0.0]
		var length := 8.0
		var s := make(length, func(t):
			low[0] = lerpf(low[0], noise(), 0.07 + 0.09 * pow(sin(PI * t / 4.0), 2.0))
			return low[0] * (0.25 + 0.75 * pow(sin(PI * t / 4.0), 2.0)) * 0.9)
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(length * RATE)
		sea = AudioStreamPlayer.new()
		sea.stream = s
		sea.volume_db = -8.0
		sea.bus = "Ton"
		add_child(sea)
	if on != sea.playing:
		sea.playing = on

func noise() -> float:
	return randf_range(-1, 1)

func make(length: float, f: Callable) -> AudioStreamWAV:
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v: float = f.call(float(i) / RATE)
		v *= minf(1.0, (n - i) / 200.0)
		data.encode_s16(i * 2, int(clampf(v, -1, 1) * 30000))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s

## Von manchen Klängen gibt es mehrere Aufnahmen
func _one_of(n: String) -> AudioStream:
	return streams[n].pick_random() if streams[n] is Array else streams[n]

## Knistern am Lagerfeuer, nur in der Nähe zu hören
func fire() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "Ton"
	p.stream = load("res://sounds/fire.ogg")
	p.stream.loop = true
	p.unit_size = 3.0
	p.max_distance = 18.0
	p.autoplay = true
	return p

func play(n: String, pitch := 0.0) -> void:
	var p := AudioStreamPlayer.new()
	p.bus = "Ton"
	p.stream = _one_of(n)
	p.pitch_scale = 1.0 + randf_range(-pitch, pitch)
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()

var last_effort := -1
var effort_at := 0

## Leises Ächzen, wenn man etwas geerntet oder aufgehoben hat. Nie zweimal dieselbe Aufnahme und nicht pausenlos
func effort() -> void:
	if Time.get_ticks_msec() - effort_at < 1200:
		return
	effort_at = Time.get_ticks_msec()
	last_effort = (last_effort + randi_range(1, FILES.effort - 1)) % int(FILES.effort)
	var p := AudioStreamPlayer.new()
	p.bus = "Ton"
	p.stream = streams.effort[last_effort]
	p.volume_db = -11.0
	p.pitch_scale = randf_range(0.93, 1.02)
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()

func at(n: String, pos: Vector3, parent: Node, db := 0.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.bus = "Ton"
	p.stream = _one_of(n)
	p.unit_size = 45.0 if n in ["cannon", "bellow"] else (22.0 if n == "breaker" else 14.0)
	p.max_distance = 700.0 if n in ["cannon", "bellow"] else (220.0 if n in ["hull", "plunge", "breaker"] else 130.0)
	p.volume_db = db
	p.pitch_scale = randf_range(0.92, 1.08)
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.global_position = pos
	p.play()

## Donner kommt von überall. Leiser, je weiter der Blitz weg war
func thunder(n: String, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.bus = "Ton"
	p.stream = _one_of(n)
	p.volume_db = db
	p.pitch_scale = randf_range(0.88, 1.04)
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()

## Unter Wasser klingt alles dumpf
func muffle(on: bool) -> void:
	var b := AudioServer.get_bus_index("Ton")
	if AudioServer.get_bus_effect_count(b) == 0:
		var f := AudioEffectLowPassFilter.new()
		f.cutoff_hz = 480.0
		AudioServer.add_bus_effect(b, f)
	AudioServer.set_bus_effect_enabled(b, 0, on)

## Abstand zum Wasser in Metern: am Strand laut, im Inselinneren leise
func surf_at(dist: float) -> void:
	if sea:
		sea.volume_db = lerpf(sea.volume_db, lerpf(-6.0, -22.0, clampf(dist / 40.0, 0.0, 1.0)), 0.05)
