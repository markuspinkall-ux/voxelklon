class_name AdminPanel
extends PanelContainer
var hud:Hud
var slots:Array[String]=["palm","bamboo","box","admin_chest","h_palisade","h_palisade_gate","navy_watchtower","navy_ship",""]
var active_slot:=0
var selected:="palm"
var contents:={}
var selection_label:Label
var chest_rows:Label
var item_box:OptionButton
var quantity:SpinBox
var tabs:TabContainer
var title_label:Label
var search:LineEdit
var hotbar:PanelContainer
var hot_cells:Array[CreativeSlot]=[]
var menu_cells:Array[CreativeSlot]=[]
var tiles:Array[CreativeSlot]=[]
var build_only:=false
var textures:Dictionary={}
var pending:Array[String]=[]
var making:=false
var ghost:Node3D
var ghost_id:=""
var ghost_mat:StandardMaterial3D
var pose:Dictionary={}
var aim_time:=0.0
var was_active:=false

func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal=Control.GROW_DIRECTION_BOTH
	grow_vertical=Control.GROW_DIRECTION_BOTH
	custom_minimum_size=Vector2(1000,595)
	var v:=VBoxContainer.new()
	v.add_theme_constant_override("separation",8)
	add_child(v)
	var header:=HBoxContainer.new()
	v.add_child(header)
	title_label=Style.label("Admin-Inventar",27,Style.GLOW)
	title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	header.add_child(Style.button("Inventar",func():open(false)))
	header.add_child(Style.button("Bauteile",func():open(true)))
	header.add_child(Style.button("Schließen",close))
	search=LineEdit.new()
	search.placeholder_text="Assets suchen …"
	search.text_changed.connect(func(_s):_rebuild())
	v.add_child(search)
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	v.add_child(tabs)
	selection_label=Style.label("",16,Style.GLOW)
	v.add_child(selection_label)
	var bar:=HBoxContainer.new()
	bar.alignment=BoxContainer.ALIGNMENT_CENTER
	v.add_child(bar)
	for i in slots.size():
		var tile:=CreativeSlot.new()
		tile.configure(self,slots[i],i)
		bar.add_child(tile)
		menu_cells.append(tile)
	v.add_child(Style.label("Ziehe ein Asset auf die Schnellleiste · Klick übernimmt den aktiven Platz · Rechtsklick leert den Platz",14,Style.MUTED))
	hotbar=PanelContainer.new()
	hotbar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar.grow_horizontal=Control.GROW_DIRECTION_BOTH
	hotbar.grow_vertical=Control.GROW_DIRECTION_BEGIN
	hotbar.offset_bottom=-14
	hotbar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var hv:=VBoxContainer.new()
	hotbar.add_child(hv)
	var hint:=Style.label("KREATIV  ·  Mausrad / 1–9  ·  LMT setzen  ·  R drehen  ·  F6 entfernen",15,Style.GLOW)
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(hint)
	var hr:=HBoxContainer.new()
	hr.alignment=BoxContainer.ALIGNMENT_CENTER
	hv.add_child(hr)
	for i in slots.size():
		var tile:=CreativeSlot.new()
		tile.configure(self,slots[i],i)
		hr.add_child(tile)
		hot_cells.append(tile)
	hud.root.add_child.call_deferred(hotbar)
	hide()
	hotbar.hide()
	ghost_mat=StandardMaterial3D.new()
	ghost_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.albedo_color=Color(.44,.9,.57,.4)

func valid_asset(id:String)->bool:
	for a in CreativeCatalog.groups(false).values():
		if id in a:return true
	return false

func icon_for(id:String)->Texture2D:
	if id=="":return null
	if textures.has(id):return textures[id]
	var tex:=CreativeCatalog.existing_icon(id)
	if tex:
		textures[id]=tex
		return tex
	if not id in pending and DisplayServer.get_name()!="headless":
		pending.append(id)
	return null

