class_name Player
extends CharacterBody3D
## Eigene Figur in Ich-Sicht oder die Figur eines Mitspielers.

const EYE := 1.62
const REACH := 3.4
const DIG := 4.2     # mit dem Spaten: vom Rand bis auf den Grund eines Lochs
var game: Game
var peer := 1
var local := false
var figure := {}         # Aussehen, siehe Figure
var hp := 100.0          # negativ: tot, Betrag = Sekunden bis zur Rückkehr
var hunger := 100.0
var thirst := 100.0
var air := 100.0
var loading := 0.0   # Rest beim Nachladen
var reel := 0.0      # Rest, bis das Seil der Harpune wieder aufgewickelt ist
var bolt: Bolt       # der Pfeil, solange er unterwegs ist
var gun: Node3D      # Harpune in der Hand eines Mitspielers
var drunk_total:=Catalog.DRUNK
var drunk := 0.0     # so lange ist noch alles verschwommen
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_pitch := 0.0
var flags := 0
var deck := Vector3.ZERO   # Ort an Bord des Einmasters, im Schiff gemessen
var ship_yaw := 0.0
var sel := 0             # gewählter Schnellleisten- oder Ausrüstungsplatz
var shape: CollisionShape3D

# Eigene Figur
var cam: Camera3D
var neck: Node3D         # neigt den Blick mit dem Schiff oder Boot
var hand: Node3D
var held := ""           # Gegenstand, der gerade gezeigt wird
var held_node: Node3D
var hold := []
var raise := 0.0
var fire_t := 0.0
var swing := 0.0
var eating := 0.0
var kick := 0.0
var shake := 0.0
var bob := 0.0
var lift := 0.0          # gleicht Stufen für die Kamera aus
var send_t := 0.0
var pitch := 0.0
var cannon_aim := -1
var cannon_yaw := 0.0
var cannon_pitch := 0.0
var look: Node = null
var near: Thing = null   # Fundstück neben dem Fadenkreuz, siehe _grab
var building := false
var test_build := false
var test_kit := 0
var test_piece := 0
var test_height := 0.0
var scope := 0.0          # wie weit das Fernglas am Auge ist, 0 bis 1
var scope_wish := false
var piece := 0
var turn := 0.0
var ghost: Node3D
var ghost_type := ""
var ghost_fit := PackedVector2Array()
var ghost_mat: StandardMaterial3D
var spot := {}
var lifting := false     # versetzt gerade die Flagge
var hurt := 0.0
var hurt_dir := 0.0
var hitmark := 0.0
var frozen := false
var tavern_seat:Array=[]
var tavern_pose:=false
# Form and locomotion are separate: a perched/walking bird is still a bird.
var admin_parrot:=false
var admin_animal:=""
var animal_attack_t:=0.0
var animal_swing:=0.0
var admin_flying:=false
var admin_bird:Node3D
var admin_bird_anim:AnimationPlayer
var bird_stride:=0.0

func set_admin_form(bird:bool,flying:bool)->void:
	set_animal_form("parrot" if bird else "",flying)

func set_animal_form(kind:String,flying:bool=false)->void:
	if not AdminAnimals.FORMS.has(kind):kind=""
	var bird:=kind=="parrot"
	flying=bird and flying
	if kind==admin_animal and flying==admin_flying:return
	var form_changed:=kind!=admin_animal
	admin_animal=kind
	admin_parrot=bird
	admin_flying=flying
	if local and form_changed:
		velocity=Vector3.ZERO
		if kind!="":
			set_building(false)
			_drop_ghost()
			scope=0.0
	if not game.visual:return
	if form_changed and is_instance_valid(admin_bird):
		admin_bird.queue_free()
		admin_bird=null
		admin_bird_anim=null
	if kind!="" and not is_instance_valid(admin_bird) and Catalog.has_model(kind):
		admin_bird=Catalog.scene(kind)
		# Parrot asset faces +Z; movement looks toward -Z, camera is behind at +Z.
		admin_bird.rotation.y=PI if kind in ["parrot","snake","crocodile","crab","turtle"] else 0.0
		add_child(admin_bird)
		if not bird:_fit_admin_animal()
		admin_bird_anim=admin_bird.find_child("AnimationPlayer",true,false) as AnimationPlayer
		if admin_bird_anim:
			for n in admin_bird_anim.get_animation_list():admin_bird_anim.get_animation(n).loop_mode=Animation.LOOP_LINEAR
	elif kind=="" and is_instance_valid(admin_bird):
		admin_bird.queue_free()
		admin_bird=null
		admin_bird_anim=null
	if model:model.visible=kind==""
	if label:label.position.y=.9 if bird else (maxf(1.0,float(AdminAnimals.FORMS[kind][2])*.38) if kind!="" else 2.5)
	if cam:
		cam.position.z=(3.0 if flying else 1.85) if bird else (maxf(2.0,float(AdminAnimals.FORMS[kind][2])*1.15) if kind!="" else 0.0)
	if admin_bird and bird:
		admin_bird.position.y=.9 if flying else .02
		admin_bird.rotation.x=0.0
		bird_stride=0.0
		if admin_bird_anim:
			for key in (["fly"] if flying else ["iddle01","iddle","idle"]):
				var found:=false
				for n in admin_bird_anim.get_animation_list():
					if key in n.to_lower():
						admin_bird_anim.play(n,.18)
						found=true
						break
				if found:break

func _fit_admin_animal()->void:
	# Normalize the other existing assets to the intended playable length.
	var bounds:=AABB()
	var first:=true
	for mesh in admin_bird.find_children("*","MeshInstance3D",true,false):
		var box:AABB=admin_bird.global_transform.affine_inverse()*mesh.global_transform*mesh.get_aabb()
		bounds=box if first else bounds.merge(box)
		first=false
	if first:return
	var factor:=float(AdminAnimals.FORMS[admin_animal][2])/maxf(.001,maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z)))
	admin_bird.scale=Vector3.ONE*factor
	var center:=bounds.get_center()
	if not AdminAnimals.sea(admin_animal):center.y=bounds.position.y
	admin_bird.position=-(admin_bird.basis*center)

func _animal_visual(dt:float,travel_speed:float)->void:
	if admin_parrot:
		animal_swing=maxf(0.0,animal_swing-dt*3.0)
		_bird_walk_visual(dt,travel_speed)
		if is_instance_valid(admin_bird) and animal_swing>0.0:admin_bird.rotation.x=animal_swing*.2
		elif is_instance_valid(admin_bird) and admin_flying:admin_bird.rotation.x=0.0
		return
	if not is_instance_valid(admin_bird):return
	animal_swing=maxf(0.0,animal_swing-dt*3.0)
	if admin_bird_anim:
		if animal_swing>.0 and admin_bird_anim.current_animation in ["bite","attack"]:return
		var moving:=travel_speed>.2
		if admin_animal=="komodo" and admin_bird_anim.has_animation("walk"):
			if admin_bird_anim.current_animation!="walk":admin_bird_anim.play("walk")
			admin_bird_anim.speed_scale=clampf(travel_speed/1.7,.35,1.8) if moving else 0.0
			return
		var keys:=["swim","move","run","walk","idle"] if AdminAnimals.sea(admin_animal) or position.y<game.water(position)-.4 else (["run","walk","move","idle"] if moving else ["idle","iddle","move"])
		for key in keys:
			for n in admin_bird_anim.get_animation_list():
				if key in n.to_lower():
					if admin_bird_anim.current_animation!=n:admin_bird_anim.play(n,.15)
					admin_bird_anim.speed_scale=clampf(travel_speed/2.0,.3,2.3) if moving else .7
					return
	bird_stride+=dt*(2.0+travel_speed*2.0)
	admin_bird.rotation.z=sin(bird_stride)*.035+animal_swing*.12
	admin_bird.rotation.x=sin(bird_stride)*.035

func animal_strike()->void:
	animal_swing=1.0
	if admin_bird_anim:
		for key in ["bite","attack"]:
			if admin_bird_anim.has_animation(key):
				admin_bird_anim.get_animation(key).loop_mode=Animation.LOOP_NONE
				admin_bird_anim.play(key,.05)
				break

func _bird_walk_visual(dt:float,travel_speed:float)->void:
	if not is_instance_valid(admin_bird) or admin_flying:return
	# Existing parrot has flying/perching clips only. Hop with folded wings
	# as the bird walks; drive the hop from movement for remote clients too.
	var amount:=clampf(travel_speed/2.5,0.0,1.0)
	bird_stride+=dt*travel_speed*5.0
	admin_bird.position.y=lerpf(admin_bird.position.y,.02+absf(sin(bird_stride))*.085*amount,minf(1,dt*15))
	admin_bird.rotation.x=sin(bird_stride)*.11*amount

var wet := false
var bot_wish := Vector3.ZERO   # nur für automatische Tests

