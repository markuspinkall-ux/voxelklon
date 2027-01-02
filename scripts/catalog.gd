class_name Catalog
## Alle Spielwerte an einer Stelle: Gegenstände, Rezepte, Dinge auf der Insel, Bauteile, Schiff.
## "model" ist eine Datei in models/, wahlweise mit "#Knoten" für ein Teil daraus.

const L_PROP := 1
const L_STRUCT := 2
const L_PLAYER := 4
const L_CRAB := 8
const L_PICKUP := 16
const L_TERRAIN := 32
const L_ADMIN_PICK := 64
const SOLID := L_PROP | L_STRUCT | L_TERRAIN

const WALL_H := 2.7   # Stockwerkhöhe
const ROOF_H := 2.1
const CELL := 3.0
const COOK_TIME := 10.0
const DAY := 1200.0   # Sekunden für Tag und Nacht

## "hold": Lage in der Hand als Anteil vom halben Bildschirm (rechts, unten) und Abstand, dazu Drehung und Grösse.
## Der Griff liegt immer am oder unter dem Bildrand, damit keine Hand fehlt.
const PLACE := {"campfire": "fire", "desk": "desk", "hammock": "hammock", "boat": "boat", "furnace": "furnace", "box": "box", "brine_barrel": "brine_barrel", "spike_trap":"spike_trap","crab_pot":"crab_pot"}   # Gegenstand in der Hand → Ding auf der Insel
const HOLD := [Vector3(0.52, 0.95, 0.4), Vector3(8, 25, 0), 0.8]
const POT_CHANCE := .75
const POT_MAX := 6
const TRAP_DAMAGE := 20.0
const TRAP_COOLDOWN := 3.0
const ITEMS := {
	"crab_pot":{"name":"Krabbenfalle","max":6,"model":"crab_pot","zoom":.52},
	"spike_trap":{"name":"Stachelfalle","max":4,"model":"spike_trap","zoom":.32},
	"pistol": {"name": "Pistole", "max": 1, "model": "pistol", "hold": [Vector3(0.4, 1.1, 0.3), Vector3(9, 6, 0), 0.8]},
	"blueprint": {"name": "Blaupause Einmaster", "max": 1, "model": "scroll", "hold": [Vector3(0.5, 0.95, 0.5), Vector3(12, 25, 62), 0.8]},
	"spear": {"name": "Speer", "max": 1, "model": "spear", "dmg": 25.0, "reach": 3.8, "hold": [Vector3(0.62, 1.5, 0.3), Vector3(-66, 10, 0), 0.8]},
	"crystal_sword":{"name":"Salzbrecher","max":1,"model":"crystal_sword","dmg":42.0,"reach":3.2,"hold":[Vector3(.66,1.18,.5),Vector3(-34,62,6),.8]},
	"saber": {"name": "Säbel", "max": 1, "model": "saber", "dmg": 40.0, "hold": [Vector3(0.66, 1.18, 0.5), Vector3(-34, 62, 6), 0.8]},
	"grapple": {"name": "Enterhaken", "max": 1, "model": "grapple", "hold": [Vector3(.51,1.0,.4),Vector3(15,35,20),.55]},
	"harpoon": {"name": "Harpune", "max": 1, "model": "harpoon", "hold": [Vector3(0.44, 0.95, 0.42), Vector3(3, 5, 0), 0.8]},
	"pick": {"name": "Spitzhacke", "max": 1, "model": "pickaxe", "dmg": 14.0, "hold": [Vector3(0.5, 1.45, 0.5), Vector3(-12, 14, 10), 0.8]},
	"shovel": {"name": "Spaten", "max": 1, "model": "shovel", "dmg": 10.0, "hold": [Vector3(0.52, 1.5, 0.5), Vector3(-18, 20, 8), 0.8]},
	"grass": {"name": "Gras", "max": 64, "model": "grass", "zoom": 0.4},
	"rope": {"name": "Seil", "max": 64, "model": "flotsam#rope"},
	"bamboo": {"name": "Bambus", "max": 64, "model": "bamboo_pole", "hold": [Vector3(0.55, 1.4, 0.45), Vector3(-25, 0, 12), 0.7]},
	"stone": {"name": "Stein", "max": 64, "model": "stone"},
	"flint": {"name": "Feuerstein", "max": 64, "model": "flint"},
	"wood": {"name": "Holz", "max": 64, "model": "log", "hold": [Vector3(0.6, 1.0, 0.6), Vector3(15, 60, 0), 0.7]},
	"leaf": {"name": "Palmblatt", "max": 64, "model": "leaf", "zoom": 0.7},
	"crab_raw": {"name": "Rohe Krabbe", "max": 16, "model": "crab", "zoom": 0.75, "cooks": "crab_cooked"},
	"crab_cooked": {"name": "Gebratene Krabbe", "max": 16, "model": "crab", "zoom": 0.75, "red": true, "food": [45.0, 30.0]},
	"fish_raw": {"name": "Roher Fisch", "max": 16, "model": "fish", "cooks": "fish_cooked"},
	"fish_cooked": {"name": "Gebratener Fisch", "max": 16, "model": "fish", "tint": Color(0.75, 0.5, 0.3), "food": [40.0, 20.0]},
	"tuna_raw": {"name": "Roher Thunfisch", "max": 8, "model": "tuna", "zoom": 0.6, "cooks": "tuna_cooked"},
	"tuna_cooked": {"name": "Gebratener Thunfisch", "max": 8, "model": "tuna", "zoom": 0.6, "tint": Color(0.8, 0.5, 0.3), "food": [80.0, 30.0]},
	"goat_raw":{"name":"Rohes Ziegenfleisch","max":16,"model":"steak","cooks":"goat_cooked"},
	"goat_cooked":{"name":"Gebratenes Ziegenfleisch","max":16,"model":"steak_cooked","food":[48.0,8.0]},
	"leather_backpack":{"name":"Lederrucksack","max":1,"model":"leather_backpack"},
	"leather":{"name":"Leder","max":32,"model":"leather"},
	"shark_raw": {"name": "Rohes Haifischsteak", "max": 8, "model": "steak", "cooks": "shark_cooked", "hold": [Vector3(0.52, 0.8, 0.45), Vector3(48, 20, -8), 0.8]},
	"shark_cooked": {"name": "Gebratenes Haifischsteak", "max": 8, "model": "steak_cooked", "food": [40.0, 40.0], "hold": [Vector3(0.52, 0.8, 0.45), Vector3(48, 20, -8), 0.8]},
	"mussel_raw": {"name": "Rohe Muscheln", "max": 32, "model": "mussel", "cooks": "mussel_cooked"},
	"mussel_cooked": {"name": "Gebratene Muscheln", "max": 32, "model": "mussel_open", "food": [18.0, 12.0]},
	"coconut": {"name": "Kokosnuss", "max": 16, "model": "coconut", "food": [8.0, 30.0]},
	"campfire": {"name": "Lagerfeuer", "max": 8, "model": "campfire", "zoom": 0.4},
	"desk": {"name": "Tisch", "max": 4, "model": "desk", "zoom": 0.35},
	"boat": {"name": "Fischerboot", "max": 1, "model": "boat", "zoom": 0.16},
	"hammock": {"name": "Hängematte", "max": 4, "model": "hammock", "zoom": 0.25},
	"spyglass": {"name": "Fernglas", "max": 1, "model": "spyglass", "hold": [Vector3(0.5, 1.0, 0.45), Vector3(12, 14, 0), 0.9]},
	"pitcher": {"name": "Krug (leer)", "max": 1, "model": "pitcher"},
	"pitcher_full": {"name": "Krug mit Süßwasser", "max": 1, "model": "pitcher", "food": [0.0, 60.0], "leaves": "pitcher"},
	"pitcher_salt": {"name": "Krug mit Salzwasser", "max": 1, "model": "pitcher", "salt": true, "leaves": "pitcher"},
	"powder": {"name": "Schwarzpulver", "max": 64, "model": "powder"},
	"ore": {"name": "Erz", "max": 64, "model": "ore_pile", "zoom": 0.3},
	"earth": {"name": "Erde", "max": 64, "model": "earth", "mud": Color(0.42, 0.33, 0.27)},
	"clay": {"name": "Lehm", "max": 64, "model": "clay", "reach": 4.5, "mud": Color(0.95, 0.92, 0.9)},
	"bucket": {"name": "Eimer (leer)", "max": 1, "model": "bucket", "hold": [Vector3(0.6, 0.95, 0.55), Vector3(10, 30, 0), 0.8]},
	"bucket_full": {"name": "Eimer mit Süßwasser", "max": 1, "model": "bucket", "hold": [Vector3(0.6, 0.95, 0.55), Vector3(10, 30, 0), 0.8], "water": true, "food": [0.0, 100.0], "leaves": "bucket"},
	"bucket_salt": {"name": "Eimer mit Salzwasser", "max": 1, "model": "bucket", "hold": [Vector3(0.6, 0.95, 0.55), Vector3(10, 30, 0), 0.8], "water": true, "salt": true, "leaves": "bucket"},
	"furnace": {"name": "Schmelzofen", "max": 1, "model": "furnace", "zoom": 0.24},
	"box": {"name": "Holzkiste", "max": 4, "model": "box", "zoom": 0.5, "hold": [Vector3(0.62, 0.95, 0.7), Vector3(14, 25, 0), 0.62]},
	"cabin_stove":{"name":"Kajütenofen","max":1,"model":"cabin_stove","zoom":0.5},
	"brine_barrel": {"name":"Salzlakefass","max":4,"model":"flotsam#barrel","zoom":0.5,"hold":[Vector3(.62,.95,.7),Vector3(14,25,0),.55]},
	"ball": {"name": "Kanonenkugel", "max": 32, "model": "ball"},
	"bullet": {"name": "Bleikugel", "max": 32, "model": "bullet"},
	"paper": {"name": "Papier", "max": 32, "model": "paper"},
	"cartridge": {"name": "Patrone", "max": 12, "model": "cartridge", "hold": [Vector3(0.5, 0.95, 0.45), Vector3(-20, 20, -25), 0.7]},
	"beer": {"name":"Bier","max":4,"model":"tavern_beer","food":[5.0,20.0],"drunk":2.0,"hold":[Vector3(.55,1.02,.52),Vector3(8,20,0),1.0]},
	"wine": {"name":"Wein","max":4,"model":"tavern_wine","food":[0.0,12.0],"drunk":4.0,"hold":[Vector3(.55,1.02,.52),Vector3(8,20,0),1.0]},
	"rum": {"name": "Rumflasche", "max": 4, "model": "rum", "food": [0.0, 10.0], "drunk": 6.0, "hold": [Vector3(0.55, 1.05, 0.5), Vector3(8, 20, 0), 0.8]},
	"ink": {"name": "Tinte", "max": 16, "model": "ink", "hold": [Vector3(0.6, 0.95, 0.5), Vector3(12, 20, 0), 0.8]},
	"map": {"name": "Schatzkarte", "max": 1, "model": "map", "hold": [Vector3(0.42, 0.72, 0.5), Vector3(62, 8, 4), 0.8]},
	"gold": {"name": "Goldmünze", "max": 99, "model": "coins"},
	"finger": {"name": "Arnis Wurstfinger", "max": 1, "model": "finger", "stuck": true, "hold": [Vector3(0.55, 1.0, 0.5), Vector3(-20, 200, 0), 0.8]},
}

