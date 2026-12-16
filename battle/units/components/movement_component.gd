class_name MovementComponent
extends Node
## Déplacement d'une unité : la logique (grille, case occupée) est immédiate,
## l'animation visuelle suit le chemin ensuite (en 3D : déplacement + orientation).

const STEP_DURATION: float = 0.14
const CHARGE_STEP_DURATION: float = 0.06
const LEAP_DURATION: float = 0.45
const LEAP_ARC_HEIGHT: float = 1.4

@onready var _unit: BattleUnit = get_parent() as BattleUnit


## Cases atteignables avec un déplacement complet (coût 1 par case).
func get_reachable_cells() -> Dictionary[Vector2i, int]:
	return _unit.grid.get_reachable_cells(_unit.cell, _unit.get_move_range())


## Suit `path` (case de départ incluse). Coroutine : à utiliser avec `await`.
func move_along(path: Array[Vector2i], step_duration: float = STEP_DURATION) -> void:
	if path.size() < 2:
		return
	var destination: Vector2i = path[path.size() - 1]
	_unit.grid.move_occupant(_unit.cell, destination)
	_unit.cell = destination
	_unit.set_moving(true)
	var tween: Tween = create_tween()
	for i: int in range(1, path.size()):
		var step: Vector2 = Vector2(path[i] - path[i - 1])
		tween.tween_callback(_unit.face_direction.bind(step))
		tween.tween_property(
				_unit, "global_position", _unit.grid.cell_to_world(path[i]), step_duration)
	await tween.finished
	_unit.set_moving(false)


## Bond : la logique est immédiate, l'animation suit un arc. Coroutine : utiliser avec `await`.
func leap_to(destination: Vector2i) -> void:
	var start_position: Vector3 = _unit.global_position
	var end_position: Vector3 = _unit.grid.cell_to_world(destination)
	_unit.face_cell(destination)
	_unit.play_animation(&"jump")
	_unit.grid.move_occupant(_unit.cell, destination)
	_unit.cell = destination
	var tween: Tween = create_tween()
	tween.tween_method(_apply_leap_step.bind(start_position, end_position), 0.0, 1.0, LEAP_DURATION)
	await tween.finished


func _apply_leap_step(progress: float, from_position: Vector3, to_position: Vector3) -> void:
	var point: Vector3 = from_position.lerp(to_position, progress)
	point.y += sin(progress * PI) * LEAP_ARC_HEIGHT
	_unit.global_position = point
