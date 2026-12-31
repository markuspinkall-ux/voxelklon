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
	if d.has("wallet_version"):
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
	for list in [d.get("things", [])] + d.get("isles", {}).values().map(func(e): return e.get("things", [])):
		for record in list:
			if record.size() < 8:
				continue
			var crew := int(record[7])
			if not members.has(crew):
				continue # no known owner; leave retrievable loot intact
			var n := 0
			if record[1] in ["box", "brine_barrel"] and record[6] is Array:
				n = drain(record[6])
			elif record[1] == "ship" and record[6] is Dictionary:
				n = drain(record[6].get("store", []))
				for box in record[6].get("boxes", []):
					n += drain(box[3])
			totals[crew] = int(totals.get(crew, 0)) + n
	for crew in totals:
		var ids: Array = members[crew]
		var total := int(totals[crew])
		var share := total / ids.size()
		var remainder := total % ids.size()
		for i in ids.size():
			players[ids[i]].wallet += share + int(i < remainder)
	d.wallet_version = 1
