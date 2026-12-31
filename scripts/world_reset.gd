extends RefCounted
## Rebuild only the world portion of the saved game. Account files and the
## forum database are never opened; known characters and alliances survive.
const CONFIRM := "SERVER RESET"

static func prepare(source:Dictionary)->Dictionary:
	var d:=source.duplicate(true)
	var map:Dictionary=d.map
	map.erase("pits")
	map.erase("buried_found")
	var home:=Terrain.new()
	home.unpack(map)
	var rng:=RandomNumberGenerator.new()
	rng.seed=int(d.world)
	var stock:=Isles._home(home,rng,d.camp)
	home.free()
	var things:=[]
	var nr:=1
	for e in stock:
		things.append([nr,e[0],e[1],e[2],float(Catalog.thing(e[0]).get("hp",1)),0,null,0])
		nr+=1
	d.things=things
	# All other islands regenerate on approach from the same world seed,
	# including standard Navy forts and the neutral harbor.
	d.isles={}
	d.regrow=[]
	d.slain={}
	d.zones={}
	for crew in d.crews.values():
		crew.erase("posts")
		crew.erase("also")
		crew.erase("map")
		crew.erase("map_was")
	for pid in d.known:
		var character:Dictionary=d.known[pid]
		character.bed=0
		character.aboard=0
		# Force a safe landing rather than loading into a removed vessel or cottage.
		var camp:Vector3=d.crews.get(character.get("crew",0),{}).get("camp",d.camp)
		character.pos=camp+Vector3.UP*.15
	# Poker escrow stays intact; normal load refunds committed coins.
	return d

static func _write(path:String,data:Dictionary)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_var(data)
	f.flush()
	var ok:=f.get_error()==OK
	f.close()
	return ok and not Game.saved(path).is_empty()

## Backup both the live world and offline player state before atomically
## replacing the save. A failed operation never removes the original save.
static func apply(path:String,source:Dictionary)->String:
	if path=="" or source.is_empty():return "Kein gültiger Server-Spielstand."
	var backup:=path+".vor-reset-"+Time.get_datetime_string_from_system().replace(":","-")+"-"+str(Time.get_ticks_usec())
	if not _write(backup,source):return "Sicherung fehlgeschlagen. Kein Reset durchgeführt."
	var next:=prepare(source)
	var stage:=path+".reset-neu"
	if not _write(stage,next):return "Neuer Spielstand konnte nicht gespeichert werden. Kein Reset durchgeführt."
	if DirAccess.rename_absolute(stage,path)!=OK:return "Spielstand konnte nicht ersetzt werden. Kein Reset durchgeführt."
	return ""
