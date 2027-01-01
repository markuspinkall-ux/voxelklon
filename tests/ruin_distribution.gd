extends Node
func _ready():
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):await get_tree().physics_frame
	var failures:=0
	for f in Isles.plan(7):
		var t:=Terrain.new()
		t.form=f
		t.mid=f.mid
		t.generate(f.seed)
		var stock:=Isles.stock(t)
		var n:=stock.filter(func(o):return o[0]=="abandoned_house").size()
		if n!=(0 if f.has("harbor") else 1):
			print("FAIL ",f.name," ",n)
			failures+=1
		t.free()
	print("ruin distribution failures: ",failures)
	get_tree().quit(failures)
