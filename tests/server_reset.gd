extends "res://tests/kiste.gd"

func _ready()->void:
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g=main.game
	p=g.players[1]
	p.frozen=true
	g.save_path=""
	await wait(.2)
	have({"wood":32,"gold":9,"coconut":3})
	var s:=g._snapshot()
	s.map.pits=PackedByteArray([1,2,3])
	s.map.buried_found={Vector2i(1,2):true}
	s.isles[1]={"things":[[999,"h_floor",Vector3.ZERO,0,1,0,null,1]]}
	s.things.append([9999,"h_floor",Vector3.ZERO,0,1,0,null,1])
	s.crews[1].posts=[9999]
	s.crews[1].also={1:1}
	var before:=s.duplicate(true)
	var d:=Game.ResetWorld.prepare(s)
	check(s==before,"Vorbereitung verändert Ursprung nicht")
	check(d.map.h==s.map.h and not d.map.has("pits") and not d.map.has("buried_found"),"Terrainbasis bleibt, Grabungen und verbrauchte Schatzfundstellen verschwinden")
	check(d.isles.is_empty() and d.things.all(func(t):return t[1] not in ["ship","boat","h_floor"]),"Bauten und Spielerschiffe verschwinden auch auf entfernten Inseln")
	check(d.things.any(func(t):return t[1]=="palm") and d.things.any(func(t):return t[1]=="spring"),"Standardressourcen wiederhergestellt")
	check(d.clock==s.clock and d.world==s.world and d.crews[1].name==s.crews[1].name and d.poker_escrow==s.poker_escrow,"Weltzeit, Bündnis und Pokerwerte erhalten")
	for k in s.known:
		check(d.known[k].slots==s.known[k].slots and d.known[k].gold==s.known[k].gold and d.known[k].wallet==9 and d.known[k].wallet==s.known[k].wallet and d.known[k].name==s.known[k].name,"Charakterinventar, Gold und Name erhalten")
		check(d.known[k].bed==0 and d.known[k].aboard==0,"Entfernte Schlaf- und Schiffsplätze zurückgesetzt")
	var path:="user://reset-test-"+str(Time.get_ticks_usec())+".dat"
	check(Game.ResetWorld.apply(path,s)=="","Reset mit Backup und atomarem Speichern")
	check(not Game.saved(path).is_empty() and Game.saved(path).isles.is_empty(),"Neuer Spielstand lesbar")
	var backup:=""
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with(path.get_file()+".vor-reset-"):
			backup="user://"+f
	check(backup!="" and Game.saved(backup)==s,"Original vollständig gesichert")
	DirAccess.remove_absolute(path)
	if backup!="":DirAccess.remove_absolute(backup)
	print("ERGEBNIS: ",fails," Fehler")
	get_tree().quit(mini(1,fails))