## Was man aus dem Rucksack herstellen kann und was es kostet. "at": geht nur neben diesem Ding, "n": Anzahl, "back": kommt zurück
const RECIPES := [
	{"out": "rope", "need": {"grass": 3}},
	{"out": "spear", "need": {"bamboo": 1, "stone": 1, "rope": 1}},
	{"out": "pick", "need": {"bamboo": 1, "stone": 2, "rope": 1}},
	{"out": "campfire", "need": {"wood": 3, "flint": 1}},
	{"out": "boat", "need": {"wood": 5, "rope": 1}},
	{"out": "desk", "need": {"wood": 5, "rope": 1}},
	{"out": "hammock", "need": {"grass": 10}},
	{"out": "furnace", "need": {"stone": 12, "powder": 2, "flint": 2}},
	{"out": "box", "need": {"wood": 15, "ore": 3}},
	{"out": "shovel", "need": {"stone": 3, "bamboo": 1}, "at": "furnace"},
	{"out": "bucket", "need": {"ore": 5}, "at": "furnace"},
	{"out": "clay", "n": 4, "need": {"bucket_full": 1, "earth": 4}, "back": "bucket"},
	{"out": "saber", "need": {"ore": 6, "wood": 2, "rope": 1}, "at": "furnace"},
	{"out": "grapple", "need": {"ore": 4, "rope": 8, "wood": 2}, "at": "furnace"},
	{"out": "harpoon", "need": {"ore": 8, "wood": 3, "bamboo": 1, "rope": 2}, "at": "furnace"},
	{"out": "bullet", "need": {"ore": 3}, "at": "furnace"},
	{"out": "paper", "n": 2, "need": {"bucket_full": 1, "leaf": 4}, "back": "bucket"},
	{"out": "cartridge", "need": {"bullet": 1, "powder": 2, "paper": 1}},
	{"out": "map", "need": {"ink": 1, "paper": 1}},
	{"out":"cabin_stove","need":{"wood":10,"ore":20,"powder":5}},
	{"out":"leather_backpack","need":{"leather":8,"rope":3}},
	{"out":"brine_barrel","need":{"wood":12,"ore":3,"rope":2,"bucket_salt":1},"back":"bucket"},
	{"out":"spike_trap","need":{"wood":12,"ore":4,"rope":3}},
	{"out":"crab_pot","need":{"wood":8,"rope":4,"grass":6}},
]