# Mitspieler
var model: Node3D
var label: Label3D
var walk_mats: Array = []
var stride := 0.0
var speed := 0.0
var deck_shown := Vector3.ZERO
var last := Vector3.ZERO

func _ready() -> void:
	collision_layer = Catalog.L_PLAYER
	collision_mask = Catalog.SOLID
	floor_max_angle = deg_to_rad(52)
	floor_snap_length = 0.4
	shape = CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.35
	s.height = 1.8
	shape.shape = s
	shape.position.y = 0.9
	add_child(shape)
	process_priority = 1   # nach dem Schiff, auf dem man steht
	net_pos = position
	last = position
	if local:
		_setup_local()
	elif game.visual:
		_setup_remote()

var tint := Color.WHITE

## Wer zu einem anderen Bündnis gehört, trägt dessen Namen in Rot
func set_label(t: String, other := "") -> void:
	tint = Color.WHITE if other == "" else Color(1, 0.62, 0.45)
	if label:
		label.text = t if other in ["", t] else "%s\n%s" % [t, other]

func alive() -> bool:
	return hp > 0.0

# --- Mitspieler anzeigen ----------------------------------------------------------

func _setup_remote() -> void:
	figure = Figure.clean(figure)
	model = Figure.build(figure)
	add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			if mi.get_active_material(i) is ShaderMaterial:   # Hüte schwingen nicht mit
				walk_mats.append(mi.get_active_material(i))
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.5
	label.pixel_size = 0.004
	label.font_size = 48
	label.outline_size = 12
	label.no_depth_test = true
	add_child(label)

func _show_remote(dt: float) -> void:
	var boat := game.boat_of(peer)
	var before := deck_shown
	if game.aboard(peer):
		deck_shown = deck_shown.lerp(deck, minf(1, dt * 12)) if deck_shown.distance_to(deck) < 3.0 else deck
		var ship := game.ship_of(peer)
		position = ship.to_global(deck_shown)
		last = position - (ship.global_basis * (deck_shown - before))   # nur der eigene Gang zählt, nicht die Fahrt
	elif boat:
		position = boat.to_global(Catalog.SEATS[maxi(0, boat.data.find(peer))])
		last = position   # steht still, auch wenn das Boot fährt
	else:
		position = position.lerp(net_pos, minf(1, dt * 12)) if position.distance_to(net_pos) < 5 else net_pos
	rotation.y = lerp_angle(rotation.y, net_yaw, minf(1, dt * 14))
	if model == null:
		return
	if game.poker_seats.has(peer):
		var seat:Array=game.poker_seats[peer]
		position=game.poker.seat_at(seat[0],seat[1])
		rotation.y=game.poker.face(seat[0],seat[1])
		if not tavern_pose:
			Figure.sit(model,true)
			tavern_pose=true
		model.position.y=-.30
		_show_gun(false,false)
		return
	if tavern_pose:
		Figure.sit(model,false)
		tavern_pose=false
	var v := (position - last) / maxf(dt, 0.001)
	last = position
	speed = lerpf(speed, minf(Vector2(v.x, v.z).length(), 9), minf(1, dt * 8))
	stride += dt * speed * 1.9
	_animal_visual(dt,speed)
	for m in walk_mats:
		m.set_shader_parameter("amount", minf(speed * 0.25, 1.0))
		m.set_shader_parameter("step_", stride)
	Figure.move(model, figure, speed if alive() else 0.0)
	var swim := position.y < game.water(position) - 1.0
	model.rotation.x = lerpf(model.rotation.x, 0.0 if alive() and not swim else (-1.2 if alive() else -PI / 2), minf(1, dt * 6))
	model.position.y = absf(sin(stride)) * 0.04 * minf(speed * 0.3, 1.0) + (0.9 if swim else 0.0)
	label.modulate = tint if alive() else Color(1, 0.4, 0.4)
	_show_gun(alive() and admin_animal=="" and flags & 2 != 0, swim)

## Hält ein Mitspieler die Harpune, sieht man sie vor seiner Brust
func _show_gun(on: bool, swim: bool) -> void:
	if on and gun == null:
		gun = Catalog.item_model("harpoon")
		add_child(gun)
	elif not on and gun:
		gun.queue_free()
		gun = null
	if gun:
		gun.position = Vector3(0.24, 1.0, -0.95) if swim else Vector3(0.24, 1.14, -0.3)
		gun.rotation.x = clampf(net_pitch, -1.2, 1.2)
		gun.find_child("bolt", true, false).visible = not is_instance_valid(bolt)

# --- Eigene Figur ------------------------------------------------------------------

func _setup_local() -> void:
	cam = Camera3D.new()
	cam.position.y = EYE
	cam.fov = Cfg.fov
	cam.near = 0.04
	cam.far = 3200
	neck = Node3D.new()
	add_child(neck)
	neck.add_child(cam)
	cam.make_current()
	hand = Node3D.new()
	cam.add_child(hand)
	ghost_mat = StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func item() -> String:
	return game.bag.item_at(sel)

func on_hurt(from: Vector3) -> void:
	if not local:
		return
	hurt = 1.0
	shake = 0.4
	var d := global_basis.inverse() * (from - position)
	hurt_dir = atan2(d.x, -d.z)
	Sfx.play("hurt", 0.1)

func select(i: int) -> void:
	lift_flag(false)
	sel = i if Inv.gear_slot(i) else posmod(i, Inv.BAR)
	set_building(false)

func select_shortcut(i:int) -> void:
	# Number keys are exclusively for equipment; empty/unassigned keys do nothing.
	if i>=0 and i<Inv.GEAR_COUNT and game.bag.item_at(Inv.EQUIP+i)!="":
		select(Inv.EQUIP+i)

func set_building(v: bool) -> void:
	if v and cannon_aim >= 0:
		return
	lift_flag(false)
	building = v
	test_build = false
	test_height = 0.0
	turn = 0.0
	_drop_ghost()

func _drop_ghost() -> void:
	if ghost:
		ghost.queue_free()
		ghost = null
		ghost_type = ""
		ghost_fit = PackedVector2Array()

func _unhandled_input(e: InputEvent) -> void:
	if not local or frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if e is InputEventMouseMotion:
		var k := 0.0022 * Cfg.sensitivity * lerpf(1.0, 0.16, scope)
		if cannon_aim >= 0:
			cannon_yaw = clampf(cannon_yaw-e.relative.x*k,-.4,.4)
			cannon_pitch = clampf(cannon_pitch-e.relative.y*k,-.2,.35)
			return
		rotation.y -= e.relative.x * k
		pitch = clampf(pitch - e.relative.y * k, -1.5, 1.5)
	elif admin_animal!="":
		return
	elif not tavern_seat.is_empty():
		if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode==KEY_E:use()
		return
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: _wheel(-1)
			MOUSE_BUTTON_WHEEL_DOWN: _wheel(1)
			MOUSE_BUTTON_LEFT:
				if ghost_type != "":
					_place()
				elif not doomed.is_empty() and alive():
					swing = 1.0
					game.srv_demolish.rpc_id(1, look.id)
			MOUSE_BUTTON_RIGHT:
				if lifting:
					lift_flag(false)
				elif building:
					turn += PI / 2
				elif alive():
					_eat()
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.physical_keycode
		if building and k == KEY_V and game.is_admin():
			test_build = not test_build
			test_height = 0.0
			turn = 0.0
			_drop_ghost()
			return
		if building and test_build:
			if k == KEY_K:
				test_kit = posmod(test_kit+1,TestBuild.KITS.size())
				test_piece = 0
				return
			if k in [KEY_PAGEUP,KEY_PAGEDOWN]:
				test_height = clampf(test_height + (.25 if k==KEY_PAGEUP else -.25),-3.0,6.0)
				return
			if k==KEY_X:
				if look is Thing and TestBuild.has(look.type):
					game.srv_test_remove.rpc_id(1,look.id)
				return
			if k>=KEY_1 and k<=KEY_9:
				if k-KEY_1<TestBuild.PARTS[test_kit].size():test_piece=k-KEY_1
				return
			if k in [KEY_Z,KEY_H,KEY_P,KEY_0]:return
		if building and k in [KEY_Z,KEY_H]:
			piece=Catalog.BUILD_BAR.find("h_palisade" if k==KEY_Z else "h_palisade_gate")
			return
		if building and k == KEY_P:
			piece = Catalog.BUILD_BAR.find("h_pier")
			return
		if building and k == KEY_0:   # hinter den neun Bauteilen liegt das Abreißen
			piece = Catalog.BUILD_BAR.size()
			return
		if k >= KEY_1 and k <= KEY_9:
			if building:
				piece = k - KEY_1
			else:
				select_shortcut(k - KEY_1)
			return
		# Numpad shortcuts use the same equipment slots, never the hotbar.
		if k >= KEY_KP_1 and k <= KEY_KP_4:
			if not building:
				select_shortcut(k - KEY_KP_1)
			return
		match k:
			KEY_B: set_building(not building)
			KEY_R:
				if lifting:
					turn += PI / 4
				elif alive() and not building and reload():
					pass
				else:
					turn += PI / 2
			KEY_E: use()
			KEY_F:
				if game.aboard(peer) and alive():
					if deck.y > 12.0:
						game.srv_sails.rpc_id(1)
					elif climb < 0.0:
						game.srv_helm.rpc_id(1, game.helmsman() != peer)
			KEY_G:
				if game.aboard(peer) and alive() and game.helmsman() == peer:
					game.battle.srv_broadside.rpc_id(1, (global_basis * Vector3.FORWARD).dot(game.big.global_basis.x) > 0.0)
			KEY_H:
				if Battle.solo_mode() and game.aboard(peer) and alive() and game.helmsman() == peer:
					game.battle.srv_solo_patch.rpc_id(1)
			KEY_X:
				if near_box() > 0 and alive():
					game.srv_box_up.rpc_id(1, near_box(), false, sel)
				elif is_instance_valid(look) and look is Thing and (look.def.kind == "build" or look.type in Game.PLACED or (look.def.kind=="node" and game.can_edit_harbor(peer) and game.neutral_at(look.position))) and alive():
					game.srv_demolish.rpc_id(1, look.id)
			KEY_Q:
				if item() != "" and alive():
					game.srv_inv.rpc_id(1, "dropall" if e.ctrl_pressed else "drop", sel)

