extends RefCounted
## One-time migration: the old "gold" statistic counted lifetime finds, not
## the spendable balance. Only actual coins and unpaid poker credit are moved.
static func drain(slots: Array) -> int:
	var total := 0
	for i in slots.size():
		var s = slots[i]
		if s is Array and s.size() >= 2 and s[0] == "gold":
			total += maxi(0, int(s[1]))
			slots[i] = null
	return total

static func migrate(d: Dictionary) -> void:
	if int(d.get("wallet_version",0)) >= 2:
		return
	var players: Dictionary = d.get("known", {})
	var members := {}
	for pid in players:
		var s: Dictionary = players[pid]
		s.wallet = int(s.get("wallet", 0)) + drain(s.get("slots", [])) + int(s.get("poker_credit", 0))
		s.erase("poker_credit")
		var crew := int(s.get("crew", 0))
		if crew > 0:
			if not members.has(crew):
				members[crew] = []
			members[crew].append(pid)
	for ids: Array in members.values():
		ids.sort() # repeatable remainder distribution
	var totals := {}
	var lists: Array = [d.get("things", [])] + d.get("isles", {}).values().map(func(e): return e.get("things", []))
	var next_id := 1
	for list in lists:
		for record in list:
			next_id = maxi(next_id, int(record[0]) + 1)
	for list in lists:
		var drops := []
		for record in list:
			if record.size() < 8:
				continue
			var crew := int(record[7])
			var n := 0
			if record[1] in ["box", "brine_barrel"] and record[6] is Array:
				n = drain(record[6])
			elif record[1] == "ship" and record[6] is Dictionary:
				n = drain(record[6].get("store", []))
				for box in record[6].get("boxes", []):
					n += drain(box[3])
			elif record[1] == "admin_chest" and record[6] is Dictionary:
				var contents: Dictionary = record[6].get("contents", {})
				record[6].gold_reward = int(record[6].get("gold_reward", 0)) + int(contents.get("gold", 0))
				contents.erase("gold")
			if n <= 0:
				continue
			if members.has(crew):
				totals[crew] = int(totals.get(crew, 0)) + n
			else:
				# Unknown owner: keep a collectible world find, not a stored item.
				# The first finder shares it with their crew.
				drops.append([next_id,"p_gold",record[2]+Vector3(0.7,0.2,0),record[3],float(n),0,null,0])
				next_id += 1
		list.append_array(drops)
	for crew in totals:
		var ids: Array = members[crew]
		var total := int(totals[crew])
		var share := total / ids.size()
		var remainder := total % ids.size()
		for i in ids.size():
			players[ids[i]].wallet += share + int(i < remainder)
	d.wallet_version = 2