## Bauabschnitte des Schiffs: Name, Teile aus ship.glb, Material
const SHIP := [
	{"name": "Kiel", "part": "keel", "cost": {"wood": 16, "rope": 4}},
	{"name": "Rumpf", "part": "hull", "cost": {"wood": 40, "rope": 8}},
	{"name": "Deck", "part": "deck", "cost": {"wood": 28, "rope": 4}},
	{"name": "Mast", "part": "mast", "cost": {"wood": 20, "rope": 8}},
	{"name": "Segel", "part": "sail", "cost": {"leaf": 30, "rope": 12}},
]

const HALF := [[Vector3(-1.09, 1.3, 0), Vector3(0.82, 2.6, 0.2)], [Vector3(1.09, 1.3, 0), Vector3(0.82, 2.6, 0.2)], [Vector3(0, 2.36, 0), Vector3(1.4, 0.48, 0.2)]]
const STONE_HALF := [[Vector3(-1.14, 1.35, 0.2), Vector3(0.84, 2.7, 0.22)], [Vector3(1.14, 1.35, 0.2), Vector3(0.84, 2.7, 0.22)], [Vector3(0, 2.43, 0.2), Vector3(1.44, 0.54, 0.22)]]
const CLAY_HALF := [[Vector3(-1.14, 1.35, 0.1), Vector3(0.84, 2.7, 0.12)], [Vector3(1.14, 1.35, 0.1), Vector3(0.84, 2.7, 0.12)], [Vector3(0, 2.43, 0.1), Vector3(1.44, 0.54, 0.12)]]
const THINGS := {
	"crab_pot":{"kind":"crab_pot","name":"Krabbenfalle","model":"crab_pot","col":[[Vector3(0,.25,0),Vector3(.86,.5,.60)]]},
	"spike_trap":{"kind":"trap","name":"Stachelfalle","model":"spike_trap","col":[[Vector3(0,.8,0),Vector3(1.8,1.62,1.65)]]},
	"admin_chest":{"kind":"chest","name":"Schatztruhe","model":"chest","col":[[Vector3(0,.4,0),Vector3(.9,.8,.66)]]},
	"admin_fern":{"col":[[Vector3(0,.3,0),Vector3(.4,.6,.4)]],"kind":"deco","name":"Farn","model":"fern","soft":true},
	"admin_bush":{"col":[[Vector3(0,.3,0),Vector3(.4,.6,.4)]],"kind":"deco","name":"Busch","model":"bush","soft":true},
	"admin_grass":{"col":[[Vector3(0,.3,0),Vector3(.4,.6,.4)]],"kind":"deco","name":"Wildgras","model":"wildgrass","soft":true},
	"admin_parrot":{"kind":"deco","name":"Papagei","model":"parrot","col":[[Vector3(0,.2,0),Vector3(.3,.4,.3)]]},
	"abandoned_house":{"kind":"node","name":"Verlassene Ruine","model":"abandoned_house","hp":8,"col":[[Vector3(0,1.18,0),Vector3(6.7,2.38,6.35)]]},
	# Zum Ernten
	"palm": {"kind": "node", "name": "Palme", "model": "palm", "hp": 5, "regrow": 420.0, "col": [[Vector3(0, 2, 0), Vector3(0.55, 4, 0.55)]]},
	"bamboo": {"kind": "node", "name": "Bambus", "model": "bamboo", "far": "bamboo_far", "hp": 3, "regrow": 240.0, "col": [[Vector3(0, 1.1, 0), Vector3(0.6, 2.2, 0.6)]]},
	"tuft": {"kind": "node", "name": "Hohes Gras", "model": "grass", "hp": 1, "regrow": 150.0, "soft": true, "col": [[Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 0.6)]]},
	"pile": {"kind": "node", "name": "Steinhaufen", "model": "stone_pile", "hp": 9, "regrow": 300.0, "col": [[Vector3(0, 0.22, 0), Vector3(1.6, 0.44, 2.0)], [Vector3(0, 0.42, 0), Vector3(0.8, 0.3, 0.9)]]},
	"powder": {"kind": "node", "name": "Schwarzpulver", "model": "powder_rock", "hp": 5, "regrow": 420.0, "col": [[Vector3(0, 0.3, 0), Vector3(0.75, 0.6, 0.65)]]},
	"ore_pile": {"kind": "node", "name": "Erz", "model": "ore_pile", "hp": 6, "regrow": 600.0, "col": [[Vector3(0, 0.25, 0), Vector3(1.5, 0.5, 1.4)]]},
	# Feste Dinge
	"mine": {"kind": "mine", "name": "Stollen", "col": []},
	"spring": {"kind": "spring", "name": "Quelle", "col": [[Vector3(0, 0.05, 0.1), Vector3(2.7, 0.3, 2.6)], [Vector3(0, 0.55, -1.35), Vector3(1.9, 1.1, 0.7)]]},
	"barrel": {"kind": "deco", "name": "Fass", "model": "flotsam#barrel", "col": [[Vector3(0, 0.47, 0), Vector3(0.75, 0.95, 0.75)]]},
	"crate": {"kind": "deco", "name": "Kiste", "model": "flotsam#crate", "col": [[Vector3(0, 0.28, 0), Vector3(0.6, 0.57, 1)]]},
	"anchor": {"kind": "deco", "name": "Anker", "model": "flotsam#anchor", "col": []},
	"bones": {"kind": "deco", "name": "Skelett", "model": "bones", "lean": true, "soft": true, "col": [[Vector3(0, 0.2, 0.1), Vector3(1.0, 0.5, 1.8)]]},
	"bones_tree": {"kind": "deco", "name": "Skelett", "model": "bones_tree", "lean": true, "soft": true, "col": [[Vector3(0, 0.45, 0.35), Vector3(0.8, 0.9, 1.2)]]},
	"chest": {"kind": "chest", "name": "Schatztruhe", "model": "chest", "col": [[Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 0.66)]]},
	"navy_chest": {"kind": "chest", "name": "Marine-Vorratstruhe", "model": "chest", "col": [[Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 0.66)]]},
	"treasure": {"kind": "chest", "name": "Vergrabene Truhe", "model": "chest", "col": [[Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 0.66)]]},
	"fire": {"kind": "fire", "name": "Lagerfeuer", "model": "campfire", "col": [[Vector3(0, 0.12, 0), Vector3(1.0, 0.24, 1.0)]]},
	"desk": {"kind": "desk", "name": "Tisch", "model": "desk", "col": [[Vector3(0, 0.4, 0), Vector3(0.95, 0.8, 1.68)]]},
	"furnace": {"kind": "furnace", "name": "Schmelzofen", "model": "furnace", "col": [[Vector3(0, 0.55, -0.05), Vector3(1.9, 1.1, 1.9)], [Vector3(0, 1.3, -0.25), Vector3(1.1, 0.7, 1.1)], [Vector3(0, 0.2, 1.63), Vector3(0.55, 0.4, 1.4)]]},
	"cabin_stove":{"kind":"box","name":"Kajütenofen","model":"cabin_stove","col":[[Vector3(0,.675,0),Crate.STOVE_SIZE]]},
	"brine_barrel": {"kind":"box","name":"Salzlakefass","model":"flotsam#barrel","col":[[Vector3(0,.475,0),Crate.BRINE_SIZE]]},
	"box": {"kind": "box", "name": "Holzkiste", "model": "box", "col": [[Vector3(0, 0.26, 0), Crate.SIZE]]},
	"hammock": {"kind": "hammock", "name": "Hängematte", "model": "hammock", "col": [[Vector3(0, 0.35, 0), Vector3(2.2, 0.6, 0.6)]]},
	"boat": {"kind": "boat", "name": "Fischerboot", "model": "boat", "col": [[Vector3(0, 0.35, 0), Vector3(1.6, 0.7, 3.9)]]},
	"ship": {"kind": "ship", "name": "Einmaster", "model": "ship", "col": [[Vector3(0, 2.4, 0.4), Vector3(5.4, 4.4, 16.0)], [Vector3(0, 5.4, -7.2), Vector3(5.4, 3.4, 6.0)]]},
	# Hausbau. "slot": was sich einen Platz teilt, "mid": Höhe der Mitte zum Anvisieren
	"h_palisade": {"kind":"build","slot":"palisade","name":"Holzpalisade","mid":1.45,"cost":{"wood":12,"rope":2},"col":[[Vector3(0,1.32,0),Vector3(3.0,3.15,.42)]]},
	"h_palisade_gate": {"kind":"build","slot":"palisade","name":"Palisadentor","door":true,"mid":1.45,"cost":{"wood":16,"rope":4,"ore":2},"col":[[Vector3(-1.29,1.33,0),Vector3(.42,3.2,.46)],[Vector3(1.29,1.33,0),Vector3(.42,3.2,.46)],[Vector3(0,1.35,0),Vector3(2.17,2.96,.34)]]},
	"h_pier": {"kind":"build","slot":"pier","name":"Bootssteg","model":"house#h_floor","mid":0.0,"cost":{"wood":6},"col":[[Vector3.ZERO,Vector3(3,.2,3)]]},
	"h_floor": {"kind": "build", "slot": "floor", "name": "Boden", "model": "house#h_floor", "mid": 0.0, "cost": {"wood": 4}, "col": [[Vector3(0, 0, 0), Vector3(3, 0.2, 3)]]},
	"h_wall": {"kind": "build", "slot": "wall", "name": "Wand", "model": "house#h_wall", "mid": 1.3, "cost": {"wood": 4}, "col": [[Vector3(0, 1.3, 0), Vector3(3, 2.6, 0.2)]]},
	"h_doorway": {"kind": "build", "slot": "wall", "name": "Wand mit Tür", "model": "house#h_doorway", "door": true, "mid": 1.3, "cost": {"wood": 5}, "col": [HALF[0], HALF[1], HALF[2], [Vector3(0, 1.05, 0), Vector3(1.36, 2.1, 0.12)]]},
	"h_window": {"kind": "build", "slot": "wall", "name": "Wand mit Fenster", "model": "house#h_window", "mid": 1.3, "cost": {"wood": 5}, "col": [HALF[0], HALF[1], HALF[2], [Vector3(0, 0.48, 0), Vector3(1.4, 0.96, 0.2)], [Vector3(0, 1.5, 0), Vector3(1.4, 1.1, 0.1)]]},
	"h_roof": {"kind": "build", "slot": "roof", "name": "Dach", "model": "house#h_roof", "mid": 1.0, "cost": {"wood": 5}, "hull": [Vector3(1.5, -0.15, 1.74), Vector3(1.5, 0.02, 1.74), Vector3(1.5, 2.1, -1.5), Vector3(1.5, 2.27, -1.5)]},
	"h_gable": {"kind": "build", "slot": "gable", "name": "Giebel", "model": "house#h_gable", "mid": 0.7, "cost": {"wood": 3}, "hull_z": [Vector3(-1.5, 0, 0.1), Vector3(1.5, 0, 0.1), Vector3(-1.5, 2.1, 0.1)]},
	# Verstärkung aussen oder innen an einer Holzwand. "on": passende Wand, "hole": Öffnung bleibt frei
	"h_stone": {"kind": "build", "slot": "stone", "on": "h_wall", "name": "Hohe Steinwand", "hole": Rect2(), "mid": 1.3, "cost": {"stone": 8}, "col": [[Vector3(0, 1.35, 0.2), Vector3(3.1, 2.7, 0.22)]]},
	"h_stone_door": {"kind": "build", "slot": "stone", "on": "h_doorway", "name": "Hohe Steinwand mit Tür", "hole": Rect2(-0.72, 0.0, 1.44, 2.16), "mid": 1.3, "cost": {"stone": 6}, "col": STONE_HALF},
	"h_stone_window": {"kind": "build", "slot": "stone", "on": "h_window", "name": "Hohe Steinwand mit Fenster", "hole": Rect2(-0.72, 0.92, 1.44, 1.24), "mid": 1.3, "cost": {"stone": 6}, "col": STONE_HALF + [[Vector3(0, 0.46, 0.2), Vector3(1.44, 0.92, 0.22)]]},
	"h_stone_low": {"kind": "build", "slot": "stone", "on": "h_wall", "name": "Halbhohe Steinwand", "hole": Rect2(), "top": 1.35, "mid": 1.3, "cost": {"stone": 4}, "col": [[Vector3(0, 0.67, 0.2), Vector3(3.1, 1.35, 0.22)]]},
	"h_stone_door_low": {"kind": "build", "slot": "stone", "on": "h_doorway", "name": "Halbhohe Steinwand mit Tür", "hole": Rect2(-0.72, 0.0, 1.44, 1.35), "top": 1.35, "mid": 1.3, "cost": {"stone": 3}, "col": [[Vector3(-1.14, 0.67, 0.2), Vector3(0.84, 1.35, 0.22)], [Vector3(1.14, 0.67, 0.2), Vector3(0.84, 1.35, 0.22)]]},
	"h_stone_window_low": {"kind": "build", "slot": "stone", "on": "h_window", "name": "Halbhohe Steinwand unter dem Fenster", "hole": Rect2(), "top": 0.92, "mid": 1.3, "cost": {"stone": 3}, "col": [[Vector3(0, 0.46, 0.2), Vector3(3.1, 0.92, 0.22)]]},
	# Lehm: verkleidet Holz oder schließt eine offene Stelle. "solid": von beiden Seiten verputzt
	"h_clay": {"kind": "build", "slot": "stone", "on": "h_wall", "name": "Lehmputz", "hole": Rect2(), "clay": true, "mid": 1.3, "cost": {"clay": 3}, "col": [[Vector3(0, 1.35, 0.1), Vector3(3.1, 2.7, 0.12)]]},
	"h_clay_door": {"kind": "build", "slot": "stone", "on": "h_doorway", "name": "Lehmputz um die Tür", "hole": Rect2(-0.72, 0.0, 1.44, 2.16), "clay": true, "mid": 1.3, "cost": {"clay": 2}, "col": CLAY_HALF},
	"h_clay_window": {"kind": "build", "slot": "stone", "on": "h_window", "name": "Lehmputz um das Fenster", "hole": Rect2(-0.72, 0.92, 1.44, 1.24), "clay": true, "mid": 1.3, "cost": {"clay": 2}, "col": CLAY_HALF + [[Vector3(0, 0.46, 0.1), Vector3(1.44, 0.92, 0.12)]]},
	"h_clay_cover": {"kind": "build", "slot": "stone", "on": "h_gable", "name": "Lehmputz am Giebel", "clay": true, "solid": 0.17, "mid": 0.7, "cost": {"clay": 2}, "hull_z": [Vector3(-1.5, 0, 0.17), Vector3(1.5, 0, 0.17), Vector3(-1.5, 2.1, 0.17)]},
	"h_clay_fill": {"kind": "build", "slot": "wall", "name": "Lehmwand", "hole": Rect2(), "clay": true, "solid": 0.13, "mid": 1.3, "cost": {"clay": 6}, "col": [[Vector3(0, 1.35, 0), Vector3(3, 2.7, 0.26)]]},
	"h_clay_gable": {"kind": "build", "slot": "gable", "name": "Lehmgiebel", "clay": true, "solid": 0.12, "mid": 0.7, "cost": {"clay": 3}, "hull_z": [Vector3(-1.5, 0, 0.12), Vector3(1.5, 0, 0.12), Vector3(-1.5, 2.1, 0.12)]},
	"h_stairs": {"kind": "build", "slot": "stairs", "name": "Treppe", "model": "house#h_stairs", "mid": 1.2, "cost": {"wood": 4}, "hull": [Vector3(0.7, 0, 1.6), Vector3(0.7, 0.02, 1.5), Vector3(0.7, 2.62, -1.45), Vector3(0.7, 2.3, -1.45)]},
}
const BUILD_BAR := ["h_floor", "h_wall", "h_doorway", "h_window", "h_roof", "h_gable", "h_stairs", "h_stone", "h_stone_low", "h_pier", "h_palisade", "h_palisade_gate"]
const STONES := ["h_stone", "h_stone_door", "h_stone_window", "h_stone_low", "h_stone_door_low", "h_stone_window_low"]   # im Baumenü eine hohe und eine halbhohe, die Wand dahinter bestimmt die Form
const CLAYS := ["h_clay", "h_clay_door", "h_clay_window", "h_clay_cover", "h_clay_fill", "h_clay_gable"]   # nicht im Baumenü: Lehm in die Hand nehmen und die Wand anklicken

