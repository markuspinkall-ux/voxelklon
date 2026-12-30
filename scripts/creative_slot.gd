class_name CreativeSlot
extends PanelContainer
var asset:=""
var index:=-1
var panel:AdminPanel
var pic:=TextureRect.new()
var caption:Label
var key:Label
var pressed_at:=Vector2.ZERO

func configure(p:AdminPanel,id:String,slot:int=-1)->void:
	panel=p
	asset=id
	index=slot
	custom_minimum_size=Vector2(103,100) if slot<0 else Vector2(90,79)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var stack:=VBoxContainer.new()
	stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation",1)
	add_child(stack)
	var top:=HBoxContainer.new()
	top.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_child(top)
	key=Style.label(str(slot+1) if slot>=0 else "",13,Style.GLOW)
	key.mouse_filter=Control.MOUSE_FILTER_IGNORE
	top.add_child(key)
	pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size=Vector2(64,45 if slot>=0 else 56)
	pic.size_flags_vertical=Control.SIZE_EXPAND_FILL
	pic.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stack.add_child(pic)
	caption=Style.label("",12 if slot>=0 else 13)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	caption.custom_minimum_size.y=30
	stack.add_child(caption)
	refresh()

func refresh()->void:
	if panel==null:return
	if index>=0:asset=panel.slots[index]
	caption.text=CreativeCatalog.label(asset) if asset!="" else "Leer"
	tooltip_text=caption.text
	pic.texture=panel.icon_for(asset)
	var selected:bool=index==panel.active_slot if index>=0 else asset==panel.selected
	var style:=Style.box(Color("#3a2819") if selected else Color("#211910"),6,5)
	style.border_color=Style.GLOW if selected else Color("#66503a")
	style.set_border_width_all(2 if selected else 1)
	add_theme_stylebox_override("panel",style)

func _gui_input(e:InputEvent)->void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_RIGHT and index>=0:
			panel.assign(index,"")
			accept_event()
		elif e.button_index==MOUSE_BUTTON_LEFT:
			if index>=0:panel.select_slot(index)
			elif asset!="":panel.assign(panel.active_slot,asset)
			accept_event()

func _get_drag_data(_at:Vector2):
	if asset=="" or not panel.hud.game.can_edit_harbor():return null
	var preview:=TextureRect.new()
	preview.texture=pic.texture
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size=Vector2(74,74)
	set_drag_preview(preview)
	return {"creative_asset":asset,"slot":index}

func _can_drop_data(_at:Vector2,data)->bool:
	return index>=0 and data is Dictionary and data.has("creative_asset") and panel.hud.game.can_edit_harbor() and panel.valid_asset(str(data.creative_asset))

func _drop_data(_at:Vector2,data)->void:
	var old:=int(data.get("slot",-1))
	if old>=0 and old<panel.slots.size() and old!=index:
		var replaced:String=panel.slots[index]
		panel.assign(old,replaced)
	panel.assign(index,str(data.creative_asset))
	panel.select_slot(index)
