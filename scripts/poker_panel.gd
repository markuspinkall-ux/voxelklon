class_name PokerPanel
extends PanelContainer
## The actual tavern and the other 3D characters remain visible above this panel.
var hud:Hud
var layout:VBoxContainer
var title_label:Label
var status:Label
var timer:Label
var players_row:HBoxContainer
var cards_row:HBoxContainer
var controls:HBoxContainer
var stake:SpinBox
var deadline:=0.0
var state:={}
var last_stake:=5

func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal=Control.GROW_DIRECTION_BOTH
	grow_vertical=Control.GROW_DIRECTION_BEGIN
	offset_left=-355
	offset_right=355
	offset_top=-255
	offset_bottom=-18
	add_theme_stylebox_override("panel",Style.edged(Color(.035,.12,.095,.96),Color("#c79b54")))
	layout=VBoxContainer.new()
	layout.add_theme_constant_override("separation",7)
	add_child(layout)
	title_label=Style.label("PIRATES BAR  ·  TEXAS HOLD’EM",22,Style.GLOW)
	title_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title_label)
	players_row=HBoxContainer.new()
	players_row.alignment=BoxContainer.ALIGNMENT_CENTER
	layout.add_child(players_row)
	cards_row=HBoxContainer.new()
	cards_row.alignment=BoxContainer.ALIGNMENT_CENTER
	layout.add_child(cards_row)
	status=Style.label("",16)
	status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(status)
	timer=Style.label("",15,Style.MUTED)
	timer.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(timer)
	controls=HBoxContainer.new()
	controls.alignment=BoxContainer.ALIGNMENT_CENTER
	layout.add_child(controls)
	visible=false

func _clear(node:Node)->void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _btn(text:String,fn:Callable,primary:=false)->Button:
	var b:=Style.button(text,fn,primary)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	controls.add_child(b)
	return b

func _cards(cards:Array,count:int)->void:
	for i in count:
		var c:int=cards[i] if i<cards.size() else -1
		var cell:=PanelContainer.new()
		cell.custom_minimum_size=Vector2(45,62)
		cell.add_theme_stylebox_override("panel",Style.box(Color("#ded3b6") if c>=0 else Color("#284e43"),5,4))
		var text:=Style.label(Poker.card_text(c),22,Color("#a5262e") if c>=0 and int(c/13) in [1,2] else (Color("#26251e") if c>=0 else Style.GLOW))
		text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		cell.add_child(text)
		cards_row.add_child(cell)

func update_view(info:Dictionary)->void:
	if info==state:return
	state=info.duplicate(true)
	visible=not info.is_empty()
	if not visible:return
	var g:=hud.game
	var me:=g.me
	_clear(players_row)
	_clear(cards_row)
	_clear(controls)
	var phase:String=info.phase
	deadline=Time.get_ticks_msec()/1000.0+float(info.get("until",0))
	for user in info.players:
		var id:int=user.id
		var name_:String=user.name+(" (du)" if id==me else "")
		if id in info.get("folded",[]):name_+=" · raus"
		if info.get("turn",0)==id:name_="▶ "+name_
		if phase=="invite":name_+=" ✓" if id in info.yes else " …"
		if info.get("paid",{}).has(id):name_+="\n%d Gold"%info.paid[id]
		if info.get("revealed",{}).has(id):
			name_+="\n"+ " ".join(info.revealed[id].map(Poker.card_text))
		var b:=Style.button(name_,func():_look_at(id))
		b.custom_minimum_size.x=125
		players_row.add_child(b)
	if phase=="lobby":
		status.text="%d/4 Plätze · Dein Gold: %d · Einsatz pro Spieler wählen"%[info.players.size(),info.balance]
		stake=SpinBox.new()
		stake.min_value=1
		stake.max_value=Poker.MAX_STAKE
		stake.value=last_stake
		stake.custom_minimum_size.x=108
		stake.value_changed.connect(func(v):last_stake=int(v))
		controls.add_child(stake)
		_btn("Einladen",func():g.srv_poker_invite.rpc_id(1,int(stake.value)),true).disabled=info.players.size()<2
		_btn("Gold abholen",func():g.srv_poker_collect.rpc_id(1))
	elif phase=="invite":
		status.text="Einladung: %d Gold pro Spieler · Dein Gold: %d"%[info.stake,info.balance]
		var accepted:bool=me in info.yes
		_btn("Angenommen" if accepted else "Annehmen",func():g.srv_poker_answer.rpc_id(1,info.round,true),true).disabled=accepted
		_btn("Ablehnen",func():g.srv_poker_answer.rpc_id(1,info.round,false))
	elif phase=="play":
		_cards(info.board,5)
		var gap:=Control.new()
		gap.custom_minimum_size.x=22
		cards_row.add_child(gap)
		_cards(info.cards,2)
		status.text="%s  ·  Pot %d Gold  ·  Dein Gold %d\n%s"%[["Preflop","Flop","Turn","River"][info.street],info.pot,info.balance,"Du bist dran" if info.turn==me else "Du wartest auf die anderen."]
		var turn:bool=info.turn==me
		_btn("Check" if info.call==0 else "Mitgehen (%d)"%info.call,func():g.srv_poker_act.rpc_id(1,info.round,info.turn_no,"call"),true).disabled=not turn
		_btn("Erhöhen (+%d)"%info.stake,func():g.srv_poker_act.rpc_id(1,info.round,info.turn_no,"raise")).disabled=not turn or not info.raise
		_btn("Aufgeben",func():g.srv_poker_leave.rpc_id(1))
	elif phase=="result":
		_cards(info.board,5)
		status.text="%s\nPot: %d Gold · Dein Gold: %d"%( [info.text,info.pot,info.balance] )
	if phase!="play":_btn("Aufstehen",func():g.srv_poker_leave.rpc_id(1))
	_look_at(me)
	call_deferred("_fit")

func _fit()->void:
	if not visible:return
	offset_top=-18.0-get_combined_minimum_size().y
	offset_bottom=-18.0

func _look_at(id:int)->void:
	var p:=hud._me()
	if p==null or p.tavern_seat.is_empty():return
	if id==hud.game.me or not hud.game.poker_seats.has(id):
		p.rotation.y=hud.game.poker.face(p.tavern_seat[0],p.tavern_seat[1])
		p.pitch=-.16
	else:
		var t:Array=hud.game.poker_seats[id]
		var delta:=hud.game.poker.seat_at(t[0],t[1])-p.position
		p.rotation.y=atan2(-delta.x,-delta.z)
		p.pitch=0.0

func _process(_dt:float)->void:
	if not visible:return
	var phase:String=state.get("phase","")
	timer.text="Noch %d s"%ceili(maxf(0,deadline-Time.get_ticks_msec()/1000.0)) if phase in ["invite","play"] else ("Die Runde ist beendet." if phase=="result" else "Mitspieler anklicken, um sie anzuschauen.")