## Inhalt der Schatztruhen: Gold, Holz und Seile sind immer dabei, manchmal noch anderes Baumaterial.
## Das Fernglas ist ein seltener Fund, und wer schon eins hat, findet kein zweites.
const LOOT := [["gold", 8, 25], ["wood", 8, 16], ["rope", 3, 6]]
const LOOT_EXTRA := [["bamboo", 4, 8], ["leaf", 6, 12], ["flint", 1, 3]]
const HOARD := [["gold", 40, 80], ["powder", 6, 10], ["ore", 6, 10], ["ball", 4, 8], ["rum", 1, 2]]   # vergraben, siehe Treasure
const FINGER_CHANCE := 0.8   # Arnis Wurstfinger findet jeder nur einmal und wird ihn nicht mehr los ("stuck")
const POWDER := ["powder", 2, 5]   # liegt in jeder zweiten Truhe
const POWDER_ORE := 2   # aus einem Brocken im Stollen
const ORE := 2          # Erz aus einem Haufen
const ORES := 5         # Haufen auf der Heimatinsel
const DIRT := 1.7       # ab dieser Höhe liegt Erde unter dem Gras, darunter Sand
const POWDER_CHANCE := 0.5
const EXTRA_CHANCE := 0.4
const SPYGLASS_CHANCE := 0.04
const CHESTS := 3
const SABER_CHANCE := 0.08   # je Truhe, wer schon einen hat, findet dort keinen zweiten
const RUM_CHANCE := 0.2      # je Truhe und je aufgeschlagener Kiste
const BONES_SABER := 0.35    # sonst hat das Skelett ein paar Münzen bei sich
const DRUNK := 6.0           # so lange ist nach dem Rum alles verschwommen
const RELOAD := 4.0          # Sekunden, um die Pistole neu zu laden
const HARPOON := 45.0        # Schaden je Treffer. Zwei töten einen Hai, und nur sie, siehe Fish.hurt
const HARPOON_RANGE := 35.0  # so lang ist das Seil
const HARPOON_SPEED := 45.0
const HARPOON_LOAD := 3.0    # Sekunden, bis das Seil wieder aufgewickelt ist
const MUSSELS := 16   # Büschel je Insel