## Nimmt die Flagge in die Hand, um sie anderswo aufzustellen, oder lässt sie doch stehen
func lift_flag(on: bool) -> void:
	if on == lifting or (on and (game.my_flag() == null or not alive() or game.aboard(peer) or game.boat_of(peer) != null)):
		return
	if on:
		set_building(false)
		turn = 0.0
	lifting = on
	var f := game.my_flag()
	if f:
		f.visible = not on

## Schaut man auf den Mast der eigenen Flagge?
func at_flag() -> bool:
	var f := game.my_flag()
	if f == null or lifting or not alive() or f.position.distance_to(position) > 5.0:
		return false
	var from := cam.global_position
	var hit := Geometry3D.get_closest_points_between_segments(from, from - cam.global_basis.z * 4.0, f.position, f.position + Vector3.UP * Flag.MAST)
	var h := _ray(4.0, Catalog.SOLID)
	return hit[0].distance_to(hit[1]) < 0.3 and (h.is_empty() or from.distance_to(hit[0]) < from.distance_to(h.position) + 0.3)

func _flag_spot() -> void:
	var f := game.my_flag()
	if f == null or not alive() or game.aboard(peer) or game.boat_of(peer) != null:
		for o in game.flags.values():
			o.visible = true
		lifting = false
		_drop_ghost()
		return
	f.visible = false
	if ghost_type != "flag":
		_drop_ghost()
		ghost = Flag.new()
		ghost.face = f.face
		game.add_child(ghost)
		ghost_type = "flag"
	var from := cam.global_position
	var h := _ray(6.5, Catalog.SOLID)
	var on := 0
	var at := from - cam.global_basis.z * 4.5
	if h.is_empty():
		at = game.at(at.x, at.z)
	else:
		at = h.position
		if h.collider is Thing and h.collider.def.kind == "build" and h.normal.y > 0.4:
			on = h.collider.id
	spot = {"pos": at, "yaw": rotation.y + turn, "on": on, "why": game.check_post(game.crew_of(peer), at, on, position)}
	ghost.position = at
	ghost.rotation.y = spot.yaw
	ghost_mat.albedo_color = Color(1, 0.35, 0.25, 0.35)
	for m in ghost.find_children("*", "MeshInstance3D", true, false):   # wie später, oder rot, wenn es dort nicht geht
		m.material_override = ghost_mat if spot.why != "" else null

func set_tavern_seat(seat:Array)->void:
	if seat==tavern_seat:return
	tavern_seat=seat
	if not local:return
	set_building(false)
	if seat.is_empty():
		pitch=0
		if cam:cam.position.z=0
	else:
		rotation.y=game.poker.face(seat[0],seat[1])
		pitch=-.12
		if cam:cam.position.z=0.12
		velocity=Vector3.ZERO

func use() -> void:
	if not tavern_seat.is_empty():
		game.srv_poker_leave.rpc_id(1)
		return
	if alive() and not admin_flying and not game.admin_mode and not game.aboard(peer) and not game.boat_of(peer):
		if game.tavern_near(position):
			var hud:Hud=get_node("/root/Main").hud
			if is_instance_valid(hud):hud.tavern_panel.open()
			return
		var table:=game.poker.nearby(position)
		if table>=0:
			game.srv_poker_seat.rpc_id(1,table,-1)
			return
	if cannon_aim >= 0:
		_end_cannon()
		return
	if alive() and game.aboard(peer) and item() == "grapple" and deck.y >= ShipDeck.MAIN-.25:
		var r := game.battle.board_target(self)
		if r:
			if r.disabled:
				game.battle.srv_board_navy.rpc_id(1,r.id,sel)
			else:
				game.message.emit("Erst die Marine auf höchstens ein Drittel Rumpfstärke schwächen.",Color(1,.8,.5))
			return
	if lifting:
		return
	if game.aboard(peer) and alive():
		if is_instance_valid(look) and look is Thing and look.def.kind == "pickup":
			game.srv_use.rpc_id(1, look.id, sel)
		elif climb < 0.0:
			_use_deck()
		return
	if is_instance_valid(look) and look is Thing and look.type=="crab_pot" and alive():
		game.srv_use.rpc_id(1,look.id,sel)
		return
	if game.boat_of(peer) and alive() and not (is_instance_valid(look) and look is Thing and look.def.kind == "pickup"):
		game.srv_leave.rpc_id(1)
		return
	if is_instance_valid(near) and alive():
		game.srv_use.rpc_id(1, near.id, sel)
		return
	if at_flag():
		lift_flag(true)
		return
	if is_instance_valid(look) and look is Thing and Crate.container(look.type) and alive():
		opened.emit(look.id)
		return
	if is_instance_valid(look) and look is Thing and look.type == "furnace" and alive():
		smelting.emit()
		return
	if is_instance_valid(look) and look is Thing and alive():
		game.srv_use.rpc_id(1, look.id, sel)
	elif alive() and scoops() >= 0:
		game.srv_scoop.rpc_id(1, sea_ahead(), sel)

func _wheel(d: int) -> void:
	if building:
		turn = wrapf(turn + deg_to_rad(d * 15.0), -PI, PI)
	else:
		select((0 if d>0 else Inv.BAR-1) if Inv.gear_slot(sel) else sel+d)

func _eat() -> void:
	if _fill():
		return
	if item() == "map":
		unrolled.emit()
	elif item() == "ink":
		dyeing.emit()
	elif item() == "earth":
		var h := _ray(DIG, Catalog.SOLID)
		if not h.is_empty() and not h.collider is Thing and game.isle_of(h.position).pits.at(h.position.x - game.isle_of(h.position).mid.x, h.position.z - game.isle_of(h.position).mid.y) > 0.0:
			swing = 1.0
			game.srv_fill.rpc_id(1, h.position, sel)
	if item() != "" and Catalog.ITEMS[item()].get("salt", false):
		game.srv_eat.rpc_id(1, sel)   # ausgießen, nicht trinken
	elif item() != "" and Catalog.ITEMS[item()].has("food") and eating <= 0.0:
		eating = 0.9
		game.srv_eat.rpc_id(1, sel)

func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

