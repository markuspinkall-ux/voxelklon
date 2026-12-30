class_name NavyOutpost
## Settlement layouts shared by server and client. Terrain and vegetation stay native.
const FORT := [
	["fort", Vector2(0,-17), PI, 12.0],
	["watchtower", Vector2(23,-9), 0.0, 7.5],
	["barracks", Vector2(-21,-2), PI, 9.0],
	["warehouse", Vector2(-15,17), PI, 8.0],
	["headquarters", Vector2(12,17), PI, 8.0],
	["chapel", Vector2(24,7), PI, 6.0],
	["townhouse", Vector2(-23,-19), PI, 6.0],
	["shop", Vector2(17,-23), PI, 6.0],
	["townhouse", Vector2(-24,8), PI, 6.0],
	["shop", Vector2(-12,7), PI, 6.0],
	["townhouse", Vector2(13,-2), PI, 6.0],
	["shop", Vector2(0,24), PI, 6.0],
	["townhouse", Vector2(24,23), PI, 6.0],
]
const PORT := [
	["headquarters", Vector2(0,-16), PI, 8.0],
	["watchtower", Vector2(22,-12), 0.0, 7.5],
	["barracks", Vector2(-21,-8), PI, 9.0],
	["warehouse", Vector2(-17,13), PI, 8.0],
	["warehouse", Vector2(13,15), PI, 8.0],
	["chapel", Vector2(22,4), PI, 6.0],
	["townhouse", Vector2(-23,-22), PI, 6.0],
	["shop", Vector2(14,-23), PI, 6.0],
	["shop", Vector2(-23,3), PI, 6.0],
	["townhouse", Vector2(-12,0), PI, 6.0],
	["shop", Vector2(13,-1), PI, 6.0],
	["townhouse", Vector2(0,24), PI, 6.0],
	["townhouse", Vector2(24,23), PI, 6.0],
]

static func layout(t: Terrain) -> Array:
	return FORT if t.form.navy == 0 else PORT

const REVISION := 2
const CORNERS := [Vector2(-24,-32),Vector2(24,-32),Vector2(32,-24),Vector2(32,24),Vector2(24,32),Vector2(-24,32),Vector2(-32,24),Vector2(-32,-24)]
const SIZES := {"fort":Vector2(20,20),"watchtower":Vector2(10,10),"barracks":Vector2(15,6),"warehouse":Vector2(11,8),"headquarters":Vector2(12,8),"chapel":Vector2(6,10),"townhouse":Vector2(6,6),"shop":Vector2(6,6)}

static func occupied(t: Terrain, p: Vector2, margin: float = 0.0) -> bool:
	for e in layout(t):
		var d: Vector2 = (p-e[1]).abs()
		var s: Vector2 = SIZES[e[0]]*.5 + Vector2.ONE*margin
		if d.x < s.x and d.y < s.y:
			return true
	for i in CORNERS.size():
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,CORNERS[i],CORNERS[(i+1)%CORNERS.size()])) < 2.0+margin:
			return true
	return false

static func gardens(t: Terrain) -> Array:
	var result := []
	for p in [Vector2(-5,-5),Vector2(5,-5),Vector2(-7,12),Vector2(5,11),Vector2(-8,26),Vector2(8,27),Vector2(-28,-28),Vector2(28,-28),Vector2(-27,25),Vector2(28,16)]:
		if not occupied(t,p,1.3):
			result.append(["palm",t.at(t.mid.x+p.x,t.mid.y+p.y),p.angle()])
	return result

static func reserved(t: Terrain) -> Array:
	var out := []
	for x in range(-36,37,3):
		for z in range(-36,37,3):
			if Vector2(x,z).length() < 33.0 or occupied(t,Vector2(x,z),1.0):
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
	var coast := t.coast_at(PI*.5,-1.0)
	pier.position = Vector3(coast.x-t.mid.x,coast.y,coast.z-t.mid.y)
	village.add_child(pier)
	var walls := Node3D.new()
	walls.name = "CityWalls"
	village.add_child(walls)
	for i in CORNERS.size():
		var a: Vector2 = CORNERS[i]
		var b: Vector2 = CORNERS[(i+1)%CORNERS.size()]
		var d := b-a
		var length := d.length()
		var yaw := atan2(-d.y,d.x)
		var count := ceili(length/6.0)
		if i%2 == 0:
			# Four open city gates; their arches do not obstruct players or guards.
			count = 9
		for j in count:
			var p := a+d*(j+.5)/count
			var segment := NavyArchitecture.city_wall(length/count,visual,i%2==0 and j==floori(count/2.0))
			segment.position = Vector3(p.x,t.height(t.mid.x+p.x,t.mid.y+p.y)-.35,p.y)
			segment.rotation.y = yaw
			segment.name = "%s_%d_%d" % [segment.name,i,j]
			walls.add_child(segment)
		var tower := NavyArchitecture.city_corner(visual)
		tower.position = Vector3(a.x,t.height(t.mid.x+a.x,t.mid.y+a.y)-.45,a.y)
		walls.add_child(tower)
	if visual:
		var tiles := []
		for x in range(-30,31,2):
			for z in range(-30,31,2):
				var p := Vector2(x,z)
				if abs(x)+abs(z)>55 or occupied(t,p,1.0):
					continue
				if abs(x)<=2 or abs(z)<=2 or abs(z-10)<=2 or abs(z+10)<=2 or abs(x-10)<=1 or abs(x+10)<=1:
					tiles.append(Vector3(x,t.height(t.mid.x+x,t.mid.y+z),z))
		village.add_child(NavyArchitecture.streets(tiles))
		for e in gardens(t):
			var p:Vector3 = e[1]-Vector3(t.mid.x,0,t.mid.y)
			for i in 4:
				var fern := Catalog.scene("fern")
				fern.scale *= .72
				fern.position = p+Vector3(cos(i*TAU/4)*1.1,0,sin(i*TAU/4)*1.1)
				village.add_child(fern)
		# Existing game assets, clustered outside doors and clear of roadways.
		for e in layout(t):
			if e[0] not in ["warehouse","shop","barracks"]:
				continue
			for i in 2:
				var prop := Catalog.scene("flotsam#barrel" if i==0 else "flotsam#crate")
				var p:Vector2 = e[1]+Vector2(-2.2+i*1.1,float(SIZES[e[0]].y)*.5+.7)
				prop.position = Vector3(p.x,t.height(t.mid.x+p.x,t.mid.y+p.y),p.y)
				village.add_child(prop)

