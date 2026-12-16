class_name BattleState
extends Node
## Classe de base d'un état du combat. Chaque état est un nœud enfant du BattleManager,
## dont le NOM sert de clé (Deploy, Select, Move, Action, EnemyTurn, Result).

## Renseigné par le BattleManager au setup().
var manager: BattleManager


## Appelé à l'entrée dans l'état. `payload` transporte des données de l'état précédent.
func enter(_payload: Dictionary = {}) -> void:
	pass


func exit() -> void:
	pass


## Événements souris (le clavier arrive sous forme de commandes).
func handle_input(_event: InputEvent) -> void:
	pass


## Commandes : &"attack", &"heal", &"end_unit", &"end_turn", &"toggle_threat",
## &"next_unit", &"cancel", &"confirm". Envoyées par le clavier ou les boutons de l'UI.
func handle_command(_command: StringName) -> void:
	pass


func update(_delta: float) -> void:
	pass