func _physics_process(dt: float) -> void:
	if local and game.entry_pending:
		return
	var boat := game.boat_of(peer)
	shape.disabled = not alive() or boat != null or game.aboard(peer) or (admin_flying or AdminAnimals.sea(admin_animal)) or game.poker_seats.has(peer)
	if not local:
		if not game.visual:
			position = net_pos
		return
	if not tavern_seat.is_empty():
		position=game.poker.seat_at(tavern_seat[0],tavern_seat[1])
		velocity=Vector3.ZERO
		return
	var active := alive() and not frozen and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and game.ready_to_play
	var wish := Vector3.ZERO
	if active or bot_wish != Vector3.ZERO:
		wish = Vector3(_key(KEY_D) - _key(KEY_A), 0, _key(KEY_S) - _key(KEY_W))
		wish = global_basis * wish.normalized() + bot_wish
	var on_ship := game.aboard(peer) and alive()
	if cannon_aim >= 0 and (not on_ship or game.helmsman() == peer or game.big == null):
		_end_cannon()
	if admin_flying and alive():
		var vertical:=float(_key(KEY_SPACE)-_key(KEY_CTRL)) if active else 0.0
		var sp:=36.0 if active and _key(KEY_SHIFT)>0 else 13.0
		position=(position+(wish+Vector3.UP*vertical).normalized()*sp*dt).clamp(Vector3(-3300,.4,-3300),Vector3(3300,175,3300))
		velocity=Vector3.ZERO
	elif AdminAnimals.sea(admin_animal) and alive():
		_swim_animal(dt,wish,active)
	elif on_ship:
		if cannon_aim >= 0:
			velocity = Vector3.ZERO
			_stand()
		else:
			_on_deck(dt, wish, active)
	elif boat and alive():
		_in_boat(dt, boat, active)
	elif game.ready_to_play and alive():
		boat_yaw = INF
		row = 0.0
		_move(dt, wish, active)
	send_t -= dt
	if send_t <= 0.0 and game.ready_to_play:
		send_t = 0.05
		game.srv_state.rpc_id(1, deck if on_ship else position, rotation.y, pitch, sel, 1 if on_ship else 0)
		if on_ship and game.helmsman() == peer:
			game.srv_ship.rpc_id(1, game.big.rest(), game.big.rotation.y, way, rudder)
		if boat and boat.data[0] == peer:
			game.srv_boat.rpc_id(1, boat.rest(), boat.rotation.y)
	if cannon_aim < 0:
		_aim_at()
	fire_t -= dt
	_reloading(dt)
	if reel > 0.0:
		reel -= dt
		if reel <= 0.0 and item() == "harpoon":
			Sfx.play("empty")
	drunk = maxf(0.0, drunk - dt) if alive() else 0.0
	animal_attack_t-=dt
	if active and admin_animal!="" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and animal_attack_t<=0.0:
		animal_attack_t=1.0
		game.srv_animal_attack.rpc_id(1)
	if active and not game.admin_mode and admin_animal=="" and ghost_type == "" and not building and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if (cannon_aim < 0 and not item() in ["pistol", "harpoon"]) or not trigger_held:
			attack()
		trigger_held = true
	else:
		trigger_held = false

var trigger_held := false
var row := 0.0           # Fahrt des Boots
var row_yaw := 0.0
var stroke := 0.0
var edge_t := 0.0

var sail := 0.0          # gesetztes Segel, -0,2 bis 1
var way := 0.0           # Fahrt des Schiffs
var rudder := 0.0
var bump_t := 0.0

## An Bord des Einmasters: Wer am Steuer steht, setzt mit W und S das Segel und lenkt mit A und D.
## Alle anderen gehen an Deck umher.
func _on_deck(dt: float, wish: Vector3, active: bool) -> void:
	var s := game.big
	velocity = Vector3.ZERO
	if game.helmsman() != peer:
		steers = false
		_walk_deck(dt, s.global_basis.inverse() * wish, active)
		_stand()
		return
	if not steers:   # mit der Fahrt weiter, die das Schiff schon hat
		steers = true
		way = s.net_speed
		sail = clampf(way / Catalog.SHIP_SPEED, -0.2, 1.0)
		rudder = 0.0
	deck = ShipDeck.HELM
	var up := (_key(KEY_W) - _key(KEY_S)) if active else 0.0
	var steer := (_key(KEY_A) - _key(KEY_D)) if active else 0.0
	if bot_wish != Vector3.ZERO:   # nur für automatische Tests
		up = -bot_wish.z
		steer = -bot_wish.x
	sail = clampf(sail + up * dt * 0.7, -0.2, 1.0)
	if up == 0.0 and absf(sail) < 0.1:
		sail = 0.0
	var top := game.ship_limit(s)
	var want := clampf(sail * Catalog.SHIP_SPEED, -top, top)
	way = move_toward(way, want, dt * (4.0 if top == 0.0 else (1.6 if absf(want) > absf(way) else 2.4)))
	rudder = move_toward(rudder, steer, dt * 1.8)
	# Auch ohne Fahrt dreht das Schiff ein wenig, sonst käme man vom Strand nicht weg
	var yaw := wrapf(s.rotation.y + (0.0 if top == 0.0 else rudder) * lerpf(0.22, 0.42, clampf(absf(way) / 5.0, 0.0, 1.0)) * dt, -PI, PI)
	var to := s.position + Vector3(sin(yaw), 0, cos(yaw)) * way * dt
	bump_t -= dt
	var now := game.ship_room(s.position, s.rotation.y)
	if Vector2(to.x, to.z).length() > Isles.EDGE and Vector2(to.x, to.z).length() > Vector2(s.position.x, s.position.z).length():
		_bump("Hier endet eure Seekarte. Dreht um, hinter euch liegen genug Inseln.")
		to = s.position
	var line := game.zones.hold(s, s.position, to)
	if line != to:   # vor der Seemonster-Zone wird erst gefragt, entlang der Linie geht es langsam weiter
		to = line
		way = minf(way, 2.0)
		sail = minf(sail, 0.2)
	var room := game.ship_room(to, yaw)
	if room < 0.0 and room < now:
		if absf(way) > 0.6:
			_bump("Zu flach für den Einmaster. Mit S fährt er zurück. Von Bord geht es an der Reling.")
		to = s.position
		way = 0.0
		sail = minf(sail, 0.0)
		if game.ship_room(to, yaw) < now:
			yaw = s.rotation.y
	to.y = lerpf(s.level, lerpf(Catalog.SHIP_Y, Catalog.SHIP_LAND, clampf(-game.ship_room(to, yaw) / 0.9, 0.0, 1.0)), minf(1.0, dt * 1.5))
	s.position = Vector3(to.x, s.position.y, to.z)
	s.level = to.y
	s.rotation.y = yaw
	s.net_pos = to
	s.net_yaw = yaw
	s.net_speed = way
	s.net_turn = rudder
	_stand()

signal opened(nr: int)   # eine Kiste: 0 die Vorratskiste, darüber eine Holzkiste an Land, darunter eine unter Deck
var steers := false
var climb := -1.0         # in den Wanten: 0 unten, 1 im Ausguck, sonst -1
var climb_side := 1.0
var walker: CharacterBody3D
var duck := 0.0           # so viel tiefer sind die Augen unter niedrigen Decken

## Läuft in der stillstehenden Kopie des Schiffs, siehe ShipDeck
func _walk_deck(dt: float, wish: Vector3, active: bool) -> void:
	if walker == null:
		replica = ShipDeck.replica()
		game.add_child(replica)
		walker = CharacterBody3D.new()
		walker.collision_layer = 0
		walker.collision_mask = ShipDeck.LAYER
		walker.floor_max_angle = deg_to_rad(54)
		walker.floor_snap_length = 0.35
		var c := CollisionShape3D.new()
		var s := CapsuleShape3D.new()
		s.radius = 0.28
		s.height = 1.4   # unter der Tür der Koje duckt man sich, siehe duck
		c.shape = s
		c.position.y = 0.7
		walker.add_child(c)
		game.add_child(walker)
		walker.position = ShipDeck.AWAY + deck
		return   # die Wände gelten erst ab dem nächsten Schritt
	_box_walls()
	if climb >= 0.0:
		var up := (_key(KEY_W) - _key(KEY_S)) if active else 0.0
		if bot_wish != Vector3.ZERO:
			up = -bot_wish.z
		climb = clampf(climb + up * dt * 0.22, 0.0, 1.0)
		var foot := ShipDeck.FOOT * Vector3(climb_side, 1, 1)
		var top := ShipDeck.NEST * Vector3(climb_side, 1, 1)
		deck = foot.lerp(top, climb) + Vector3(climb_side * sin(climb * PI) * 0.35, 0, 0)
		if (climb == 0.0 and up < 0.0) or climb == 1.0:
			climb = -1.0
		walker.position = ShipDeck.AWAY + deck
		walker.velocity = Vector3.ZERO
		return
	if walker.position.distance_to(ShipDeck.AWAY + deck) > 0.6:   # gerade an Bord gekommen oder vom Steuer weg
		walker.position = ShipDeck.AWAY + deck
		walker.velocity = Vector3.ZERO
	var sp := 5.6 if active and Input.is_physical_key_pressed(KEY_SHIFT) else 3.8
	if deck.y < 2.5 and game.big.data.get("water", 0.0) > 0.3:   # durchs Wasser waten
		sp *= 0.6
	var wash := _washed()
	walker.velocity.x = move_toward(walker.velocity.x, wish.x * sp + wash.x, 40.0 * dt)
	walker.velocity.z = move_toward(walker.velocity.z, wish.z * sp + wash.y, 40.0 * dt)
	if not walker.is_on_floor():
		walker.velocity.y -= 15.0 * dt
	elif active and Input.is_physical_key_pressed(KEY_SPACE):
		walker.velocity.y = 4.6
	walker.move_and_slide()
	deck = walker.position - ShipDeck.AWAY
	var ray := PhysicsRayQueryParameters3D.create(walker.position + Vector3.UP, walker.position + Vector3.UP * (EYE + 0.2), ShipDeck.LAYER)
	var hit := walker.get_world_3d().direct_space_state.intersect_ray(ray)
	duck = lerpf(duck, 0.0 if hit.is_empty() else walker.position.y + EYE + 0.2 - hit.position.y, minf(1.0, dt * 10.0))
	if deck.y < 0.0:
		deck = ShipDeck.BOARD
		walker.position = ShipDeck.AWAY + deck

