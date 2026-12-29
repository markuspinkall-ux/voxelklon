extends "res://tests/bilder.gd"
## Bilder von Riffen, Schwärmen und Schildkröten und die Bildzeit dort.
## xvfb-run godot --path . --resolution 1280x720 --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/riffbilder.gd --view=riff --out=/tmp/riff

func _init() -> void:
	RenderingServer.render_loop_enabled = false   # auch beim Start nichts zeichnen, das spart die meiste Zeit. Braucht --fixed-fps 60

func _look(r: Reef, u: float, v: float, up: float, to_u: float, to_v: float, to_up: float) -> void:
	g.clock = Catalog.DAY * 0.15
	p.frozen = true
	var a := r.spot(u, v)
	var b := r.spot(to_u, to_v)
	p.position = Vector3(g.camp.x, 40.0, g.camp.z)   # aus dem Weg, damit die Fische nicht fliehen
	free_cam(g.terrain.at(a.x, a.y) + Vector3.UP * up, g.terrain.at(b.x, b.y) + Vector3.UP * to_up)

func v_riff() -> void: _look(g.terrain.reefs()[0], -0.95, 0.2, 1.7, 0.3, -0.1, 0.6)
func v_riff2() -> void: _look(g.terrain.reefs()[1], 0.1, -1.1, 1.0, 0.0, 0.4, 0.5)
func v_riff3() -> void: _look(g.terrain.reefs()[2], 0.9, 0.1, 1.6, -0.3, 0.0, 0.6)
func v_oben() -> void:
	hud(false)
	g.clock = Catalog.DAY * 0.15
	var a := g.terrain.reefs()[0].spot(0, -2.6)
	var b := g.terrain.reefs()[0].spot(0, 0.2)
	free_cam(Vector3(a.x, 9.0, a.y), Vector3(b.x, 0.0, b.y))

func _turtles() -> Turtles:
	return g.find_children("*", "Turtles", false, false)[0]

## Eine Schildkröte aus der Nähe, von ihr aus gesehen: x zur Seite, y nach oben, z nach hinten
func _turtle(from: Vector3, uhr: float, i := 0) -> void:
	hud(false)
	g.clock = uhr
	p.frozen = true
	p.position = Vector3(g.camp.x, 40.0, g.camp.z)
	var at := Turtles.track(g.terrain, i, uhr)
	free_cam(Vector3(at.x, 6.0, at.y), Vector3(at.x + 1.0, 0, at.y))
	await frames(5)
	var t: Node3D = _turtles().list[i].node
	RenderingServer.render_loop_enabled = false
	for k in 50:
		await get_tree().process_frame
	_turtles().set_process(false)
	await get_tree().process_frame
	free_cam(t.position + Basis(Vector3.UP, t.rotation.y) * from, t.position)
func v_kroete_seite() -> void: await _turtle(Vector3(1.7, 0.35, -0.7), 110.0)
func v_kroete_oben() -> void: await _turtle(Vector3(0.5, 1.5, -0.8), 111.0)
func v_kroete_vorn() -> void: await _turtle(Vector3(0.55, 0.12, -1.35), 112.0)
func v_kroete_unten() -> void: await _turtle(Vector3(1.0, -0.4, -1.3), 152.0)

## Ein Schwarm aus der Nähe, i: welcher
func _school(i: int, back: float, up: float) -> void:
	hud(false)
	g.clock = Catalog.DAY * 0.15
	p.frozen = true
	p.position = Vector3(g.camp.x, 40.0, g.camp.z)
	var sh: Shoals = g.find_children("*", "Shoals", false, false)[0]
	var s: Shoals.Shoal = sh.shoals[i]
	free_cam(Vector3(s.mid.x, 5, s.mid.z), Vector3(s.mid.x + 1, 0, s.mid.z))
	await frames(5)
	for k in 200:
		await get_tree().process_frame
		cam.position = Vector3(s.mid.x, 5, s.mid.z)
	var a := g.terrain.angle_of(s.mid) + 1.1
	var q := s.mid + Vector3(cos(a), 0, sin(a)) * back
	var mean := Vector3.ZERO
	for f in s.pos:
		mean += f / s.pos.size()
	free_cam(Vector3(q.x, maxf(mean.y + up, g.terrain.height(q.x, q.z) + 0.4), q.z), mean)
	sh.set_process(false)
func v_schule_gelb() -> void: await _school(0, 2.9, 0.0)
func v_schule_blau() -> void: await _school(1, 2.9, 0.0)
func v_schule_halfter() -> void: await _school(2, 2.2, 0.0)
func v_schule_ufer() -> void: await _school(12, 2.8, 0.0)