## Eine Hängematte hängt zwischen zwei Wänden, die sich in diesem Abstand gegenüberstehen
const HANG_MIN := 2.0
const HANG_MAX := 4.5
const HANG_H := 0.65   # tiefster Punkt über dem Boden

## Fischerboot: für Fahrten vor der Küste. Der erste Platz rudert, Orte im Boot gemessen
const SEATS := [Vector3(0, 0.14, 1.15), Vector3(0, 0.14, -0.1), Vector3(0, 0.14, -1.1)]
const BOAT_Y := -0.1     # Höhe des Bodens im Wasser
const BOAT_SPEED := 5.5
const BOAT_LIMIT := 90.0

## Einmaster: Bug bei +z, Orte im Schiff gemessen
const SHIP_SPEED := 10.0
const SHIP_Y := -ShipDeck.DRAUGHT
const SHIP_LAND := -0.9     # auf der Helling am Strand

## Kanonen unter Deck: Baukosten, und was die Werkbank für einen Schwung Kugeln braucht
const GUN_COST := {"powder": 4, "flint": 2, "stone": 10}
const BALL_COST := {"powder": 1, "flint": 1, "stone": 2, "rope": 1}
const BALLS := 3

const CRAB_HP := 40.0

## Was in angeschwemmten Fässern und Kisten steckt: zwei verschiedene Sachen, ab und zu etwas Schwarzpulver dazu
const FLOTSAM := [["wood", 1, 4], ["rope", 1, 2], ["leaf", 2, 5], ["bamboo", 1, 3], ["flint", 1, 2], ["stone", 2, 5], ["coconut", 1, 2], ["gold", 1, 4]]
const FLOTSAM_POWDER := 0.2