func _refresh()->void:
	selected=slots[active_slot]
	if selection_label:selection_label.text="Aktiv: %d · %s"%[active_slot+1,tool_name() if selected!="" else "Leer"]
	for c in menu_cells+hot_cells+tiles:
		if is_instance_valid(c):c.refresh()

func assign(i:int,id:String)->void:
	if i<0 or i>=slots.size() or (id!="" and not valid_asset(id)):return
	slots[i]=id
	_refresh()

func select_slot(i:int)->void:
	active_slot=posmod(i,slots.size())
	_refresh()

func _rebuild()->void:
	var old_tab:=tabs.current_tab
	for n in tabs.get_children():
		tabs.remove_child(n)
		n.queue_free()
	tiles.clear()
	var categories:=CreativeCatalog.groups(build_only)
	for category in categories:
		var sc:=ScrollContainer.new()
		sc.name=category
		sc.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(sc)
		var grid:=GridContainer.new()
		grid.columns=8
		grid.add_theme_constant_override("h_separation",7)
		grid.add_theme_constant_override("v_separation",7)
		grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		sc.add_child(grid)
		for id in categories[category]:
			if not search.text.is_empty() and not (CreativeCatalog.label(id)+" "+id).to_lower().contains(search.text.to_lower()):continue
			var tile:=CreativeSlot.new()
			tile.configure(self,id)
			grid.add_child(tile)
			tiles.append(tile)
	if not build_only:
		_chest_tab()
		_forms_tab()
	tabs.current_tab=clampi(old_tab,0,tabs.get_tab_count()-1)
	_refresh()

func _chest_tab()->void:
	var chest:=VBoxContainer.new()
	chest.name="Truheninhalt"
	tabs.add_child(chest)
	item_box=OptionButton.new()
	var keys:=Catalog.ITEMS.keys()
	keys.sort_custom(func(a,b):return Catalog.ITEMS[a].name<Catalog.ITEMS[b].name)
	for k in keys:
		item_box.add_item(Catalog.ITEMS[k].name)
		item_box.set_item_metadata(item_box.item_count-1,k)
	chest.add_child(item_box)
	quantity=SpinBox.new()
	quantity.min_value=1
	quantity.max_value=999
	quantity.value=10
	chest.add_child(quantity)
	chest.add_child(Style.button("Inhalt hinzufügen / Menge ändern",func():
		if contents.size()<24 or contents.has(item_box.get_selected_metadata()):
			contents[item_box.get_selected_metadata()]=int(quantity.value)
		_chest_text()))
	chest.add_child(Style.button("Ausgewählten Inhalt entfernen",func():
		contents.erase(item_box.get_selected_metadata())
		_chest_text()))
	chest_rows=Style.label("",15)
	chest_rows.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	chest.add_child(chest_rows)
	chest.add_child(Style.button("Schatztruhe auf aktiven Platz legen",func():assign(active_slot,"admin_chest")))
	_chest_text()

func _forms_tab()->void:
	var v:=VBoxContainer.new()
	v.name="Tierform"
	tabs.add_child(v)
	var animal:=OptionButton.new()
	animal.add_item("Mensch")
	animal.set_item_metadata(0,"")
	for kind in AdminAnimals.FORMS:
		animal.add_item(AdminAnimals.FORMS[kind][0])
		animal.set_item_metadata(animal.item_count-1,kind)
	v.add_child(animal)
	v.add_child(Style.button("Verwandeln",func():
		hud.game.srv_admin_animal.rpc_id(1,str(animal.get_selected_metadata()))
		close()))
	v.add_child(Style.button("Papagei / Mensch (F3)",func():hud._admin_fly();close()))

func _chest_text()->void:
	var rows:=[]
	for k in contents:rows.append("%d × %s"%[contents[k],Catalog.ITEMS[k].name])
	chest_rows.text="Leere Schatztruhe" if rows.is_empty() else ", ".join(rows)

