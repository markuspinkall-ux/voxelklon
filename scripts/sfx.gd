extends Node
## Alle Klänge werden beim Start berechnet, es gibt keine Audiodateien.

const RATE := 22050
var streams := {}
var ui: AudioStreamPlayer

func _ready() -> void:
	seed(7)
	ui = AudioStreamPlayer.new()
	ui.max_polyphony = 6
	add_child(ui)
	streams["pistol"] = make(0.28, func(t): return noise() * exp(-t * 26) + sin(t * 900 * exp(-t * 14)) * exp(-t * 20) * 0.7)
	streams["shotgun"] = make(0.55, func(t): return noise() * exp(-t * 11) * 1.1 + sin(t * 420 * exp(-t * 8)) * exp(-t * 10))
	streams["rifle"] = make(0.2, func(t): return noise() * exp(-t * 32) + sin(t * 1300 * exp(-t * 20)) * exp(-t * 28) * 0.6)
	streams["industrial"] = make(0.4, func(t): return noise() * exp(-t * 18) + sin(t * 620 * exp(-t * 10)) * exp(-t * 13) * 0.9)
	streams["cyborg"] = make(0.24, func(t): return noise() * exp(-t * 30) * 0.6 + signf(sin(t * 900 * exp(-t * 8))) * exp(-t * 18) * 0.35)
	streams["scifi"] = make(0.7, func(t): return sin(t * 6500 * exp(-t * 5)) * exp(-t * 6) * 0.55 + sin(t * 380) * exp(-t * 9) * 0.5)
	streams["rocket"] = make(0.9, func(t): return noise() * minf(1.0, t * 12) * exp(-t * 3.5) * 0.55)
	streams["boom"] = make(1.1, func(t): return noise() * exp(-t * 5) + sin(t * 260 * exp(-t * 3)) * exp(-t * 4) * 0.9)
	streams["turret"] = make(0.14, func(t): return noise() * exp(-t * 45) * 0.6 + sin(t * 1900 * exp(-t * 25)) * exp(-t * 40) * 0.5)
	streams["bolt"] = make(0.35, func(t): return sin(t * 5200 * exp(-t * 6)) * exp(-t * 9) * 0.5)
	streams["hit"] = make(0.07, func(t): return sin(t * 7000) * exp(-t * 60) * 0.5)
	streams["swing"] = make(0.18, func(t): return noise() * sin(PI * t / 0.18) * 0.12)
	streams["chop"] = make(0.16, func(t): return noise() * exp(-t * 60) * 0.7 + sin(t * 900) * exp(-t * 35) * 0.5)
	streams["break"] = make(0.7, func(t): return noise() * exp(-t * 6) * (0.4 + 0.6 * float(int(t * 40) % 3 == 0)))
	streams["pickup"] = make(0.16, func(t): return sin(t * TAU * (620.0 if t < 0.06 else 930.0)) * exp(-t * 14) * 0.4)
	streams["build"] = make(0.25, func(t): return (noise() * 0.6 + sin(t * 700)) * exp(-fmod(t, 0.12) * 45) * 0.6)
	streams["deny"] = make(0.18, func(t): return signf(sin(t * TAU * 130)) * exp(-t * 12) * 0.2)
	streams["reload"] = make(0.4, func(t): return noise() * (exp(-t * 70) + (exp(-(t - 0.25) * 70) if t > 0.25 else 0.0)) * 0.5)
	streams["empty"] = make(0.05, func(t): return noise() * exp(-t * 120) * 0.4)
	streams["hurt"] = make(0.3, func(t): return sin(t * 700 * exp(-t * 4)) * exp(-t * 11) * 0.7 + noise() * exp(-t * 30) * 0.4)
	streams["growl"] = make(0.7, func(t): return sin(t * 420 + sin(t * 190) * 4.0) * sin(PI * t / 0.7) * 0.4 + noise() * sin(PI * t / 0.7) * 0.12)
	streams["die"] = make(0.6, func(t): return sin(t * 1500 * exp(-t * 3) + sin(t * 230) * 3.0) * exp(-t * 5) * 0.5)
	streams["alarm"] = make(2.4, func(t): return sin(t * TAU * (330.0 + 130.0 * sin(t * 5.2))) * minf(1.0, (2.4 - t) * 2) * 0.35)
	streams["win"] = make(1.6, func(t): return sin(t * TAU * [392.0, 494.0, 587.0, 784.0][mini(int(t * 5), 3)]) * exp(-fmod(t, 0.2 if t < 0.6 else 2.0) * 3) * 0.4)
	streams["lose"] = make(1.8, func(t): return sin(t * TAU * [294.0, 262.0, 220.0, 175.0][mini(int(t * 3), 3)]) * exp(-fmod(t, 0.333 if t < 1.0 else 2.0) * 2.5) * 0.4)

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

func play(n: String, pitch := 0.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = streams[n]
	p.pitch_scale = 1.0 + randf_range(-pitch, pitch)
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()

func at(n: String, pos: Vector3, parent: Node, db := 0.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[n]
	p.unit_size = 14.0
	p.max_distance = 130.0
	p.volume_db = db
	p.pitch_scale = randf_range(0.92, 1.08)
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.global_position = pos
	p.play()
