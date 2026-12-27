extends Node
## Testhilfe: spielt eine Kamerafahrt ab und speichert Bilder.
## godot --path . -- --solo --bot=res://tests/bilder.gd --out=/tmp/bilder --view=overview
var g: Game

func _ready() -> void:
	await get_tree().create_timer(0.3).timeout
	g = get_node("/root/Main").game
	var out: String = Net.args.get("out", "/tmp/bilder")
	DirAccess.make_dir_recursive_absolute(out)
	var p: Player = g.players[1]
	p.frozen = true
	# Zeichnen nur kurz vor jedem Bild, das spart hier ohne Grafikkarte viel Zeit. Braucht --fixed-fps 60
	# und muss weg, falls das Spiel einmal GPU-Partikel bekommt.
	RenderingServer.render_loop_enabled = false
	for v in Net.args.get("view", "aussen,innen,luft,bau,kampf").split(","):
		await call("v_" + v, p)
		RenderingServer.render_loop_enabled = true
		for i in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, v])
		RenderingServer.render_loop_enabled = false
		print("Bild ", v)
	get_tree().quit()

func stand(p: Player, at: Vector3, to: Vector3) -> void:
	p.position = at
	p.velocity = Vector3.ZERO
	var d := to - (at + Vector3.UP * Player.EYE)
	p.rotation.y = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())

func door_dir() -> Vector3:
	var d: Vector2 = Catalog.BASES[g.base][0]
	return Vector3(d.x, 0, d.y).normalized().rotated(Vector3.UP, g.base_yaw)

func v_aussen(p: Player) -> void:
	var at := door_dir().rotated(Vector3.UP, 0.5) * 22
	stand(p, g.terrain.at(at.x, at.z) + Vector3.UP * 0.1, Vector3(0, 2.5, 0))

func v_innen(p: Player) -> void:
	var at := -door_dir() * 3.0
	stand(p, at + Vector3.UP * 0.1, door_dir() * 8 + Vector3.UP * 1.2)

func v_luft(p: Player) -> void:
	g.env.we.environment.fog_enabled = false
	p.set_physics_process(false)
	p.hand.visible = false
	stand(p, Vector3(10, 95, 88), Vector3(0, 0, 4))
	p.cam.make_current()

## Hintergrund des Startmenüs, ohne Anzeige
func v_titel(p: Player) -> void:
	get_node("/root/Main").hud.visible = false
	p.hand.visible = false
	g._set_phase(Game.BUILD, 100)
	g.set_process(false)
	g.env.night = 0.74
	g.env._apply(0.74)
	var d := door_dir()
	var s := d.cross(Vector3.UP)
	var at := d * 25 + s * 9
	stand(p, g.terrain.at(at.x, at.z) + Vector3.UP * 0.4, s * 9 + Vector3.UP * 4)
	g.fx.ufos([g.terrain.at((d * -45).x + 12, (d * -45).z)])

func v_bau(p: Player) -> void:
	p.set_physics_process(true)
	p.hand.visible = true
	g.env.we.environment.fog_enabled = true
	for k in g.stash:
		g._give(k, 50)
	var d := door_dir()
	var s := d.cross(Vector3.UP)
	var yaw := atan2(d.x, d.z)
	var row := 0
	for t in ["stone_wall", "slit_wall", "gate", "wood_wall", "wall_b"]:
		var at := d * 17 + s * (row * 3.3 - 7.0)
		g._spawn(t, g.terrain.at(at.x, at.z), yaw)
		row += 1
	var q := d * 21 + s * -5
	g._spawn("turret", g.terrain.at(q.x, q.z), yaw)
	q = d * 21 + s * 3
	g._spawn("spikes", g.terrain.at(q.x, q.z), yaw)
	q = d * 14.5
	g._spawn("ramp", g.terrain.at(q.x, q.z), yaw + PI)
	var at := d * 28 + s * -2
	stand(p, g.terrain.at(at.x, at.z) + Vector3.UP * 0.1, d * 17 + Vector3.UP * 1.2)
	p.set_building(true)

## Mitspieler von vorn, mit Waffe
func v_mitspieler(p: Player) -> void:
	var d := door_dir()
	g.stats[7] = {"hp": 100.0, "alive": true, "respawn": 0.0, "last_hit": 0, "hurt_t": 0.0}
	g.roster[7] = {"name": "Anna", "kills": 3, "ready": true}
	var o := Player.new()
	o.game = g
	o.peer = 7
	o.position = g.terrain.at((d * 17).x, (d * 17).z)
	g.players[7] = o
	g.add_child(o)
	o.set_label("Anna")
	o.weapon_index = 2
	o.net_yaw = atan2(-d.x, -d.z) + 0.5
	var at := d * 20.5
	stand(p, g.terrain.at(at.x, at.z) + Vector3.UP * 0.1, o.position + Vector3.UP * 1.1)
	for i in 30:
		o.net_pos = o.position + d.cross(Vector3.UP) * 0.3
		await get_tree().physics_frame

func v_kampf(p: Player) -> void:
	p.set_building(false)
	p.hand.visible = true
	for t in ["p_rifle", "p_ammo"]:
		p.on_got(t)
	var d := door_dir()
	var s := d.cross(Vector3.UP)
	g.wave = 3
	g._start_wave()
	g.queue = []
	g.env.night = 1.0
	g.env._apply(1.0)
	stand(p, g.terrain.at((d * 13).x, (d * 13).z) + Vector3.UP * 0.1, d * 30 + Vector3.UP * 1.0)
	p.lamp.visible = true
	var k := 0
	for t in ["runner", "brute", "shooter", "runner", "runner"]:
		var at := d * (22 + (k * 7) % 5) + s * (k * 2.2 - 4.5)
		g._spawn_alien(t, g.terrain.at(at.x, at.z) + Vector3.UP * 0.2)
		k += 1
	await get_tree().create_timer(0.5).timeout

## Alle Autowracks, der Raketenturm und die gefundenen Waffen vor der Basis
func v_funde(p: Player) -> void:
	p.hand.visible = true
	var d := door_dir()
	var s := d.cross(Vector3.UP)
	var k := 0
	for t in ["car_a", "car_b", "car_c", "car_d", "car_e", "car_f"]:
		var at := d * (24 + k % 2 * 5) + s * (k * 3.4 - 9.0)
		g._spawn(t, g.terrain.at(at.x, at.z), k * 0.9)
		k += 1
	k = 0
	for t in ["p_industrial", "p_cyborg", "p_scifi", "p_missile_turret"]:
		var at := d * 34.5 + s * (k * 1.1 - 2.5)
		g._spawn(t, g.terrain.at(at.x, at.z), 1.0)
		k += 1
	var q := d * 31 + s * 4
	g._spawn("missile_turret", g.terrain.at(q.x, q.z), atan2(-d.x, -d.z))
	p.on_got("p_scifi")
	var at := d * 38
	stand(p, g.terrain.at(at.x, at.z) + Vector3.UP * 0.1, d * 26 + Vector3.UP * 0.6)

## Jede neue Waffe in der Hand
func v_waffe5(p: Player) -> void: _held(p, "p_industrial")
func v_waffe6(p: Player) -> void: _held(p, "p_cyborg")
func v_waffe7(p: Player) -> void: _held(p, "p_scifi")
func _held(p: Player, t: String) -> void:
	p.set_building(false)
	p.hand.visible = true
	p.on_got(t)
	var d := door_dir()
	stand(p, g.terrain.at((d * 22).x, (d * 22).z) + Vector3.UP * 0.1, d * 60 + Vector3.UP)
