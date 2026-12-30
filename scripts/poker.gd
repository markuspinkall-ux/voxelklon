class_name Poker
extends RefCounted
## Server-only four-seat Texas Hold'em. Fixed raises, no all-in or side pots.
## Cards and balances are never accepted from a client.
const MAX_STAKE:=100
const TURN_TIME:=35.0
const INVITE_TIME:=30.0
const SUITS:=["♣","♦","♥","♠"]
const RANKS:=["2","3","4","5","6","7","8","9","10","J","Q","K","A"]
const HANDS:=["Höchste Karte","Paar","Zwei Paare","Drilling","Straße","Flush","Full House","Vierling","Straight Flush"]
var game:Game
var seats:={} # id -> [table, seat]
var hand:={}
var serial:=0
var result:={}
var result_until:=0.0

static func card_text(card:int)->String:
	return RANKS[card%13]+SUITS[card/13] if card>=0 and card<52 else "▧"

static func _five(cards:Array)->Array:
	var counts:={}
	var ranks:Array=[]
	var flush:=true
	for c in cards:
		var r:int=c%13+2
		counts[r]=counts.get(r,0)+1
		ranks.append(r)
		flush=flush and int(c/13)==int(cards[0]/13)
	ranks.sort()
	ranks.reverse()
	var unique:=counts.keys()
	unique.sort()
	var straight:=0
	if unique.size()==5:
		if unique==[2,3,4,5,14]:straight=5
		elif unique[4]-unique[0]==4:straight=unique[4]
	var groups:=counts.keys()
	groups.sort_custom(func(a,b):return counts[a]>counts[b] or (counts[a]==counts[b] and a>b))
	if flush and straight:return [8,straight]
	if counts[groups[0]]==4:return [7,groups[0],groups[1]]
	if counts[groups[0]]==3 and counts[groups[1]]==2:return [6,groups[0],groups[1]]
	if flush:return [5]+ranks
	if straight:return [4,straight]
	if counts[groups[0]]==3:return [3]+groups
	if counts[groups[0]]==2 and counts[groups[1]]==2:return [2]+groups
	if counts[groups[0]]==2:return [1]+groups
	return [0]+ranks

static func better(a:Array,b:Array)->bool:
	for i in mini(a.size(),b.size()):
		if a[i]!=b[i]:return a[i]>b[i]
	return a.size()>b.size()

static func evaluate(cards:Array)->Array:
	var best:Array=[]
	for i in cards.size():
		for j in range(i+1,cards.size()):
			for k in range(j+1,cards.size()):
				for l in range(k+1,cards.size()):
					for m in range(l+1,cards.size()):
						var v:=_five([cards[i],cards[j],cards[k],cards[l],cards[m]])
						if better(v,best):best=v
	return best

func now()->float:return Time.get_ticks_msec()/1000.0
func harbor()->Terrain:return game.isles.back()
func table_thing(table:int)->Thing:
	return game.bar_tables.get(table)
func center(table:int)->Vector3:
	var t:=table_thing(table)
	if t:return t.position
	# Only used before the island's native pieces have streamed in.
	var q:Vector2=PiratesHarbor.POKER if table==4 else PiratesHarbor.TABLES[clampi(table,0,3)]
	return Vector3(harbor().mid.x+q.x,3.22,harbor().mid.y+q.y)
func seat_at(table:int,seat:int)->Vector3:
	var t:=table_thing(table)
	var s:Vector2=PiratesHarbor.SEATS[seat]
	return center(table)+Vector3(s.x,0,s.y).rotated(Vector3.UP,t.rotation.y if t else 0.0)
func face(table:int,seat:int)->float:
	var offset:=seat_at(table,seat)-center(table)
	return atan2(offset.x,offset.z)
func nearby(pos:Vector3)->int:
	if game.isles.is_empty() or not harbor().form.has("harbor") or harbor().state!=Terrain.AWAKE or not game.neutral_at(pos):return -1
	var closest:=-1
	var dist:=2.35
	for o in game.bar_tables.values():
		var d:=pos.distance_to(o.position)
		if d<dist:
			dist=d
			closest=int(o.data.slot)
	return closest
func seated(id:int)->bool:return seats.has(id)
func _table_ids()->Array:
	var ids:=seats.keys().filter(func(id):return seats[id][0]==4)
	ids.sort_custom(func(a,b):return seats[a][1]<seats[b][1])
	return ids
func _balance(id:int)->int:
	return game.stats[id].inv.count("gold")+int(game.stats[id].get("poker_credit",0))
func _take(id:int,n:int)->void:
	var s:Dictionary=game.stats[id]
	var credit:=mini(n,s.get("poker_credit",0))
	s.poker_credit=int(s.get("poker_credit",0))-credit
	s.inv.take("gold",n-credit)
	game._send_inv(id)
