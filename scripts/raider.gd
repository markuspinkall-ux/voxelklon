class_name Raider
extends Node3D
## Feindliches Piratenschiff mit schwarzen Segeln. Der Server steuert es, siehe Battle.

const HITS := 8

var game: Game
var id := 0
var hp := HITS
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_speed := 0.0
var prey: Thing          # Server: wen es jagt
var side := 0.0          # auf welcher Seite es die Beute hält
var wait := 6.0          # bis zur nächsten Salve
var volley := 0
var sinking := 0.0
var model: Node3D
var roll := 0.0
var level := Catalog.SHIP_Y   # Höhe ohne Seegang

func _ready() -> void:
	if not game.visual:
		return
	model = Thing.make_model("ship")
	add_child(model)
	var cloth := ShipLook.apply(model)
	cloth.set_shader_parameter("dye", Color(0.1, 0.09, 0.1))
	ShipLook.trim(cloth, 0.0, 0.0)
	for i in ShipDeck.GUNS.size():
		var gun := Catalog.scene("cannon")
		gun.scale = Vector3.ONE * ShipDeck.GUN_SIZE
		gun.position = ShipDeck.GUNS[i] + Vector3(signf(ShipDeck.GUNS[i].x) * 0.35, 0, 0)
		gun.rotation.y = -signf(ShipDeck.GUNS[i].x) * PI / 2
		model.add_child(gun)

func _process(dt: float) -> void:
	if sinking > 0.0:
		sinking += dt
		level -= dt * minf(sinking * 0.25, 1.1)
		position.y = level + Waves.at(position.x, position.z) * (1.0 - smoothstep(0.0, 4.0, sinking))
		rotation.z = lerpf(rotation.z, 0.5, dt * 0.25)
		rotation.x = lerpf(rotation.x, -0.3, dt * 0.2)
		if sinking > 14.0:
			game.battle._drop(id)
		return
	if not game.is_server:
		net_pos += Vector3(sin(net_yaw), 0, cos(net_yaw)) * net_speed * dt
	if game.visual:
		position.y = level
		position = position.lerp(net_pos, minf(1, dt * 6)) if position.distance_to(net_pos) < 12.0 else net_pos
		rotation.y = lerp_angle(rotation.y, net_yaw, minf(1, dt * 6))
	else:
		position = net_pos
		rotation.y = net_yaw
	level = position.y
	var wave := Waves.pose(position, rotation.y, 7.5, 2.6, 0.85)
	position.y += wave.x
	rotation.x = wave.y
	rotation.z = wave.z
	roll += dt
	if model:
		model.rotation = Vector3(sin(roll * 0.8) * 0.014, 0, sin(roll * 0.6) * 0.03)