func tool_name()->String:
	return CreativeCatalog.label(selected)

func open(build:=false)->void:
	if not hud.game.can_edit_harbor():return
	build_only=build
	title_label.text="Admin-Baumenü" if build else "Admin-Inventar"
	search.text=""
	_rebuild()
	tabs.current_tab=0
	show()
	hud._mouse()

func close()->void:
	hide()
	hud._mouse()

func _asset_bounds(m:Node3D)->AABB:
	var b:=AABB()
	var first:=true
	for n in m.find_children("*","MeshInstance3D",true,false):
		if not n.mesh:continue
		var bb:AABB=n.global_transform*n.get_aabb()
		if bb.size.length()<.0001:continue
		b=bb if first else b.merge(bb)
		first=false
	return b

# Render authentic model thumbnails in the client, only for assets without
# existing icons; at most one isolated thumbnail viewport at any time.
func _thumbnail(id:String)->void:
	making=true
	var vp:=SubViewport.new()
	vp.size=Vector2i(128,128)
	vp.transparent_bg=true
	vp.own_world_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	vp.msaa_3d=Viewport.MSAA_2X
	add_child(vp)
	var m:=CreativeCatalog.model(id)
	vp.add_child(m)
	var b:=_asset_bounds(m)
	var center:=b.get_center()
	var extent:=maxf(.1,maxf(b.size.x,maxf(b.size.y,b.size.z)))
	var world:=WorldEnvironment.new()
	world.environment=Environment.new()
	world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color=Color("#efdfc2")
	world.environment.ambient_light_energy=.75
	vp.add_child(world)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-42,-40,0)
	sun.light_energy=.9
	vp.add_child(sun)
	var cam:=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=extent*1.65
	cam.near=maxf(.01,extent*.005)
	cam.far=maxf(100,extent*8)
	vp.add_child(cam)
	cam.position=center+Vector3(.68,.57,1.0)*extent*2.7
	cam.look_at(center)
	cam.make_current()
	for i in 2:await RenderingServer.frame_post_draw
	var img:=vp.get_texture().get_image()
	if img and not img.is_empty():textures[id]=ImageTexture.create_from_image(img)
	vp.queue_free()
	making=false
	_refresh()

func _process(dt:float)->void:
	if not is_instance_valid(hud) or not is_instance_valid(hud.game):return
	var p:=hud._me()
	var active:bool=hud.game.can_edit_harbor() and p!=null and p.alive()
	if active and not was_active:
		p.set_building(false)
		hud.open_bag(false)
		# Normal equipment/inventory is untouched. Creative slots live only here.
	was_active=active
	hotbar.visible=active and not visible and not hud.pause.visible and not hud.help.visible and not hud.bag.visible and not hud.map.visible and not hud.crews.visible and not hud.flag.visible and not hud.tavern_panel.visible and not hud.poker_panel.visible and (hud.chat_panel==null or not hud.chat_panel.visible)
	if (visible or hotbar.visible) and not pending.is_empty() and not making:
		_thumbnail(pending.pop_front())
	if not active or visible or not hotbar.visible or Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED or selected=="" or p.admin_animal!="":
		_clear_ghost()
		return
	aim_time-=dt
	if aim_time>0:return
	aim_time=.08
	pose=placement()
	if pose.is_empty():
		_clear_ghost()
		return
	var kind:String=pose.get("type",selected)
	if kind!=ghost_id:
		_clear_ghost()
		ghost=CreativeCatalog.model(kind)
		for body in ghost.find_children("*","CollisionObject3D",true,false):
			body.collision_layer=0
			body.collision_mask=0
		for n in ghost.find_children("*","MeshInstance3D",true,false):
			n.material_override=ghost_mat
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hud.game.add_child(ghost)
		ghost_id=kind
	ghost.position=pose.pos
	ghost.rotation.y=pose.yaw
	ghost_mat.albedo_color=Color(.44,.9,.57,.32) if pose.get("why","")=="" else Color(1,.32,.2,.32)

