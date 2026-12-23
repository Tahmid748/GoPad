extends Label

var coins = 0

func add_coin():
	coins += 1
	text = "Coins: %d" % coins