## Ein Brecher spült einen über das offene Deck, bis die Bordwand hält. Am Steuer, in den Wanten, in der Koje und
## im Laderaum steht man sicher. Tempo im Schiff gemessen: x, z
func _washed() -> Vector2:
	if deck.y < 3.9 or deck.y > 5.3 or deck.z < -4.0:
		return Vector2.ZERO
	var b := Waves.breaker(game.big.id, game.big.position)
	if b.is_empty() or b.since < 0.15 or b.since > 2.0:
		return Vector2.ZERO
	var yaw := game.big.rotation.y
	var way := Vector2(b.dir.x * cos(yaw) - b.dir.y * sin(yaw), b.dir.x * sin(yaw) + b.dir.y * cos(yaw))
	return way * b.tall * lerpf(0.75, 1.9, Waves.storm) * (1.0 - smoothstep(0.7, 2.0, b.since))

## Die Kiste unter Deck, auf die man schaut, sonst 0
func near_box() -> int:
	return Crate.facing(game.big, deck, game.big.global_basis.inverse() * -cam.global_basis.z) if game.aboard(peer) and climb < 0.0 else 0

var replica: StaticBody3D
var boxes_seen := 0

## In der Kopie des Schiffs stehen dieselben Kisten im Weg
func _box_walls() -> void:
	var list: Array = game.big.data.get("boxes", [])
	var key := hash(list.map(func(b): return [b[1], b[2],Crate.kind(b)]))
	if key == boxes_seen:
		return
	boxes_seen = key
	for c in replica.get_children():
		if c.has_meta("box"):
			c.queue_free()
	for b in list:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = Crate.box(b[2],Crate.kind(b))
		c.shape = s
		c.position = b[1] + Vector3.UP * s.size.y / 2.0
		c.set_meta("box", true)
		replica.add_child(c)

## E an Bord: je nachdem, wo man steht
func _use_deck() -> void:
	if game.helmsman() == peer:
		game.srv_helm.rpc_id(1, false)
		return
	if Battle.leak_at(game.big, deck) >= 0:
		game.battle.srv_patch.rpc_id(1)
		return
	if near_box() > 0:
		opened.emit(-near_box())
		return
	match ShipDeck.spot(deck):
		"helm": game.srv_helm.rpc_id(1, true)
		"anchor": game.srv_anchor.rpc_id(1)
		"gun":
			var i := ShipDeck.gun_at(deck)
			if not game.big.data.get("guns",{}).has(i):
				game.battle.srv_gun.rpc_id(1,i,0.0,0.0)
			else:
				cannon_aim = i
				cannon_yaw = 0.0
				cannon_pitch = .06
				trigger_held = true
				set_building(false)
		"bench": game.battle.srv_bench.rpc_id(1)
		"store": opened.emit(0)
		"climb", "nest":
			climb_side = -1.0 if deck.x < 0.0 else 1.0
			climb = 0.001 if deck.y < 12.0 else 0.97
		"rail":
			if absf(game.big.net_speed) > 3.0:
				game.message.emit("Erst langsamer werden: Segel einholen oder Anker werfen.", Color(1, 0.85, 0.6))
			else:
				game.srv_ashore.rpc_id(1)

func _bump(text: String) -> void:
	way = 0.0
	sail = 0.0
	if bump_t <= 0.0:
		bump_t = 5.0
		shake = 0.25
		game.message.emit(text, Color(1, 0.85, 0.6))

func _stand() -> void:
	rotation.y += angle_difference(ship_yaw, game.big.rotation.y)
	ship_yaw = game.big.rotation.y
	position = game.big.to_global(deck)
	_lean(game.big)

## Neigt den Blick mit dem Deck unter den Füßen, sonst richtet er sich wieder auf
func _lean(on: Node3D) -> void:
	if on == null:
		neck.basis = neck.basis.orthonormalized().slerp(Basis.IDENTITY, minf(1.0, get_process_delta_time() * 6.0))
		return
	var tilt := on.global_basis.orthonormalized() * Basis(Vector3.UP, -on.rotation.y)
	var own := Basis(Vector3.UP, rotation.y)
	neck.basis = own.inverse() * tilt * own

## Im Boot: Der erste Platz rudert mit W und S und lenkt mit A und D. Umsehen und stechen gehen weiter.
func _in_boat(dt: float, b: Thing, active: bool) -> void:
	var i: int = b.data.find(peer)
	var before := b.rotation.y
	if i == 0:
		var push := (_key(KEY_W) - _key(KEY_S) * 0.6) if active else 0.0
		var steer := (_key(KEY_A) - _key(KEY_D)) if active else 0.0
		if bot_wish != Vector3.ZERO:   # nur für automatische Tests
			push = -bot_wish.z
			steer = -bot_wish.x
		row = move_toward(row, push * Catalog.BOAT_SPEED, dt * 3.0)
		row_yaw = move_toward(row_yaw, steer * 1.1, dt * 3.0)
		var yaw := wrapf(before + row_yaw * dt, -PI, PI)
		var to := b.position - Vector3(sin(yaw), 0, cos(yaw)) * row * dt
		var isle := game.isle_of(b.position)
		edge_t -= dt
		if isle.from_mid(to) > Catalog.BOAT_LIMIT and isle.from_mid(to) > isle.from_mid(b.position) and not game.boat_free(b.position, game.crew_of(peer)):
			to = b.position
			row = 0.0
			if edge_t <= 0.0 and push != 0.0:
				edge_t = 6.0
				game.message.emit("Weiter hinaus trägt dich das Fischerboot nicht. Dafür brauchst du den Einmaster.", Color(1, 0.85, 0.6))
		var room := game.boat_room(to, yaw)
		if room >= 0.0 or room >= game.boat_room(b.position, before):
			b.position = Vector3(to.x, b.position.y, to.z)
			b.rotation.y = yaw
		else:
			row = 0.0
			row_yaw = 0.0
			if game.zones.inside(to, 5.0) and edge_t <= 0.0:
				edge_t = 6.0
				game.message.emit("In die Seemonster-Zone kommt nur ein Schiff mit Kanonen.", Color(1, 0.85, 0.6))
		stroke += dt * absf(row)
		if stroke > 6.0:
			stroke = 0.0
			game.fx.sound("splash", b.position)
	else:
		row = 0.0
	rotation.y += angle_difference(before if i == 0 else boat_yaw, b.rotation.y) if boat_yaw != INF else 0.0
	boat_yaw = b.rotation.y
	position = b.to_global(Catalog.SEATS[clampi(i, 0, Catalog.SEATS.size() - 1)])
	velocity = Vector3.ZERO

var boat_yaw := INF      # Richtung des Boots beim letzten Mal

var tide := 0.0          # Wasserhöhe beim letzten Schritt

func _swim_animal(dt:float,wish:Vector3,active:bool)->void:
	var vertical:=(_key(KEY_SPACE)-_key(KEY_CTRL)) if active else 0.0
	var sp:=AdminAnimals.speed(admin_animal)*(1.5 if active and _key(KEY_SHIFT)>0 else 1.0)
	var next:Vector3=(position+(wish+Vector3.UP*vertical).normalized()*sp*dt).clamp(Vector3(-3300,-20,-3300),Vector3(3300,0,3300))
	var safe:=AdminAnimals.sea_position(game,admin_animal,next)
	if safe.is_finite():
		velocity=(safe-position)/maxf(dt,.001)
		position=safe
	else:velocity=Vector3.ZERO

