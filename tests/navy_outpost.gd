extends Node

func _ready() -> void:
	call_deferred("_test")

func _test() -> void:
	for seed_ in [1,2,3,7,30,123,2026,9999,15421,717171]:
		var plan := Isles.plan(seed_)
		assert(plan.size() == Isles.COUNT + Isles.HOMES + Isles.NAVY)
		for n in range(Isles.COUNT + Isles.HOMES, plan.size()):
			assert(plan[n].nr == n+1 and plan[n].has("navy"))
			for i in n:
				assert(plan[i].mid.distance_to(plan[n].mid) >= Isles.GAP)
	var plan := Isles.plan(123)
	for n in range(Isles.COUNT + Isles.HOMES, plan.size()):
		var t := Terrain.new()
		t.form = plan[n]
		t.mid = t.form.mid
		add_child(t)
		t.generate(t.form.seed)
		assert(t.mine.is_empty())
		var stock := Isles.stock(t)
		var chests := stock.filter(func(e): return e[0] == "navy_chest")
		assert(chests.size() == 8)
		assert(stock.any(func(e): return e[0] == "palm"))
		t.build(false)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var settlement := t.get_node("RoyalNavy")
		assert(settlement.get_child_count() == 7)
		var space := t.get_world_3d().direct_space_state
		for e in NavyOutpost.layout(t):
			var p: Vector2 = t.mid+e[1]
			var y := 3.0
			var door_depth: float = {"fort":8.0,"watchtower":3.1,"headquarters":4.0,"barracks":3.0,"warehouse":4.0,"chapel":5.0}[e[0]]
			var a := Vector3(0,1.1,-door_depth-1.0).rotated(Vector3.UP,e[2])+Vector3(p.x,y,p.y)
			var b := Vector3(0,1.1,-door_depth+1.0).rotated(Vector3.UP,e[2])+Vector3(p.x,y,p.y)
			assert(space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,Catalog.SOLID)).is_empty(),e[0]+" blocked door")
		for c in chests:
			var p: Vector3 = c[1]
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*.1,p-Vector3.UP*.2,Catalog.SOLID))
			assert(not hit.is_empty(), "chest has no floor")
		print(t.form.name, ": ",chests.size()," chests, all entrances open")
		t.queue_free()
		await get_tree().process_frame
	print("Navy outpost checks passed")
	get_tree().quit()