func _pay(id:int,n:int)->void:
	var s:Dictionary=game.stats[id]
	s.poker_credit=int(s.get("poker_credit",0))+s.inv.add("gold",n)
	game._send_inv(id)
func escrow()->Dictionary:
	var out:={}
	if hand.get("phase","")!="play":return out
	for id in hand.paid:
		if game.stats.has(id):
			out[game.stats[id].pid]=hand.paid[id]
		elif hand.pids.has(id):
			out[hand.pids[id]]=hand.paid[id]
	return out

func sit(id:int,table:int,seat:int=-1)->void:
	if seats.has(id) or table<0 or table>15 or nearby(game.players[id].net_pos)!=table:return
	if game.aboard(id) or game.boat_of(id) or game.stats[id].get("admin_flight",false) or game.stats[id].get("admin_mode",false):return
	if table==4 and (not hand.is_empty() or not result.is_empty()):return
	var occupied:=seats.values().filter(func(s):return s[0]==table).map(func(s):return s[1])
	if seat<0:
		var dist:=INF
		for i in 4:
			var d:float=game.players[id].net_pos.distance_to(seat_at(table,i))
			if i not in occupied and d<dist:
				dist=d
				seat=i
	if seat<0 or seat>3 or seat in occupied:return
	seats[id]=[table,seat]
	game.stats[id].inv.close()
	game._send_inv(id)
	game._put(id,seat_at(table,seat))
	game.players[id].net_yaw=face(table,seat)
	_sync_seats()
	_publish()

func leave(id:int,disconnected:=false)->void:
	if not seats.has(id):return
	var s:Array=seats[id]
	seats.erase(id)
	if s[0]==4 and hand.get("phase","")=="invite":
		hand.clear()
	elif s[0]==4 and hand.get("phase","")=="play" and id in hand.ids:
		_fold(id)
	if game.players.has(id):
		var p:=seat_at(s[0],s[1])
		var out:=(p-center(s[0])).normalized()
		if disconnected:game.players[id].net_pos=p+out*.8+Vector3.UP*.1
		else:
			game._put(id,p+out*.8+Vector3.UP*.1)
			game._one(id,"cl_poker_view",[{}])
	_sync_seats()
	_publish()

func invite(id:int,stake:int)->void:
	var ids:=_table_ids()
	if not hand.is_empty() or not result.is_empty() or ids.size()<2 or id not in ids or stake<1 or stake>MAX_STAKE:return
	for p in ids:
		if _balance(p)<stake:
			game._tell(id,"Mindestens ein Mitspieler hat nicht genug Gold.")
			return
	serial+=1
	hand={"round":serial,"phase":"invite","ids":ids,"host":id,"stake":stake,"yes":[id],"until":now()+INVITE_TIME}
	_publish()

func answer(id:int,round_:int,yes:bool)->void:
	if hand.get("phase","")!="invite" or hand.round!=round_ or id not in hand.ids:return
	if not yes:
		hand.clear()
		_publish()
		return
	if id not in hand.yes:hand.yes.append(id)
	if hand.yes.size()==hand.ids.size():_start()
	else:_publish()

func _start()->void:
	var ids:Array=hand.ids.duplicate()
	var ante:int=hand.stake
	var cap:=100000
	for id in ids:
		if not seats.has(id) or not game.stats.has(id) or _balance(id)<ante:
			hand.clear()
			_publish()
			return
		cap=mini(cap,_balance(id))
	var deck:=range(52)
	var crypto:=Crypto.new()
	# Fisher-Yates with rejection sampling, independently of client RNG.
	for i in range(51,0,-1):
		var bound:=i+1
		var r:=int(crypto.generate_random_bytes(2).decode_u16(0))
		while r>=65536-65536%bound:r=int(crypto.generate_random_bytes(2).decode_u16(0))
		var j:=r%bound
		var tmp=deck[i]
		deck[i]=deck[j]
		deck[j]=tmp
	var pockets:={}
	var paid:={}
	var bets:={}
	var pids:={}
	for id in ids:
		pockets[id]=[deck.pop_back(),deck.pop_back()]
		paid[id]=ante
		bets[id]=0
		pids[id]=game.stats[id].pid
		_take(id,ante)
	hand.merge({"phase":"play","pockets":pockets,"pids":pids,"paid":paid,"bets":bets,"deck":deck,"board":[],"folded":[],"street":0,"target":0,"raised":false,"acted":[],"cap":cap,"turn":ids[serial%ids.size()],"until":now()+TURN_TIME,"turn_no":1},true)
	game.save()
	_publish()

func _active()->Array:return hand.ids.filter(func(id):return id not in hand.folded)
func _to_call(id:int)->int:return int(hand.target)-int(hand.bets[id])
func _can_raise(id:int)->bool:
	if hand.raised:return false
	for p in _active():
		var cost:int=hand.target+hand.stake-hand.bets[p]
		if int(hand.paid[p])+cost>int(hand.cap) or not game.stats.has(p) or _balance(p)<cost:return false
	return true

