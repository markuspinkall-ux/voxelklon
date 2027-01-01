class_name NavyGuard
extends CharacterBody3D
## Server-authoritative garrison soldier using the original captain model.
const HEALTH := 100.0
const NUMBER := 4
var game: Game
var id := 0
var island := 0
var slot := 0
var hp := HEALTH
var target := 0
var ship_id := 0
var ship_deck := Vector3.ZERO
var admin_home:=Vector3.INF
var alarm := 0.0
var strike := 0.0
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_speed := 0.0
var figure: Node3D
var mats := []
var stride := 0.0
var label: Label3D
var health_meter

static func post(hour: float, slot_: int, phase: int) -> Vector2:
	var route := [Vector2(-9,-1),Vector2(-5,5),Vector2(5,5),Vector2(9,-1)]
	if hour >= 22.0 or hour < 6.0:
		return Vector2(-6,-1.0+slot_*2.0) if slot_<2 else Vector2(6.0,-2.0+(slot_-2)*3.0)
	if hour >= 18.0:
		return Vector2(-6.0+slot_*4.0,7.0)
	if hour < 9.0:
		return Vector2(-6.0+slot_*4.0,0.0)
	return route[(slot_+phase)%route.size()]

func _ready() -> void:
	collision_layer = Catalog.L_CRAB
	collision_mask = Catalog.SOLID
	floor_snap_length = .4
	var c := CollisionShape3D.new()
	var shape_ := CapsuleShape3D.new()
	shape_.radius = .32
	shape_.height = 1.8
	c.shape = shape_
	c.position.y = .9
	add_child(c)
	if game.visual:
		figure = NavyUniform.build(slot%4)
		add_child(figure)
		for mesh in figure.find_children("*","MeshInstance3D",true,false):
			for i in mesh.mesh.get_surface_count():
				var m := mesh.get_surface_override_material(i) as ShaderMaterial
				if m:
					mats.append(m)
		health_meter=preload("res://scripts/creature_meter.gd").new()
		health_meter.setup(2.07,42.0)
		add_child(health_meter)
		label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position.y = 2.25
		label.font_size = 30
		label.outline_size = 7
		label.modulate = Color(.65,.83,1)
		add_child(label)

func sight(p: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(position+Vector3.UP*1.35,p+Vector3.UP*1.2,Catalog.SOLID)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

## Ein Spieler an Land auf der bewachten Insel gilt als Eindringling.
## Schwimmer, die unbeteiligte Schiffsbesatzung und der Friedenshafen nicht.
static func intruder(game: Game, p: Player, t: Terrain) -> bool:
	if not game.stats.has(p.peer) or not game.stats[p.peer].alive or game.aboard(p.peer) or game.boat_of(p.peer) or game.neutral_at(p.net_pos):
		return false
	if t.from_mid(p.net_pos)>100.0 or game.isle_of(p.net_pos)!=t:
		return false
	var y := t.height(p.net_pos.x,p.net_pos.z)
	return y>Terrain.WATER+.1 and absf(p.net_pos.y-y)<3.0

func think(dt: float) -> void:
	if hp <= 0.0:
		return
	if ship_id != 0:
		_think_aboard(dt)
		return
	var t: Terrain = game.isles[island]
	var hour := fmod(game.daytime()*24.0+6.0,24.0)
	var q := post(hour,slot,int(game.clock/18.0))
	var home := Vector3(t.mid.x+q.x,0,t.mid.y+q.y)
	var want := admin_home if admin_home.is_finite() else home
	alarm = maxf(0,alarm-dt)
	strike = maxf(0,strike-dt)
	var nearest := (9.0 if alarm <= 0.0 else 20.0) if admin_home.is_finite() and not t.form.has("navy") else 125.0
	target = 0
	for peer in game.players:
		var p: Player = game.players[peer]
		var d := p.net_pos.distance_to(position)
		if d<nearest and intruder(game,p,t):
			nearest = d
			target = peer
	if target != 0:
		want = game.players[target].net_pos
		alarm = 15.0
		if nearest < 2.4 and strike <= 0.0 and sight(want):
			strike = 1.7
			game.hurt_player(target,12.0,position,"wurde von der Royal Navy besiegt")
	var delta := Vector3(want.x-position.x,0,want.z-position.z)
	var go := delta.normalized() * (2.65 if target != 0 else 1.35) if delta.length() > (1.7 if target != 0 else .45) else Vector3.ZERO
	velocity.x = go.x
	velocity.z = go.z
	velocity.y = maxf(-12.0, velocity.y-dt*15.0) if not is_on_floor() else -.1
	move_and_slide()
	if go.length() > .1:
		rotation.y = lerp_angle(rotation.y,atan2(-go.x,-go.z),minf(1,dt*7))
	net_pos = position
	net_yaw = rotation.y
	net_speed = Vector2(velocity.x,velocity.z).length()

## The solo boarding defender stays on the main deck, relative to the moving hull.
func _think_aboard(dt: float) -> void:
	var s: Thing = game.ships.get(ship_id)
	if s == null or s.data.has("sinking"):
		return
	strike = maxf(0.0,strike-dt)
	var want := ship_deck
	var nearest := 20.0
	target = 0
	for peer in s.data.get("aboard",[]):
		var p: Player = game.players.get(peer)
		if p == null or not p.alive() or absf(p.deck.y-ShipDeck.MAIN)>0.8:
			continue
		var distance := p.deck.distance_to(ship_deck)
		if distance < nearest:
			nearest = distance
			target = peer
			want = Vector3(clampf(p.deck.x,-2.1,2.1),ShipDeck.MAIN,clampf(p.deck.z,-3.0,5.5))
	if target != 0 and nearest<2.1 and strike<=0.0:
		strike = 2.5
		game.hurt_player(target,6.0,position,"wurde beim Entern besiegt")
	var delta := want-ship_deck
	var step := delta.normalized()*minf(delta.length(),dt*1.25) if delta.length()>1.5 else Vector3.ZERO
	var next := ship_deck+step
	if ShipDeck.HATCH.grow(.35).has_point(Vector2(next.x,next.z)):
		next.x = (1.0 if ship_deck.x>=0 else -1.0)*1.1
	ship_deck = next
	position = s.to_global(ship_deck)
	if delta.length()>.1:
		rotation.y = s.rotation.y+atan2(-delta.x,-delta.z)
	net_pos = position
	net_yaw = rotation.y
	net_speed = step.length()/maxf(dt,.001)

func _process(dt: float) -> void:
	if not game.is_server:
		position = position.lerp(net_pos,minf(1,dt*10)) if position.distance_to(net_pos)<5.0 else net_pos
		rotation.y = lerp_angle(rotation.y,net_yaw,minf(1,dt*10))
	if figure:
		stride += dt*net_speed*1.9
		for m in mats:
			m.set_shader_parameter("amount",minf(net_speed*.25,1.0))
			m.set_shader_parameter("step_",stride)
		if health_meter:health_meter.update_hp(hp,float(Battle.SOLO_BOARD_HP if ship_id!=0 and Battle.solo_mode() else HEALTH))
		label.text = ("Verwundete Wache  %d/%d" % [int(hp),int(Battle.SOLO_BOARD_HP if Battle.solo_mode() else HEALTH)]) if ship_id!=0 else ("Royal Navy  %d%%" % int(hp))