# Weapon profiles are authoritative. Damage rolls are made by the server.
const WEAPON_STATS := {
	"spear":{"rarity":"Gewöhnlich","color":Color("#c1c1c1"),"min":25.0,"max":25.0,"crit":0.0,"bonus":.5,"cooldown":.3},
	"saber":{"rarity":"Ungewöhnlich","color":Color("#62c76a"),"min":40.0,"max":40.0,"crit":0.0,"bonus":.5,"cooldown":.3},
	"crystal_sword":{"rarity":"Episch","color":Color("#b66cfa"),"min":35.0,"max":48.0,"crit":.12,"bonus":.75,"cooldown":.25},
	"pistol":{"rarity":"Selten","color":Color("#69aaf5"),"min":200.0,"max":200.0,"crit":0.0,"bonus":.5,"cooldown":.6},
	"harpoon":{"rarity":"Ungewöhnlich","color":Color("#62c76a"),"min":45.0,"max":45.0,"crit":0.0,"bonus":.5,"cooldown":.6},
}
const CRYSTAL_DROP_CHANCE:=.10

static func weapon_damage(item:String,rng:RandomNumberGenerator, fallback:=5.0)->float:
	var w:Dictionary=WEAPON_STATS.get(item,{})
	if w.is_empty():return fallback
	var damage:float=w.min if w.min==w.max else rng.randf_range(w.min,w.max)
	if w.crit>0.0 and rng.randf()<w.crit:damage*=1.0+w.bonus
	return damage

