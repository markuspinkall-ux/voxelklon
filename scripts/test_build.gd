class_name TestBuild
extends RefCounted
## Experimental pieces are separate from regular construction/economy.
const KITS := ["round","house","shelter"]
const TITLES := ["Rundhütte","Stelzenhaus","Fachwerkhütte"]
const PARTS := [
	["Floor","Post","Panel","Rail","Roof"],
	["Floor","Frame","Wall","Roof","Ladder"],
	["Floor","Frame","Wall","Side","Roof"]
]
const LABELS := [
	["Boden","Pfosten","Brüstung","Geländer","Runddach"],
	["Boden","Stützenrahmen","Holzwand","Giebeldach","Leiter"],
	["Boden","Fensterrahmen","Holzwand","Seitenwand","Dach"]
]
const LIMIT := 350
static var shapes := {}

static func part(kit:int, index:int)->String:
	return "test_%s_%s" % [KITS[kit],PARTS[kit][index]]

static func has(type:String)->bool:
	for k in KITS.size():
		for i in PARTS[k].size():
			if type==part(k,i):return true
	return false

static func definition(type:String)->Dictionary:
	for k in KITS.size():
		for i in PARTS[k].size():
			if type==part(k,i):
				return {"kind":"test_build","name":LABELS[k][i],"model":"test_house_%s#%s"%[KITS[k],PARTS[k][i]],"hp":1}
	return {}

static func model(type:String)->Node3D:
	return Catalog.scene(definition(type).model)

static func collision(type:String)->Shape3D:
	if not shapes.has(type):
		var node:=model(type)
		var mesh:=node.get_child(0) as MeshInstance3D
		var shape:=mesh.mesh.create_trimesh_shape()
		shape.backface_collision=true
		shapes[type]=shape
		node.free()
	return shapes[type]