func _move(dt: float, wish: Vector3, active: bool) -> void:
	var isle := game.isle_of(position)
	if isle.state != Terrain.AWAKE and isle.from_mid(position) < Terrain.HALF * 1.4:   # der Boden entsteht gerade
		return
	var sprint := Input.is_physical_key_pressed(KEY_SHIFT) and active
	var sp := 7.0 if sprint else 4.6
	if hunger <= 0.0 or thirst <= 0.0:
		sp = 3.4
	if admin_animal!="":sp=AdminAnimals.speed(admin_animal)*(1.55 if sprint else 1.0)
	var before_animal:=position
	var level := game.water(position)
	var rise := clampf((level - tide) / dt, -4.0, 4.0) if absf(level - tide) < 1.0 else 0.0
	tide = level
	var deep := level - position.y
	var swim := deep > 1.15
	if deep > 0.45:
		sp *= 0.6
	if (deep > 0.1) != wet:
		wet = not wet
		if wet:
			game.fx.sound("splash", position)
	var acc := 45.0 if is_on_floor() else 14.0
	velocity.x = move_toward(velocity.x, wish.x * sp, acc * dt)
	velocity.z = move_toward(velocity.z, wish.z * sp, acc * dt)
	var jump := active and Input.is_physical_key_pressed(KEY_SPACE)
	if swim:
		# Mit Strg taucht man ab. Unter Wasser schwimmt man dahin, wohin man schaut, Leertaste führt nach oben.
		var ahead := -wish.dot(global_basis.z)
		var dive := active and Input.is_physical_key_pressed(KEY_CTRL)
		var up := (deep - 1.25) * 3.0   # treibt mit dem Kopf über Wasser
		if jump:
			up = 2.8 if deep > 1.4 else up + 1.2
		elif dive:
			up = -2.8
		elif deep > 1.75 or (ahead > 0.1 and pitch < -0.6):
			up = ahead * sin(pitch) * sp + (0.25 if ahead < 0.1 else 0.0)
		velocity.y = lerpf(velocity.y, up, minf(1.0, dt * 5.0))
		position.y += rise * dt   # die Wellen tragen einen mit
	elif is_on_floor():
		if jump:
			velocity.y = 2.8 if admin_parrot else 5.6
	else:
		velocity.y -= 15.0 * dt
	# Kleine Stufen wie die Kante eines Hausbodens ohne Sprung nehmen. Nur vor einer Wand, denn Schrägen läuft man
	# von selbst hinauf, und der Schritt nach vorn zählt vom Weg ab. Sonst würde man am Hang immer schneller.
	var flat := Vector3(velocity.x, 0, velocity.z)
	var stepped := false
	if is_on_floor() and velocity.y <= 0.0 and flat.length() > 0.5:
		var ahead := flat.normalized() * 0.12
		var hit := KinematicCollision3D.new()
		if test_move(global_transform, ahead, hit) and hit.get_normal().y < cos(floor_max_angle) \
				and not test_move(global_transform, Vector3.UP * 0.45) \
				and not test_move(global_transform.translated(Vector3.UP * 0.45), ahead * 2.0):
			var before := position.y
			position += Vector3.UP * 0.45 + flat * dt
			move_and_collide(Vector3.DOWN * 0.45)
			lift -= position.y - before
			stepped = true
	if not stepped:
		move_and_slide()
	if admin_animal=="snake" and game.height(position.x,position.z)<-.2:
		position=before_animal
		velocity=Vector3.ZERO
	# Weit draussen trägt die Strömung Schwimmer zur Insel zurück, ausser das eigene Schiff ist nah
	var over := isle.from_mid(position) - Terrain.LIMIT
	edge_t -= dt
	if over > 0.0:
		position.y = maxf(position.y, -6.9)   # dort gibt es keinen festen Grund
		if game.big == null or game.big.position.distance_to(position) > 40.0:
			var home := (Vector3(isle.mid.x, 0, isle.mid.y) - position) * Vector3(1, 0, 1)
			position += home.normalized() * minf(over, 6.0) * dt
			if edge_t <= 0.0:
				edge_t = 12.0
				game.message.emit("Die Strömung treibt dich zur Insel zurück.", Color(1, 0.85, 0.6))
	if not isle.pits.is_empty() and isle.pits.at(position.x - isle.mid.x, position.z - isle.mid.y) > 0.0 and position.y < isle.height(position.x, position.z) - 0.4:
		position.y = isle.height(position.x, position.z) + 0.02   # nie unter den Grund eines Lochs rutschen
	if position.y < -30.0:
		position = game.spawn_point(peer)

func _ray(length: float, mask: int, areas := false) -> Dictionary:
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * length, mask)
	q.collide_with_areas = areas
	q.exclude = [get_rid()]
	var b := game.boat_of(peer)
	if b:
		q.exclude = [get_rid(), b.get_rid()]
	elif game.aboard(peer):
		q.exclude = [get_rid(), game.big.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

## Das Abrisswerkzeug ist der letzte Platz im Baumenü
func tearing() -> bool:
	return building and not test_build and piece == Catalog.BUILD_BAR.size()

var doomed := []          # Nummern der Teile, die beim Abreissen fallen
signal smelting
signal unrolled   # Schatzkarte ansehen
signal dyeing     # mit Tinte die Flagge gestalten
var doomed_for := 0
var doom_mat: StandardMaterial3D

## Färbt alles rot, was beim Klick fällt
func _mark_doomed() -> void:
	var t: Thing = look if tearing() and look is Thing and (look.def.kind == "build" or look.type in Game.PLACED) else null
	if t and (game.neutral_at(t.position) or game.navy_at(t.position)) and not game.can_edit_harbor(peer):t=null
	if t and t.def.kind == "build":
		t = Building.target(game, t) if not game.foreign(t) else null
	var key := hash([t.id, game.things.size()]) if t else 0
	if key == doomed_for:
		return
	doomed_for = key
	_paint(null)
	doomed = [] if t == null else (Building.fall(game, t.id)[0] if t.def.kind == "build" else [t.id])
	if doom_mat == null:
		doom_mat = StandardMaterial3D.new()
		doom_mat.albedo_color = Color(1, 0.15, 0.08, 0.5)
		doom_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		doom_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint(doom_mat)

func _paint(m: Material) -> void:
	for id in doomed:
		var t: Thing = game.things.get(id)
		if t and t.model:
			for mi in t.model.find_children("*", "MeshInstance3D", true, false):
				mi.material_overlay = m
			if m == null and t.worn > 0.0:
				Thing.wear(t.model, t.worn)

## Das Meer in Reichweite: die angeschaute Stelle, sonst da, wo man selbst im Wasser steht. INF: keins
func sea_ahead() -> Vector3:
	var from := cam.global_position
	var level := game.water(position)
	var ahead := -cam.global_basis.z
	if ahead.y < -0.05 and from.y > level:
		var way := (from.y - level) / -ahead.y
		var to := from + ahead * way
		if way < 6.0 and game.height(to.x, to.z) < Terrain.WATER and _ray(way, Catalog.SOLID).is_empty():
			return to
	return Vector3(position.x, level, position.z) if level - position.y > 0.1 else Vector3.INF

## Platz des Eimers oder Krugs, den E hier im Meer füllt, sonst -1. Steckt er im Rucksack, muss man aufs Wasser schauen,
## sonst stünde der Hinweis beim Schwimmen ständig im Bild.
func scoops() -> int:
	if game.aboard(peer) or is_instance_valid(look):
		return -1
	var i := game.bag.empty_vessel(sel)
	return i if i >= 0 and sea_ahead().is_finite() and (i == sel or pitch < -0.2) else -1

## Füllt den Eimer in der Hand per Mausklick. false: hier gibt es kein Wasser
func _fill() -> bool:
	if not item() in Inv.VESSELS:
		return false
	if is_instance_valid(look) and look is Thing and look.type == "spring":
		game.srv_use.rpc_id(1, look.id, sel)
		return true
	if scoops() < 0:
		return false
	game.srv_scoop.rpc_id(1, sea_ahead(), sel)
	return true

func reach() -> float:
	if tearing():
		return 6.0
	return Catalog.ITEMS[item()].get("reach", REACH) if item() != "" else REACH

## Das nächste Fundstück neben dem Fadenkreuz, damit man nicht genau treffen muss und auch Verdecktes bekommt.
## Nur wenn das Angeschaute selbst nichts mit E anfängt, und nicht durch Wände.
func _grab() -> Thing:
	if building or not (look == null or look is Thing and (look.def.kind in ["node", "deco"] or look.type == "mine")):
		return null
	var ball := CapsuleShape3D.new()
	ball.radius = 0.45
	ball.height = REACH + 0.9
	var ahead := -cam.global_basis.z
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(cam.global_basis * Basis(Vector3.RIGHT, PI / 2), cam.global_position + ahead * REACH / 2)
	q.collision_mask = Catalog.L_PICKUP
	var space := get_world_3d().direct_space_state
	var best: Thing = null
	var off := 9.0
	for h in space.intersect_shape(q, 32):
		var t := h.collider as Thing
		if t == null or t.def.kind != "pickup":
			continue
		var way := t.position + Vector3.UP * 0.15 - cam.global_position
		var d := (way - ahead * clampf(way.dot(ahead), 0.0, REACH)).length()
		if d < off and space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + way * 0.97, Catalog.L_STRUCT)).is_empty():
			best = t
			off = d
	return best

func _aim_at() -> void:
	look = null
	if alive():
		var h := _ray(reach(), Catalog.SOLID | Catalog.L_PICKUP | Catalog.L_CRAB)
		if not h.is_empty():
			var n:Node=h.collider
			while n and not (n is Thing or n is Crab or n is Fish or n is NavyGuard):
				n=n.get_parent()
			if n:look=n
	near = _grab() if alive() and not game.aboard(peer) and not game.boat_of(peer) else null
	_mark_doomed()
	_update_ghost()

func _end_cannon() -> void:
	cannon_aim = -1
	cam.position = Vector3(0,EYE,0)
	cam.rotation = Vector3(pitch,0,0)

