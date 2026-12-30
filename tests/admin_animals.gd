extends Node
func _ready()->void:
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[1]
	p.frozen=true
	g.srv_admin_animal("shark")
	assert(p.admin_animal=="","inactive admin cannot transform")
	g.srv_admin_mode(true)
	for kind in AdminAnimals.FORMS:
		assert(Catalog.has_model(kind),"missing model "+kind)
		g.srv_admin_animal(kind)
		assert(p.admin_animal==kind,"form: "+kind)
		assert(g._animal_invulnerable(1))
		if AdminAnimals.sea(kind):
			assert(AdminAnimals.sea_position(g,kind,p.position).is_finite(),"sea form placed in water: "+kind)
		if g.visual:assert(is_instance_valid(p.admin_bird),"visible animal: "+kind)
		await get_tree().physics_frame
	g.srv_admin_animal("shark")
	var sea:=p.position
	var dry:=g.terrain.at(g.terrain.mid.x,g.terrain.mid.y)
	g.srv_state(dry+Vector3.UP*5,0,0,0,0)
	assert(p.net_pos.distance_to(sea)<.2,"shark cannot move onto land")
	g.srv_state(sea+Vector3.UP*10,0,0,0,0)
	assert(p.net_pos.y<0.0,"shark cannot leave water")
	var hp:float=g.stats[1].hp
	g.hurt_player(1,1000,sea)
	g.stats[1].air=0.0
	g.stats[1].hunger=0.0
	g.stats[1].thirst=0.0
	g._players_tick(20.0)
	assert(g.stats[1].hp==hp and g.stats[1].alive,"animal immune even to drowning/starvation")
	g.srv_admin_mode(false)
	assert(p.admin_animal=="" and not g._animal_invulnerable(1))
	g.stats[1].air=100.0
	g.stats[1].hunger=100.0
	g.stats[1].thirst=100.0
	g.hurt_player(1,10.0,sea)
	assert(g.stats[1].hp==hp-10.0,"normal character takes damage again")
	Net.online=true
	g.ranks[1]="moderator"
	g.srv_admin_mode(true)
	g.srv_admin_animal("shark")
	assert(not g.admin_mode and p.admin_animal=="","unauthorized form rejected")
	Net.online=false
	print("ADMIN ANIMALS: all forms, marine-only, invulnerability and human restoration passed")
	get_tree().quit()