func _clear_ghost()->void:
	if is_instance_valid(ghost):ghost.queue_free()
	ghost=null
	ghost_id=""

func placement()->Dictionary:
	var p:=hud._me()
	if p==null or selected=="":return {}
	var g:=hud.game
	if selected in Catalog.BUILD_BAR or selected in Catalog.CLAYS:
		if g.aboard(p.peer):return {}
		var at:=p.find_spot(selected)
		if at.is_empty():return {}
		var k:String=at.get("type",selected)
		if at.get("why","")=="":
			at.why=g.check_place(k,at.pos,at.yaw,at.parent,p.position,g.crew_of(p.peer),at.get("fit",PackedVector2Array()),p.peer)
		return at
	var hit:=p._ray(95.0,Catalog.SOLID)
	var at:Vector3=hit.position if not hit.is_empty() else p.cam.global_position-p.cam.global_basis.z*20.0
	if selected in ["fish","tuna","shark","kraken","navy_ship","boat"]:
		var dir:Vector3=-p.cam.global_basis.z
		if dir.y<-.01:
			var d:float=-p.cam.global_position.y/dir.y
			if d>0.0 and d<90.0:at=p.cam.global_position+dir*d
	if selected in CreativeCatalog.NATURE+CreativeCatalog.OBJECTS and selected!="boat":at.y=g.height(at.x,at.z)
	var yaw:float=p.rotation.y+p.turn
	var why:=""
	if selected in NavyOutpost.PARTS:
		at.y=g.height(at.x,at.z)
		why=g.navy_place_why(selected,at,yaw,p.position,p.peer)
	return {"pos":at,"yaw":yaw,"parent":0,"why":why}

func place()->void:
	if not hud.game.can_edit_harbor() or selected=="":return
	var p:=hud._me()
	if p==null or not p.alive():return
	var at:=placement()
	if at.is_empty():return
	if at.get("why","")!="":
		hud.game.message.emit(at.why,Color(1,.8,.55))
		return
	if selected in Catalog.BUILD_BAR or selected in Catalog.CLAYS:
		hud.game.srv_admin_build.rpc_id(1,at.get("type",selected),at.pos,at.yaw,at.parent,at.get("seed",Vector3.INF))
	else:
		hud.game.srv_admin_spawn.rpc_id(1,selected,at.pos,at.yaw,contents if selected=="admin_chest" else {})

func remove()->void:
	if not hud.game.admin_mode:return
	var p:=hud._me()
	if p==null:return
	var hit:=p._ray(95.0,Catalog.SOLID|Catalog.L_CRAB|Catalog.L_PICKUP|Catalog.L_ADMIN_PICK,true)
	var from:=p.cam.global_position
	var dir:Vector3=-p.cam.global_basis.z
	var best:Raider=null
	var distance:float=from.distance_to(hit.position) if not hit.is_empty() else 95.0
	for r in hud.game.battle.raiders.values():
		var delta:Vector3=r.position+Vector3.UP*2.5-from
		var along:=delta.dot(dir)
		if along>0 and along<distance and (delta-dir*along).length()<6.0:
			best=r
			distance=along
	if best:
		hud.game.srv_admin_remove.rpc_id(1,"ship",best.id)
		return
	if hit.is_empty():return
	var n:Node=hit.collider
	while n and not (n is Thing or n is Crab or n is Fish or n is NavyGuard or n is Raider):
		n=n.get_parent()
	if n is Thing:hud.game.srv_admin_remove.rpc_id(1,"thing",n.id)
	elif n is NavyGuard:hud.game.srv_admin_remove.rpc_id(1,"soldier",n.id)
	elif n is Raider:hud.game.srv_admin_remove.rpc_id(1,"ship",n.id)
	elif n is Crab or n is Fish:hud.game.srv_admin_remove.rpc_id(1,"animal",n.id)
