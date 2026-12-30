extends Node
func _ready()->void:
	for seed_ in range(1,151):
		var plan:=Isles.plan(seed_)
		var harbor:Dictionary=plan.back()
		var tight:float=harbor.mid.length()
		for o in plan:
			if not o.has("harbor"):tight=minf(tight,harbor.mid.distance_to(o.mid))
		assert(tight>=Isles.HARBOR_GAP,"Harbor gap below threshold in seed %d: %f"%[seed_,tight])
	print("HARBOR SPACING: 150 deterministic worlds passed")
	get_tree().quit()
