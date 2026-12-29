class_name Bolt
extends Node3D
## Der Pfeil der Harpune: fliegt am Seil ins Ziel, bleibt kurz stecken und wird zurückgezogen. Nur Anzeige, den Treffer
## zählt der Server.

const STICK := 0.25     # so lange steckt er
const BACK := 1.3       # so lange dauert das Einholen

var by: Player
var from := Vector3.ZERO
var to := Vector3.ZERO
var prey: Node3D        # getroffenes Tier, der Pfeil bleibt an ihm
var t := 0.0
var way := 0.1          # Flugzeit
var rope: MeshInstance3D
static var hemp: StandardMaterial3D

func _ready() -> void:
	way = flight(from, to)
	var full := Catalog.scene("harpoon")
	var m := full.find_child("bolt", true, false)
	m.owner = null
	m.get_parent().remove_child(m)
	m.position = Vector3.ZERO
	add_child(m)
	full.free()
	if hemp == null:
		hemp = StandardMaterial3D.new()
		hemp.albedo_color = Color(0.5, 0.38, 0.24)
		hemp.roughness = 1.0
	rope = MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.006
	c.bottom_radius = 0.006
	c.height = 1.0
	c.radial_segments = 5
	c.rings = 1
	c.material = hemp
	rope.mesh = c
	rope.top_level = true
	rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rope)
	by.bolt = self
	_process(0.0)

static func flight(a: Vector3, b: Vector3) -> float:
	return maxf(0.03, a.distance_to(b) / Catalog.HARPOON_SPEED)

func _process(dt: float) -> void:
	t += dt
	if not is_instance_valid(by) or t > way + STICK + BACK:
		queue_free()
		return
	if is_instance_valid(prey) and t < way + STICK:   # das Tier schwimmt weiter
		to = prey.position
	var muzzle := by.muzzle()
	var at := to
	if t < way:
		at = from.lerp(to, t / way)
	elif t > way + STICK:
		at = to.lerp(muzzle, smoothstep(0.0, 1.0, (t - way - STICK) / BACK))
	var ahead := to - muzzle
	if ahead.length() > 0.05:
		look_at_from_position(at, at + ahead, Vector3.UP if absf(ahead.normalized().y) < 0.99 else Vector3.RIGHT)
	else:
		position = at
	var tail := global_transform * Vector3(0, 0, 0.5)
	var line := muzzle - tail
	rope.visible = line.length() > 0.1
	if rope.visible:
		var up := line.normalized()
		var side := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
		rope.global_transform = Transform3D(Basis(side, line, side.cross(up)), (muzzle + tail) / 2.0)
