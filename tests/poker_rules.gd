extends Node
func _ready()->void:
	# Suit groups: clubs 0..12, diamonds 13..25, hearts 26..38, spades 39..51.
	assert(Poker.evaluate([8,9,10,11,12,13,28])==[8,14])
	assert(Poker.evaluate([0,1,2,3,12,26,40])==[8,5])
	assert(Poker.evaluate([12,25,38,51,11,24,0])==[7,14,13])
	assert(Poker.evaluate([12,25,38,11,24,37,0])==[6,14,13])
	assert(Poker.evaluate([0,2,5,7,12,13,25])[0]==5)
	assert(Poker.evaluate([0,14,28,42,12,20,33])==[4,5])
	assert(Poker.evaluate([12,25,38,7,17,29,1])==[3,14,9,6])
	assert(Poker.evaluate([12,25,11,24,10,23,0])==[2,14,13,12])
	assert(Poker.evaluate([12,25,11,36,7,17,2])==[1,14,13,12,9])
	assert(Poker.better([1,14,13,12,9],[1,14,13,12,8]))
	assert(not Poker.better([8,14],[8,14]))
	print("POKER RULES: all hand categories, wheel, kickers and ties passed")
	get_tree().quit()