func act(id:int,round_:int,turn_:int,action:String)->void:
	if hand.get("phase","")!="play" or hand.round!=round_ or hand.turn_no!=turn_ or hand.turn!=id:return
	if action=="fold":
		_fold(id)
		return
	if action!="call" and action!="raise":return
	if action=="raise":
		if not _can_raise(id):return
		hand.target+=hand.stake
		hand.raised=true
		hand.acted=[]
	var cost:=_to_call(id)
	if _balance(id)<cost:
		_fold(id)
		return
	_take(id,cost)
	hand.paid[id]+=cost
	hand.bets[id]+=cost
	hand.acted.append(id)
	_advance(id)

func _fold(id:int)->void:
	if id in hand.folded:return
	hand.folded.append(id)
	if _active().size()<=1 or hand.turn==id:
		_advance(id)
	else:
		game.save()
		_publish()

func _advance(after:int)->void:
	var active:=_active()
	if active.size()<=1:
		_finish(active,false)
		return
	if active.all(func(id):return id in hand.acted and hand.bets[id]==hand.target):
		if hand.street==3:
			_finish(active,true)
			return
		hand.street+=1
		for i in 3 if hand.street==1 else 1:hand.board.append(hand.deck.pop_back())
		for id in hand.ids:hand.bets[id]=0
		hand.target=0
		hand.raised=false
		hand.acted=[]
		after=hand.ids[(serial-1)%hand.ids.size()]
	for i in range(1,hand.ids.size()+1):
		var next=hand.ids[(hand.ids.find(after)+i)%hand.ids.size()]
		if next in active and (next not in hand.acted or hand.bets[next]!=hand.target):
			hand.turn=next
			break
	hand.turn_no+=1
	hand.until=now()+TURN_TIME
	game.save()
	_publish()

func _finish(active:Array,show:bool)->void:
	var pot:=0
	for n in hand.paid.values():pot+=int(n)
	var winners:=active.duplicate()
	var names:=[]
	var revealed:={}
	if show:
		winners=[]
		var best:Array=[]
		for id in active:
			var score:=evaluate(hand.pockets[id]+hand.board)
			revealed[id]=hand.pockets[id]
			if better(score,best):
				best=score
				winners=[id]
			elif score==best:winners.append(id)
		for id in winners:names.append(game.roster[id].name)
		result={"text":"%s gewinnt mit %s."%[", ".join(names),HANDS[best[0]]]}
	else:
		for id in winners:names.append(game.roster[id].name)
		result={"text":"%s gewinnt – alle anderen haben aufgegeben."%", ".join(names)}
	if not winners.is_empty():
		for i in winners.size():_pay(winners[i],int(pot/winners.size())+int(i<pot%winners.size()))
	result.merge({"phase":"result","board":hand.board.duplicate(),"pot":pot,"revealed":revealed,"winners":winners})
	hand.clear()
	result_until=now()+7.0
	game.save()
	_publish()

func tick()->void:
	if hand.get("phase","")=="invite" and now()>=hand.until:
		hand.clear()
		_publish()
	elif hand.get("phase","")=="play" and now()>=hand.until:
		_fold(hand.turn)
	if not result.is_empty() and now()>=result_until:
		result.clear()
		for id in _table_ids():leave(id)
	# No sitting in the sea, and no stale/dead participants.
	for id in seats.keys():
		if not game.stats.has(id) or not game.stats[id].alive:leave(id,true)

func _sync_seats()->void:
	game._all("cl_poker_seats",[seats.duplicate(true)])

func _publish()->void:
	for id in _table_ids():
		if not game.stats.has(id):continue
		var view:={"phase":"lobby","balance":_balance(id),"players":_table_ids().map(func(p):return {"id":p,"name":game.roster[p].name,"seat":seats[p][1]})}
		if not result.is_empty():
			view.merge(result,true)
		elif not hand.is_empty():
			view.merge({"phase":hand.phase,"round":hand.round,"stake":hand.stake,"until":maxf(0,hand.until-now())},true)
			if hand.phase=="invite":
				view.merge({"host":hand.host,"yes":hand.yes.duplicate()})
			else:
				var pot:=0
				for n in hand.paid.values():pot+=int(n)
				view.merge({"board":hand.board.duplicate(),"cards":hand.pockets.get(id,[]),"pot":pot,"folded":hand.folded.duplicate(),"paid":hand.paid.duplicate(),"street":hand.street,"turn":hand.turn,"turn_no":hand.turn_no,"call":_to_call(id),"raise":hand.turn==id and _can_raise(id)})
		game._one(id,"cl_poker_view",[view])