func attack() -> void:
	if cannon_aim >= 0:
		if alive() and game.aboard(peer) and fire_t <= 0.0:
			fire_t = .25
			game.battle.srv_gun.rpc_id(1,cannon_aim,cannon_yaw,cannon_pitch)
		return
	if fire_t > 0.0 or not alive():
		return
	var it := item()
	if it == "pistol":
		_shoot()
		return
	if it == "harpoon":
		_spear()
		return
	fire_t = 0.55
	swing = 1.0
	Sfx.play("swing", 0.1)
	if _fill():
		return
	if near_box() > 0:
		game.srv_box_up.rpc_id(1, near_box(), true, sel)
		return
	if it == "shovel" and not (look is Crab or look is Fish or look is NavyGuard):
		var h := _ray(DIG, Catalog.SOLID)
		if not h.is_empty() and not h.collider is Thing:
			game.srv_dig.rpc_id(1, h.position, sel)
			return
	if is_instance_valid(look):
		if look is Crab or look is Fish or look is NavyGuard:
			hitmark = 1.0
			game.srv_stab.rpc_id(1, look.id, sel)
		elif look.def.kind in ["node", "build"] or look.type in Game.PLACED + Game.FLOTSAM:
			game.srv_hit.rpc_id(1, look.id, sel)
		elif look.def.kind == "pickup":
			use()

## Nachladen, wenn eine Patrone da ist. Wer die Pistole wegsteckt, bricht ab
func reload() -> bool:
	if item() != "pistol" or game.loaded or game.bag.count("cartridge") < 1:
		return false
	if loading <= 0.0:
		loading = Catalog.RELOAD
		Sfx.play("empty")
	return true

func _reloading(dt: float) -> void:
	if loading <= 0.0:
		return
	if item() != "pistol" or not alive():
		loading = 0.0
		return
	loading -= dt
	if loading <= 0.0:
		Sfx.play("empty")
		game.srv_load.rpc_id(1, sel)

func _shoot() -> void:
	fire_t = 0.6
	if not game.loaded:
		if not reload():
			Sfx.play("empty")
			game.message.emit("Leer. Eine Patrone braucht eine Bleikugel aus dem Schmelzofen, Papier und Schwarzpulver.", Color(1, 0.8, 0.5))
		return
	game.loaded = false
	kick = 1.6
	pitch = minf(pitch + 0.05, 1.5)
	var from := cam.global_position
	var to := from - cam.global_basis.z * 80.0
	var h := _ray(80.0, Catalog.SOLID | Catalog.L_CRAB)
	var cid := 0
	if not h.is_empty():
		to = h.position
		if h.collider is Crab or h.collider is Fish or h.collider is NavyGuard:
			cid = h.collider.id
			hitmark = 1.0
	var muzzle := held_node.to_global(Vector3(0, 0.11, -0.24)) if held_node else from
	game.fx.flash(muzzle)
	game.fx.smoke(muzzle)
	game.srv_shot.rpc_id(1, sel, from, to, cid)

## Die Harpune schießt auch unter Wasser. Danach holt sie den Pfeil von selbst wieder ein
func _spear() -> void:
	if reel > 0.0:
		return
	fire_t = 0.3
	reel = Catalog.HARPOON_LOAD
	kick = 1.0
	var from := cam.global_position
	var to := from - cam.global_basis.z * Catalog.HARPOON_RANGE
	var h := _ray(Catalog.HARPOON_RANGE, Catalog.SOLID | Catalog.L_CRAB)
	var cid := 0
	if not h.is_empty():
		to = h.position
		if h.collider is Crab or h.collider is Fish:
			cid = h.collider.id
			hitmark = 1.0
	game.srv_harpoon.rpc_id(1, sel, from, to, cid)

## Wo der Pfeil die Harpune verlässt
func muzzle() -> Vector3:
	var g := held_node if local else gun
	if is_instance_valid(g) and (held == "harpoon" or not local):
		return g.to_global(Vector3(0, 0, -0.66))
	return global_position + Vector3.UP * 1.2

# --- Bauen ----------------------------------------------------------------------

## Was beim Klick gebaut wird: Bauteil, Lehm, Lagerfeuer oder Schiff
func plan() -> String:
	if not alive() or not game.ready_to_play or game.admin_mode:
		return ""
	if building and test_build:
		return TestBuild.part(test_kit,test_piece) if game.is_admin() and not game.aboard(peer) and game.boat_of(peer)==null else ""
	if game.aboard(peer):
		return item() if Crate.can_place_on_deck(item(),deck) and climb < 0.0 and game.helmsman() != peer else ""
	if building:
		return "" if tearing() else Catalog.BUILD_BAR[piece]
	if item() == "clay" and game.boat_of(peer) == null:
		return "h_clay"
	if Catalog.PLACE.has(item()):
		return Catalog.PLACE[item()]
	if item() == "blueprint" and game.ship() == null:
		return "ship"
	return ""

func find_spot(type: String) -> Dictionary:
	if type == "ship":
		return game.ship_spot(position)
	if game.aboard(peer):   # unter Deck
		var way_ := game.big.global_basis.inverse() * -cam.global_basis.z
		var in_ship := deck + Vector3(way_.x, 0, way_.z).normalized() * 1.25
		if Crate.cabin(deck) and type in [Crate.BRINE,Crate.STOVE]:
			in_ship=Crate.cabin_spot(in_ship,type)
		else:
			in_ship.y = ShipDeck.HOLD
		var side := 0.0 if type==Crate.STOVE else snappedf(atan2(-way_.x, -way_.z) + turn, PI / 2)
		return {"pos": game.big.to_global(in_ship), "yaw": game.big.rotation.y + side, "parent": 0, "deck": in_ship, "side": side, "why": "Zu weit weg." if in_ship.distance_to(deck)>3.0 else Crate.room(game.big, in_ship, side,type)}
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var h := _ray(6.5, Catalog.SOLID)
	var p: Vector3 = h.position if not h.is_empty() else from + dir * 4.5
	if TestBuild.has(type):
		if h.is_empty():p = game.at(p.x,p.z)
		return {"pos":p+Vector3.UP*test_height,"yaw":wrapf(rotation.y+turn,-PI,PI),"parent":0}
	if type=="crab_pot":
		# Aim at the bottom, or project a surface point onto the seabed.
		if h.is_empty():
			var far:=clampf((Terrain.WATER-from.y)/dir.y,.6,4.5) if dir.y<-.02 else 3.0
			p=from+dir*far
		return {"pos":game.at(p.x,p.z),"yaw":rotation.y+turn,"parent":0}
	if type == "boat":   # dort, wo der Blick das Wasser trifft
		var far := clampf((Terrain.WATER - from.y) / dir.y, 1.0, 5.0) if dir.y < -0.02 else 5.0
		var at := from + dir * far
		return {"pos": Vector3(at.x, Catalog.BOAT_Y, at.z), "yaw": rotation.y + turn, "parent": 0}
	if type == "hammock":
		return Building.hang(game, h.position if not h.is_empty() else from + dir * 2.5, rotation.y)
	if type in Game.PLACED:
		if type=="spike_trap" or h.is_empty() or h.normal.y < 0.6:
			p = game.at(p.x, p.z)
		return {"pos": p, "yaw": rotation.y + turn, "parent": 0}
	if h.is_empty() and type == "h_floor":
		p = game.at(p.x, p.z)
	return _build_spot(type, from, dir, p, from.distance_to(h.position) if not h.is_empty() else 7.0)

var _aimed := 0           # Blick und Bauteile beim letzten Mal: Das Einpassen kostet Zeit und muss nicht doppelt laufen
var _aimed_at := 0
var _aimed_for := ""
var _aim_was := {}

func _build_spot(type: String, from: Vector3, dir: Vector3, p: Vector3, seen: float) -> Dictionary:
	var key := hash([type, from.snappedf(0.01), dir.snappedf(0.002), turn, game.things.size(), game.next_id, look.get_instance_id() if is_instance_valid(look) else 0])
	var tick := Engine.get_physics_frames()
	if key != _aimed and (tick - _aimed_at >= 3 or type != _aimed_for):   # 20-mal je Sekunde genügt
		_aimed = key
		_aimed_at = tick
		_aimed_for = type
		var yaw := wrapf(rotation.y + turn, -PI, PI)
		if type in Catalog.STONES:
			_aim_was = Building.stone(game, from, dir, look, type == "h_stone_low", yaw)
		elif type == "h_clay":
			_aim_was = Building.clay(game, from, dir, look, yaw, seen)
		else:
			_aim_was = Building.aim(game, type, from, dir, p, yaw, seen)
	return _aim_was.duplicate()

