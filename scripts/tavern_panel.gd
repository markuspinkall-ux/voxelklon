class_name TavernPanel
extends PanelContainer
## A small, live counter menu. Purchases are always validated on the server.
var hud:Hud
var balance:Label
var buy_buttons:Dictionary={}

func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	offset_right=-20
	grow_horizontal=Control.GROW_DIRECTION_BEGIN
	grow_vertical=Control.GROW_DIRECTION_BOTH
	add_theme_stylebox_override("panel",Style.box(Color(.095,.059,.034,.97),12,20))
	var v:=VBoxContainer.new()
	v.custom_minimum_size.x=530
	v.add_theme_constant_override("separation",10)
	add_child(v)
	v.add_child(Style.label("Martha • Pirates Bar",26,Style.GLOW))
	v.add_child(Style.label("Ahoi! Was darf es sein?",18,Style.INK))
	balance=Style.label("",17,Style.GLOW)
	v.add_child(balance)
	for item in PiratesHarbor.DRINKS:
		var row:=HBoxContainer.new()
		row.add_theme_constant_override("separation",10)
		v.add_child(row)
		var icon:=TextureRect.new()
		icon.texture=Hud.icon(item)
		icon.custom_minimum_size=Vector2(54,54)
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		var names:=VBoxContainer.new()
		names.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(names)
		names.add_child(Style.label(Catalog.ITEMS[item].name,20,Style.INK))
		names.add_child(Style.label(PiratesHarbor.DRINKS[item][1],14,Style.MUTED))
		var b:=Style.button("%d Gold – Kaufen"%PiratesHarbor.DRINKS[item][0],func():hud.game.srv_tavern_buy.rpc_id(1,item))
		buy_buttons[item]=b
		row.add_child(b)
	v.add_child(Style.button("Danke, Martha!",close))
	hide()

func open()->void:
	show()
	update_balance()
	hud._mouse()

func close()->void:
	hide()
	hud._mouse()

func update_balance()->void:
	if not is_instance_valid(balance):return
	var n:=hud.game.bag.count("gold")
	balance.text="Dein Gold: %d Münzen"%n
	for item in buy_buttons:
		buy_buttons[item].disabled=n<int(PiratesHarbor.DRINKS[item][0])