## Langes liegt am Boden, statt aufrecht zu stehen: Länge des Modells
const LONG := {"spear": 2.02, "saber": 0.9, "crystal_sword":1.09, "harpoon": 1.15, "shovel": 1.35, "bamboo": 1.2, "pick": 0.85}

## Fundstücke heissen "p_" und der Gegenstand, ihre Anzahl steht in hp.
static func thing(type: String) -> Dictionary:
	if TestBuild.has(type):return TestBuild.definition(type)
	if type in NavyOutpost.PARTS:return NavyOutpost.definition(type)
	if type in PiratesHarbor.FURNITURE:return PiratesHarbor.definition(type)
	if type.begins_with("p_"):
		var item := type.substr(2)
		return {"kind": "pickup", "item": item, "name": ITEMS[item].name, "model": ITEMS[item].model}
	return THINGS[type]

## Tiere mit Skelett: Maßstab und Drehung, damit sie nach +z schauen
const FIT := {"salt_giant":[1.65, 0.0], "skeleton_animated":[0.28, 0.0], "crab": [0.0062, 0.0], "snake": [0.55, 0.0, Vector3(-0.28, 0, 0.15)], "crocodile": [4.0, 0.0], "shark": [1.27, 0.0, Vector3(0.36, 0.1, 93.8)], "parrot": [0.0021, 0.0, Vector3(0, 0.09, 0)], "kraken": [0.36, PI], "komodo":[1.0,0.0,Vector3(0,-.11,0)]}

static func has_model(model: String) -> bool:
	return ResourceLoader.exists("res://models/%s.glb" % model.split("#")[0])

static func scene(model: String) -> Node3D:
	var parts := model.split("#")
	var path := "res://models/%s.glb" % ("komodo_v2" if parts[0]=="komodo" else parts[0])
	var root: Node3D = load(path).instantiate()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if mat and mat.resource_name == "glass":
				mi.set_surface_override_material(i, glass())
			# Modelle ohne Textur tragen ihre Farben in den Eckpunkten
			if mat and mat.albedo_texture == null and mi.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR:
				mat.vertex_color_use_as_albedo = true
	if model in ["leather_backpack","abandoned_house","crystal_sword","spike_trap"]:
		var wrapper:=Node3D.new()
		if model=="leather_backpack":
			root.scale=Vector3.ONE*.1261
			root.position=Vector3(.0767,.0811,.0449)
		elif model=="crystal_sword":
			root.scale=Vector3.ONE*.28
			root.position=Vector3(.005,.219,-.014)
		elif model=="spike_trap":
			root.scale=Vector3.ONE*.0188
			root.position=Vector3(-.0547,.2012,-.0317)
		else:
			root.scale=Vector3.ONE*.38
			root.position=Vector3(.136,.07,-.393)
		wrapper.add_child(root)
		return wrapper
	if FIT.has(model):
		var turn := Node3D.new()
		root.scale = Vector3.ONE * FIT[model][0]
		root.rotation.y = FIT[model][1]
		if FIT[model].size() > 2:
			root.position = FIT[model][2]
		turn.add_child(root)
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var skin := mi.mesh.surface_get_material(0) as BaseMaterial3D
			skin.metallic = 0.0
			skin.roughness = maxf(skin.roughness, 0.7)
			skin.roughness_texture = null
		return turn
	if parts.size() == 1:
		return root
	var part: Node3D = root.find_child(parts[1], true, false)
	if part == null:
		push_error("Teil %s fehlt in %s" % [parts[1], path])
		return root
	part.owner = null
	part.get_parent().remove_child(part)
	root.free()
	part.position = Vector3.ZERO
	var holder := Node3D.new()
	holder.add_child(part)
	return holder

