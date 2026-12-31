class_name AdminAnimals
extends RefCounted
## Existing fauna assets, with server-owned forms and movement profiles.
# name, habitat, nominal length, attack damage, reach, speed
const FORMS := {
	"goat":["Ziege","land",1.33,8.0,1.8,4.0],
	"komodo":["Komodowaran","land",2.74,21.0,2.4,3.8],
	"doberman":["Dobermann","land",1.1,16.0,1.6,4.5],
	"parrot":["Papagei","bird",.65,8.0,2.0,2.5],
	"crab":["Krabbe","amphibious",.65,10.0,2.0,3.2],
	"snake":["Schlange","land",1.6,22.0,2.3,4.0],
	"crocodile":["Krokodil","amphibious",4.0,32.0,4.0,5.0],
	"fish":["Fisch","sea",.7,6.0,1.8,5.0],
	"tuna":["Thunfisch","sea",1.3,10.0,2.0,7.0],
	"shark":["Hai","sea",4.0,30.0,4.5,9.0],
	"kraken":["Krake","sea",4.5,28.0,4.5,5.0],
	"turtle":["Schildkröte","sea",1.3,10.0,2.0,3.0],
	"dolphin":["Delfin","sea",2.5,16.0,3.2,9.0],
	"whale":["Wal","sea",10.0,28.0,6.0,6.0],
	"clownfish":["Clownfisch","sea",.24,4.0,1.5,3.0],
	"tang_blue":["Paletten-Doktorfisch","sea",.35,5.0,1.5,3.5],
	"tang_yellow":["Gelber Doktorfisch","sea",.35,5.0,1.5,3.5],
	"idol":["Halfterfisch","sea",.35,5.0,1.5,3.5],
	"seahorse":["Seepferdchen","sea",.4,4.0,1.5,2.5],
	"starfish":["Seestern","sea",.45,5.0,1.5,1.6],
	"urchin":["Seeigel","sea",.45,12.0,1.5,1.5],
	"mussel":["Muschel","sea",.4,5.0,1.5,1.4]
}
static func sea(kind:String)->bool:
	return FORMS.has(kind) and FORMS[kind][1]=="sea"

static func speed(kind:String)->float:
	return float(FORMS.get(kind,["","",0,0,0,4.6])[5])

static func clearance(kind:String)->float:
	return clampf(float(FORMS[kind][2])*.23,.25,2.2)

# A sea animal's centre must fit between seabed and surface. The shared
# function is used for prediction and server validation, including shorelines.
static func sea_position(game,kind:String,at:Vector3)->Vector3:
	var margin:=clearance(kind)
	var floor_y:float=game.height(at.x,at.z)+margin
	var ceiling:float=minf(0.0,game.water(at))-margin
	if floor_y>ceiling:return Vector3.INF
	return Vector3(at.x,clampf(at.y,floor_y,ceiling),at.z)
