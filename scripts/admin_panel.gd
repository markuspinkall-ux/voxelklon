class_name AdminPanel
extends PanelContainer
var hud:Hud
var selected:="palm"
var contents:={}
var selection_label:Label
var chest_rows:Label
var item_box:OptionButton
var quantity:SpinBox
var tabs:TabContainer
var flight_button:Button

func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal=Control.GROW_DIRECTION_BOTH
	grow_vertical=Control.GROW_DIRECTION_BOTH
	custom_minimum_size=Vector2(650,430)
	var v:=VBoxContainer.new()
	v.add_theme_constant_override("separation",10)
	add_child(v)
	v.add_child(Style.label("Administrator · Welt bearbeiten",25,Style.GLOW))
	selection_label=Style.label("",16)
	v.add_child(selection_label)
	flight_button=Style.button("Papagei / Mensch (F3)",func():hud._admin_fly();close())
	v.add_child(flight_button)
	var forms:=HBoxContainer.new()
	var animal:=OptionButton.new()
	animal.add_item("Mensch (normale Form)")
	animal.set_item_metadata(0,"")
	for kind in AdminAnimals.FORMS:
		animal.add_item(AdminAnimals.FORMS[kind][0])
		animal.set_item_metadata(animal.item_count-1,kind)
	animal.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	forms.add_child(animal)
	forms.add_child(Style.button("Verwandeln",func():
		hud.game.srv_admin_animal.rpc_id(1,str(animal.get_selected_metadata()))
		close()))
	v.add_child(forms)
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	v.add_child(tabs)
	_picker("Flora & Fauna",Game.ADMIN_FLORA+Game.ADMIN_ANIMALS,
		["Palme","Bambus","Grasbüschel","Farn","Busch","Wildgras","Papagei (Dekoration)","Krabbe","Schlange","Krokodil","Fisch","Hai","Krake"])
	_picker("Marine",NavyOutpost.PARTS+["navy_soldier","navy_ship"],NavyOutpost.NAMES+["Marine-Soldat","Marine-Kriegsschiff"])
	_picker("Pirates Bar",PiratesHarbor.FURNITURE,PiratesHarbor.FURNITURE_NAMES)
	var chest:=VBoxContainer.new()
	chest.name="Schatztruhen"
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
	chest_rows=Style.label("Leere Schatztruhe",15)
	chest_rows.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	chest.add_child(chest_rows)
	chest.add_child(Style.button("Truhe als Werkzeug auswählen",func():
		selected="admin_chest"
		close()))
	var info:=Style.label("B: normales Baumenü · F5: mit Blick auf Ziel platzieren\nF6: anvisiertes Objekt entfernen · F7: Werkzeug drehen\nF2: Adminmodus beenden · F3: Papagei / Mensch · F4: Werkzeugauswahl\nF8: Papageienpost im Flug · F9: Landen / Abheben\nTierform: linke Maustaste angreifen · Wasser: Leertaste hoch, Strg runter",15)
	v.add_child(info)
	v.add_child(Style.button("Schließen",close))
	visible=false

func _picker(title_:String,ids:Array,names:Array)->void:
	var tab:=VBoxContainer.new()
	tab.name=title_
	tabs.add_child(tab)
	var list:=OptionButton.new()
	for i in ids.size():
		list.add_item(names[i])
		list.set_item_metadata(i,ids[i])
	tab.add_child(list)
	tab.add_child(Style.button("Werkzeug auswählen",func():
		selected=str(list.get_selected_metadata())
		close()))
	var note:=Style.label("Anvisieren und F5 drücken. Vorhandene Objekte lassen sich mit F6 entfernen.",15)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tab.add_child(note)

func _chest_text()->void:
	var rows:=[]
	for k in contents:rows.append("%d × %s"%[contents[k],Catalog.ITEMS[k].name])
	chest_rows.text="Leere Schatztruhe" if rows.is_empty() else ", ".join(rows)

func tool_name()->String:
	if selected in NavyOutpost.PARTS:return NavyOutpost.definition(selected).name
	if selected in PiratesHarbor.FURNITURE:return PiratesHarbor.definition(selected).name
	if Catalog.THINGS.has(selected):return Catalog.THINGS[selected].name
	return {"crab":"Krabbe","snake":"Schlange","crocodile":"Krokodil","fish":"Fisch","shark":"Hai","kraken":"Krake","navy_soldier":"Marine-Soldat","navy_ship":"Marine-Kriegsschiff"}.get(selected,selected)

func open()->void:
	if not hud.game.admin_mode:return
	selection_label.text="Aktuelles Werkzeug: "+tool_name()
	_chest_text()
	visible=true
	hud._mouse()

func close()->void:
	visible=false
	hud._mouse()

func place()->void:
	if not hud.game.admin_mode:return
	var p:=hud._me()
	if p==null or not p.alive():return
	var hit:=p._ray(95.0,Catalog.SOLID)
	var at:Vector3=hit.position if not hit.is_empty() else p.cam.global_position-p.cam.global_basis.z*20.0
	# For marine ships and fish, aim at the sea surface instead of the seabed.
	if selected in ["fish","shark","kraken","navy_ship"]:
		var dir:Vector3=-p.cam.global_basis.z
		if dir.y<-.01:
			var d:float=-p.cam.global_position.y/dir.y
			if d>0.0 and d<90.0:at=p.cam.global_position+dir*d
	hud.game.srv_admin_spawn.rpc_id(1,selected,at,p.rotation.y+p.turn,contents if selected=="admin_chest" else {})

func remove()->void:
	if not hud.game.admin_mode:return
	var p:=hud._me()
	if p==null:return
	var hit:=p._ray(95.0,Catalog.SOLID|Catalog.L_CRAB|Catalog.L_PICKUP)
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