func _update_ghost() -> void:
	if lifting:
		_flag_spot()
		return
	var type := plan()
	var at := {} if type == "" else find_spot(type)
	if at.is_empty():   # auch: Lehm in der Hand, aber keine Wand im Blick
		_drop_ghost()
		return
	type = at.get("type", type)
	var line: PackedVector2Array = at.get("fit", PackedVector2Array())
	if type != ghost_type or line != ghost_fit:
		_drop_ghost()
		ghost = ShipVariant.create(game.crews.get(game.crew_of(peer),{}).get("ship_variant_plan",ShipVariant.START)) if type=="ship" else (Thing.make_model(type) if line.is_empty() else Fit.model(type, line))
		for m in ghost.find_children("*", "MeshInstance3D", true, false):
			m.material_override = ghost_mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		game.add_child(ghost)
		ghost_type = type
		ghost_fit = line
	spot = at
	if TestBuild.has(type):
		spot["why"]=game.test_build_why(type,spot.pos,spot.yaw,position,peer)
		ghost.position=spot.pos
		ghost.rotation.y=spot.yaw
		ghost_mat.albedo_color=Color(0.45,1,.6,.4) if spot.why=="" else Color(1,.35,.25,.35)
		return
	var build: bool = Catalog.THINGS[type].kind == "build"
	if not spot.has("deck") and (type != "hammock" or spot.why == "") and spot.get("why", "") == "":
		spot["why"] = game.check_place(type, spot.pos, spot.yaw, spot.parent, position, 0, line, peer)
	if build:
		spot["cost"] = Fit.cost(type, line)
		if spot.why == "" and not game.bag.has_all(spot.cost):
			spot.why = "Dir fehlt %s." % Catalog.stuff(type)
	ghost.position = spot.pos
	ghost.rotation.y = spot.yaw
	if type == "hammock":
		ghost.scale.x = spot.data.len / 3.0 if spot.has("data") else 1.0
	ghost.visible = type != "ship" or spot.why == ""
	ghost_mat.albedo_color = Color(0.45, 1, 0.6, 0.4) if spot.why == "" else Color(1, 0.35, 0.25, 0.35)
	if type == "ship":
		ghost_mat.albedo_color.a = 0.22

func _place() -> void:
	if spot.is_empty() or not alive():
		return
	if spot.why != "":
		Sfx.play("deny")
		game.message.emit(spot.why, Color(1, 0.8, 0.55))
		return
	swing = 1.0
	if TestBuild.has(ghost_type):
		game.srv_test_build.rpc_id(1,ghost_type,spot.pos,spot.yaw)
		return
	if lifting:
		game.srv_post.rpc_id(1, spot.pos, spot.yaw, spot.on)
		lift_flag(false)
		return
	if spot.has("deck"):
		game.srv_box_down.rpc_id(1, spot.deck, spot.side, sel)
		return
	if spot.has("seed"):
		game.srv_place.rpc_id(1, ghost_type, spot.pos, spot.yaw, spot.parent, sel, spot.seed)
	else:
		game.srv_place.rpc_id(1, ghost_type, spot.pos, spot.yaw, spot.parent, sel)

# --- Gegenstand in der Hand ----------------------------------------------------------

func _show_held(dt: float) -> void:
	var want := item() if alive() and not game.admin_mode and not building and not (game.helmsman() == peer and game.aboard(peer)) else ""
	if want != held:
		held = want
		raise = 1.0
		if held_node:
			held_node.queue_free()
			held_node = null
		if held != "":
			var d: Dictionary = Catalog.ITEMS[held]
			hold = d.get("hold", Catalog.HOLD)
			held_node = Node3D.new()
			var m := Catalog.item_model(held)
			held_node.add_child(m)
			held_node.scale = Vector3.ONE * hold[2]
			for mi in m.find_children("*", "GeometryInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hand.add_child(held_node)
	raise = move_toward(raise, 0.0, dt * 5.0)
	if held_node == null:
		return
	if held == "harpoon":
		held_node.find_child("bolt", true, false).visible = not is_instance_valid(bolt)
	# Lage aus dem Bildausschnitt berechnen: So bleibt der Griff bei jedem Sichtfeld und Seitenverhältnis am Rand
	var o: Vector3 = hold[0]
	var size := get_viewport().get_visible_rect().size
	var h := tan(deg_to_rad(cam.fov / 2.0)) * o.z
	var w := minf(h * size.x / maxf(size.y, 1.0), h * 1.9)
	var r: Vector3 = hold[1]
	var s := sin(swing * PI)
	var pos := Vector3(o.x * w, -o.y * h, -o.z)
	if held == "spear":
		pos += Vector3(-0.05, 0.03, -0.55) * s
	elif held in ["saber","crystal_sword"]:   # Hieb von rechts oben nach links unten
		r += Vector3(-34.0, -14.0, 0.0) * s
		pos += Vector3(-0.1, 0.03, -0.1) * s
	elif held == "pick":
		r.x -= s * 62.0
		pos += Vector3(-0.04, 0.05, -0.08) * s
	else:
		pos += Vector3(-0.03, 0.02, -0.1) * s
	if eating > 0.0:
		var k := sin(clampf(eating / 0.9, 0.0, 1.0) * PI)
		pos = pos.lerp(Vector3(0.02, -0.42 * h, -o.z), k)
		pos.y += sin(eating * 28.0) * 0.012 * k
	if loading > 0.0:   # Lauf nach oben, die Kugel wird hineingestoßen
		var l := smoothstep(0.0, 0.5, loading) * smoothstep(0.0, 0.5, Catalog.RELOAD - loading)
		r += Vector3(48.0, 14.0, 0) * l
		pos += Vector3(-0.05, 0.03 + absf(sin(loading * 5.0)) * 0.015, 0) * l
	if held == "harpoon" and reel > 0.0:   # beim Aufwickeln ruckelt sie
		pos.y += sin(reel * 22.0) * 0.0025
		r.z += 5.0 * smoothstep(0.0, 0.4, reel) * smoothstep(0.0, 0.5, Catalog.HARPOON_LOAD - reel)
	if scope > 0.0:   # ans Auge heben
		pos = pos.lerp(Vector3(0.0, -0.02, -0.3), smoothstep(0.0, 0.6, scope))
		r = r.lerp(Vector3.ZERO, smoothstep(0.0, 0.6, scope))
	held_node.position = pos + Vector3(0, -raise * 0.35, 0)
	held_node.rotation_degrees = r

func _process(dt: float) -> void:
	if not local:
		if game.visual:
			_show_remote(dt)
		return
	if not tavern_seat.is_empty():
		cam.position.y=1.22
		cam.rotation=Vector3(pitch,0,0)
		hand.visible=false
		return
	var boat := game.boat_of(peer)
	if alive() and game.aboard(peer):   # das Schiff bewegt sich in jedem Bild
		_stand()
	elif alive() and boat:
		position = boat.to_global(Catalog.SEATS[maxi(0, boat.data.find(peer))])
		_lean(boat)
	else:
		_lean(null)
	var v := Vector2(velocity.x, velocity.z).length()
	_animal_visual(dt,v)
	if is_on_floor() and admin_animal=="":
		var before := int(bob / PI)
		bob += dt * v * 1.6
		if int(bob / PI) != before and v > 1.0:
			Sfx.play("step", 0.15)
	shake = maxf(0, shake - dt)
	kick = lerpf(kick, 0, minf(1, dt * 10))
	hurt = maxf(0, hurt - dt * 1.2)
	hitmark = maxf(0, hitmark - dt * 6)
	swing = maxf(0, swing - dt * 2.8)
	eating = maxf(0, eating - dt)
	lift = lerpf(lift, 0.0, minf(1.0, dt * 12.0))
	var down := 0.0 if alive() else 1.0
	var spy := alive() and admin_animal=="" and not building and item() == "spyglass" and raise <= 0.0 \
		and (scope_wish or (not frozen and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)))
	scope = move_toward(scope, 1.0 if spy else 0.0, dt * 5.0)
	hand.visible = scope < 0.6 and admin_animal=="" and tavern_seat.is_empty()
	cam.fov = lerpf(Cfg.fov, 11.0, smoothstep(0.4, 1.0, scope))
	cam.rotation = Vector3(pitch + sin(shake * 60) * shake * 0.04, 0, lerpf(cam.rotation.z, down * 1.2, minf(1, dt * 5)))
	cam.position.y = lerpf(cam.position.y - _lift_was, (.80 if admin_parrot and not admin_flying else (0.0 if AdminAnimals.sea(admin_animal) else (.7 if admin_animal!="" and not admin_flying else EYE))) - down * 1.3 - (duck if game.aboard(peer) else 0.0), minf(1, dt * 6)) + lift
	_lift_was = lift
	hand.position = Vector3(cos(bob) * 0.006, -absf(sin(bob)) * 0.01, kick * 0.05)
	hand.rotation.x = kick * 0.12
	_show_held(dt)
	if cannon_aim >= 0 and game.big != null and alive():
		var ship := game.big
		var dir: Vector3 = ship.global_basis * Battle.heading(cannon_aim,cannon_yaw,cannon_pitch)
		cam.global_position = ship.to_global(Battle.muzzle(cannon_aim)-Battle.heading(cannon_aim,0,0)*.20)
		cam.look_at(cam.global_position+dir,ship.global_basis.y)
		cam.fov = 58.0
		hand.visible = false

var _lift_was := 0.0
