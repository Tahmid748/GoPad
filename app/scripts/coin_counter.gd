extends Label
# Counts the coins. It is in the group "coins", so every coin can reach it.

var coins = 0


func add_coin():
	coins += 1
	text = "Coins: %d" % coins
	if has_node("Sound"):
		$Sound.play()
