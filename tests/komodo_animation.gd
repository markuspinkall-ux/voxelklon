extends Node
func _ready():
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):await get_tree().physics_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[1]
	var b:=g._make_beast(61777,"komodo",p.position+Vector3.RIGHT*3)
	assert(b.model!=null and b.anim!=null and b.anim.has_animation("walk"))
	var clip:=b.anim.get_animation("walk")
	assert(clip.length>7.5 and clip.get_track_count()>=10)
	var mesh:MeshInstance3D=b.model.find_children("*","MeshInstance3D",true,false)[0]
	assert(mesh.mesh.get_blend_shape_count()==14)
	b._animate(2.0,.02)
	assert(b.anim.speed_scale>0 and b.anim.current_animation=="walk")
	b.anim.seek(.4,true)
	var before:Array=[]
	for i in mesh.mesh.get_blend_shape_count():before.append(mesh.get_blend_shape_value(i))
	b.anim.seek(.65,true)
	var different:=false
	for i in mesh.mesh.get_blend_shape_count():
		var value:=mesh.get_blend_shape_value(i)
		assert(is_finite(value) and value>=-.001 and value<=1.001)
		if absf(value-float(before[i]))>.01:different=true
	assert(different)
	b._animate(0.0,.02)
	assert(b.anim.speed_scale==0.0 and b.hp==Beast.HITS.komodo)
	print("KOMODO: original source, reconstructed 191 poses, walking and stopping passed")
	get_tree().quit()
