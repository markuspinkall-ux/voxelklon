class_name CreativeCatalog
extends RefCounted
## Only assets with a server-side placement implementation are exposed.
const NATURE:=["palm","bamboo","tuft","admin_fern","admin_bush","admin_grass","pile","ore_pile","powder","spring"]
const OBJECTS:=["box","brine_barrel","admin_chest","barrel","crate","anchor","bones","bones_tree","fire","desk","furnace","boat"]
const ANIMALS:=["admin_parrot","crab","snake","crocodile","fish","tuna","shark","kraken","goat","komodo","doberman"]
const MARINE_EXTRA:=["navy_soldier","navy_ship"]
static func groups(build_only:bool)->Dictionary:
	var build:Array=Catalog.BUILD_BAR.duplicate()
	build.append_array(["h_clay_fill","h_clay_gable","h_clay","h_clay_cover"])
	var out:Dictionary={"Holz & Stein":build,"Marine":NavyOutpost.PARTS.duplicate(),"Pirates Bar":PiratesHarbor.FURNITURE.duplicate()}
	if not build_only:
		out={"Natur":NATURE.duplicate(),"Objekte":OBJECTS.duplicate(),"Tiere":ANIMALS.duplicate(),"Holz & Stein":build,"Marine":NavyOutpost.PARTS+MARINE_EXTRA,"Pirates Bar":PiratesHarbor.FURNITURE.duplicate(),"Gegenstände":Catalog.ITEMS.keys().map(func(k):return "p_"+k)}
	return out

static func label(id:String)->String:
	if id=="":return ""
	if id=="navy_soldier":return "Marine-Soldat"
	if id=="navy_ship":return "Marine-Kriegsschiff"
	if id in Beast.KINDS:return Beast.NAME[id]
	if id in ["crab","fish","tuna","shark","kraken"]:return AdminAnimals.FORMS[id][0]
	return Catalog.thing(id).name

static func model(id:String)->Node3D:
	if id in NavyOutpost.PARTS:return NavyOutpost.model(id,true)
	if id in PiratesHarbor.FURNITURE:return PiratesHarbor.furniture(id,true)
	if id in ["crab","snake","crocodile","fish","tuna","shark","kraken","goat","komodo","doberman"]:
		return Catalog.scene(id)
	if id=="navy_ship":return Catalog.scene("ship")
	if id=="navy_soldier":
		return NavyUniform.build()
	return Thing.make_model(id)

static func existing_icon(id:String)->Texture2D:
	var key:=id.trim_prefix("p_")
	if not id.begins_with("p_") and id in ["bamboo","powder"]:
		var natural:=Hud.icon("creative_"+id)
		if natural:return natural
	return Hud.icon(key)