static var glass_mat: ShaderMaterial

## Fensterglas: fast klar, mit zwei schrägen Lichtstreifen, und von der Seite gesehen spiegelt es
static func glass() -> ShaderMaterial:
	if glass_mat == null:
		glass_mat = ShaderMaterial.new()
		glass_mat.shader = Shader.new()
		glass_mat.shader.code = """
shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
varying vec2 at;
void vertex() { at = VERTEX.xy; }
void fragment() {
	float side = pow(clamp(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 3.0);
	float d = at.x + at.y * 0.8;
	float streak = smoothstep(0.95, 1.0, d) * (1.0 - smoothstep(1.17, 1.22, d)) + smoothstep(1.29, 1.32, d) * (1.0 - smoothstep(1.38, 1.41, d));
	ALBEDO = vec3(0.78, 0.9, 0.95);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	ALPHA = clamp(0.1 + side * 0.5 + streak * 0.1, 0.0, 0.7);
}
"""
	return glass_mat

static var red_mat: StandardMaterial3D

static func item_model(item: String) -> Node3D:
	var d: Dictionary = ITEMS[item]
	var m := MapSheet.model() if item == "map" else Crate.brine_model() if item=="brine_barrel" else Crate.stove_model() if item=="cabin_stove" else _leather() if item=="leather" else scene(d.model)
	if d.has("red"):
		if red_mat == null:
			red_mat = m.find_children("*", "MeshInstance3D", true, false)[0].mesh.surface_get_material(0).duplicate()
			red_mat.albedo_color = Color(1.9, 0.55, 0.3)
			red_mat.roughness = 0.5
			red_mat.emission_enabled = true
			red_mat.emission = Color(0.16, 0.03, 0.0)
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = red_mat
	if d.has("water"):
		m.add_child(_puddle())
	if item == "cartridge":   # vorn steckt die Kugel in der Hülse
		var ball := scene("bullet")
		ball.position.y = 0.228
		m.add_child(ball)
	if d.has("mud"):   # Erde und Lehm tragen die Lehmtextur
		var mud := Stonework.material("clay").duplicate() as StandardMaterial3D
		mud.albedo_color = d.mud
		mud.uv1_triplanar = true
		mud.uv1_scale = Vector3.ONE * 2.5
		mud.normal_scale = 2.0
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = mud
	if d.has("tint"):
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var mat: BaseMaterial3D = mi.mesh.surface_get_material(i).duplicate()
				mat.albedo_color = d.tint
				mi.set_surface_override_material(i, mat)
	m.scale = Vector3.ONE * d.get("zoom", 1.0)
	return m

## Wasser im Eimer
static func _puddle() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.set_meta("cel_keep", true)
	var c := CylinderMesh.new()
	c.top_radius = 0.148
	c.bottom_radius = 0.12
	c.height = 0.05
	c.radial_segments = 24
	var w := StandardMaterial3D.new()
	w.albedo_color = Color(0.16, 0.42, 0.5)
	w.roughness = 0.08
	w.metallic_specular = 0.8
	c.material = w
	mi.mesh = c
	mi.position.y = 0.235
	return mi

## Woraus ein Bauteil besteht, zum Beispiel „Holz“
static func stuff(type: String) -> String:
	return ITEMS[THINGS[type].cost.keys()[0]].name

static func cost_text(cost: Dictionary, have := {}) -> String:
	var p := []
	for k in cost:
		p.append("%d/%d %s" % [have.get(k, 0), cost[k], ITEMS[k].name] if not have.is_empty() else "%d %s" % [cost[k], ITEMS[k].name])
	return ", ".join(p)

static func _grapple() -> Node3D:
	var root := Node3D.new()
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(.23,.25,.26)
	iron.metallic = .7
	iron.roughness = .55
	var rod := func(a: Vector3,b: Vector3,r: float,tip: float):
		var node := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = r
		mesh.top_radius = tip
		mesh.height = a.distance_to(b)
		mesh.radial_segments = 8
		node.mesh = mesh
		node.material_override = iron
		root.add_child(node)
		node.position = (a+b)*.5
		node.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	rod.call(Vector3(0,-.32,0),Vector3(0,.35,0),.035,.035)
	for i in 3:
		var angle := float(i)*TAU/3
		var dir := Vector3(cos(angle),0,sin(angle))
		rod.call(Vector3(0,-.27,0),dir*.22+Vector3.DOWN*.34,.045,.04)
		rod.call(dir*.22+Vector3.DOWN*.34,dir*.31+Vector3.DOWN*.12,.04,.027)
		rod.call(dir*.31+Vector3.DOWN*.12,dir*.26+Vector3.UP*.1,.027,.004)
	var loop := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = .038
	torus.outer_radius = .075
	loop.mesh = torus
	loop.rotation.x = PI/2
	loop.position.y = .40
	loop.material_override = iron
	root.add_child(loop)
	return root

static func _leather()->Node3D:
	var root:=Node3D.new()
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("#835333")
	mat.roughness=.95
	var mesh:=MeshInstance3D.new()
	var b:=BoxMesh.new()
	b.size=Vector3(.32,.08,.23)
	b.material=mat
	mesh.mesh=b
	mesh.rotation.z=.12
	root.add_child(mesh)
	for z in [-.11,.11]:
		var roll:=MeshInstance3D.new()
		var cylinder:=CylinderMesh.new()
		cylinder.top_radius=.055
		cylinder.bottom_radius=.055
		cylinder.height=.32
		cylinder.material=mat
		roll.mesh=cylinder
		roll.rotation.z=PI/2
		roll.position=Vector3(0,.03,z)
		root.add_child(roll)
	return root
