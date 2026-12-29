class_name NavyOutpost
## Settlement layouts shared by server and client. Terrain and vegetation stay native.
const FORT := [
	["fort", Vector2(0,-17), PI, 12.0],
	["watchtower", Vector2(23,-9), 0.0, 7.5],
	["barracks", Vector2(-21,-2), PI, 9.0],
	["warehouse", Vector2(-15,17), PI, 8.0],
	["headquarters", Vector2(12,17), PI, 8.0],
	["chapel", Vector2(24,7), PI, 6.0],
]
const PORT := [
	["headquarters", Vector2(0,-16), PI, 8.0],
	["watchtower", Vector2(22,-12), 0.0, 7.5],
	["barracks", Vector2(-21,-8), PI, 9.0],
	["warehouse", Vector2(-17,13), PI, 8.0],
	["warehouse", Vector2(13,15), PI, 8.0],
	["chapel", Vector2(22,4), PI, 6.0],
]

static func layout(t: Terrain) -> Array:
	return FORT if t.form.navy == 0 else PORT

static func reserved(t: Terrain) -> Array:
	var out := []
	for x in range(-32,33,3):
		for z in range(-32,33,3):
			if Vector2(x,z).length() < 33.0:
				out.append(t.at(t.mid.x+x,t.mid.y+z))
	return out

static func loot_spots(t: Terrain) -> Array:
	var out := []
	for e in layout(t):
		var p: Vector2 = t.mid + e[1]
		var at := t.at(p.x,p.y)
		var yaw: float = e[2]
		var offsets := [Vector3(0,.24,1.3)]
		if e[0] == "fort":
			offsets = [Vector3(0,0,2.0)]
		elif e[0] == "watchtower":
			offsets.append(Vector3(0,5.5,0))
		elif e[0] == "headquarters":
			offsets.append(Vector3(0,3.5,1.6))
		for q in offsets:
			out.append(["navy_chest", at + q.rotated(Vector3.UP,yaw), yaw])
	return out

static func build(t: Terrain, visual: bool) -> void:
	var village := Node3D.new()
	village.name = "RoyalNavy"
	t.add_child(village)
	for e in layout(t):
		var p: Vector2 = e[1]
		var b := NavyArchitecture.build(e[0], visual)
		b.position = Vector3(p.x,t.height(t.mid.x+p.x,t.mid.y+p.y),p.y)
		b.rotation.y = e[2]
		village.add_child(b)
	var pier := NavyArchitecture.build("pier", visual)
	var p := t.coast_at(PI*.5,-1.0)
	pier.position = Vector3(p.x-t.mid.x,p.y,p.z-t.mid.y)
	village.add_child(pier)

	# Native captain body with naval tailoring. These are visual garrison previews;
	# interactive NPC behaviour will be added to the server's entity simulation.
	if visual:
		for i in 2:
			var guard := NavyUniform.build(i + 1)
			guard.name = "NavyOfficer%d" % i
			var q := Vector2(-4.0+8.0*i, 1.0)
			guard.position = Vector3(q.x,t.height(t.mid.x+q.x,t.mid.y+q.y),q.y)
			guard.rotation.y = PI if i == 0 else PI*.5
			village.add_child(guard)
