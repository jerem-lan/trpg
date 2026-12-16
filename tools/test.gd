extends Node

func _ready() -> void:
	var sniper: UnitData = GameState.data.roster[1]
	print(sniper.display_name, " / ", sniper.class_id)                    # classe "sniper"
	print("Portée : ", GameState.get_effective_stats(sniper).attack_range) # 8
	print("Stock rifle_basic : ", GameState.get_owned_count(&"rifle_basic"),
			" (libres : ", GameState.get_free_count(&"rifle_basic"), ")")   # 2 (libres : 1)
	print("Achat : ", GameState.buy_equipment(&"rifle_basic"))              # true
	print("Équiper un fusil de précision sur l'assaut : ",
			GameState.equip(GameState.data.roster[0].id, &"sniper_rifle"))  # false (classe)
