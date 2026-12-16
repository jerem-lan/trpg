class_name EffectsController
extends Node3D
## Effets visuels ponctuels (particules) : tir, impact, poussière, poison, soin, mort...
## Pur visuel : le BattleManager demande un effet par un signal, rien ici ne touche aux règles.
## Chaque effet est un CPUParticles3D à usage unique, supprimé tout seul une fois terminé.

## Réglages de chaque effet. gravity > 0 : les particules montent ; < 0 : elles retombent.
## shake : secousse de caméra associée (0 = aucune).
const PRESETS: Dictionary = {
	&"muzzle": {"amount": 8, "lifetime": 0.18, "color": Color(1.0, 0.85, 0.4),
			"speed_min": 1.5, "speed_max": 3.5, "gravity": 0.0, "spread": 45.0, "size": 0.12, "shake": 0.0},
	&"impact": {"amount": 14, "lifetime": 0.35, "color": Color(1.0, 0.45, 0.25),
			"speed_min": 1.5, "speed_max": 3.5, "gravity": -6.0, "spread": 80.0, "size": 0.1, "shake": 0.08},
	&"miss": {"amount": 6, "lifetime": 0.4, "color": Color(0.75, 0.75, 0.7),
			"speed_min": 0.6, "speed_max": 1.4, "gravity": -2.0, "spread": 70.0, "size": 0.12, "shake": 0.0},
	&"poison": {"amount": 18, "lifetime": 0.9, "color": Color(0.5, 0.9, 0.25),
			"speed_min": 0.3, "speed_max": 0.9, "gravity": 0.8, "spread": 60.0, "size": 0.2, "shake": 0.0},
	&"dust": {"amount": 12, "lifetime": 0.6, "color": Color(0.7, 0.6, 0.45),
			"speed_min": 0.5, "speed_max": 1.6, "gravity": -0.5, "spread": 85.0, "size": 0.22, "shake": 0.0},
	&"heal": {"amount": 12, "lifetime": 0.8, "color": Color(0.5, 1.0, 0.65),
			"speed_min": 0.4, "speed_max": 1.0, "gravity": 1.2, "spread": 50.0, "size": 0.1, "shake": 0.0},
	&"death": {"amount": 22, "lifetime": 0.7, "color": Color(0.8, 0.45, 0.35),
			"speed_min": 1.0, "speed_max": 2.6, "gravity": -3.0, "spread": 90.0, "size": 0.22, "shake": 0.1},
	&"crash": {"amount": 28, "lifetime": 0.6, "color": Color(0.85, 0.8, 0.65),
			"speed_min": 2.0, "speed_max": 5.0, "gravity": -5.0, "spread": 85.0, "size": 0.2, "shake": 0.3},
}

var _mesh: SphereMesh = null


## Force de la secousse de caméra associée à un effet (0 si aucune).
static func get_shake(kind: StringName) -> float:
	var preset: Dictionary = PRESETS.get(kind, {})
	return preset.get("shake", 0.0)


func _ready() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mesh = SphereMesh.new()
	_mesh.radius = 0.5
	_mesh.height = 1.0
	_mesh.radial_segments = 6
	_mesh.rings = 3
	_mesh.material = material


func play(kind: StringName, world_position: Vector3) -> void:
	if not PRESETS.has(kind) or _mesh == null:
		return
	var preset: Dictionary = PRESETS[kind]
	var color: Color = preset["color"]
	var lifetime: float = preset["lifetime"]
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, color)
	gradient.set_color(1, Color(color.r, color.g, color.b, 0.0))

	var particles: CPUParticles3D = CPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.amount = preset["amount"]
	particles.lifetime = lifetime
	particles.local_coords = false
	particles.mesh = _mesh
	particles.direction = Vector3.UP
	particles.spread = preset["spread"]
	particles.initial_velocity_min = preset["speed_min"]
	particles.initial_velocity_max = preset["speed_max"]
	var gravity: float = preset["gravity"]
	particles.gravity = Vector3(0.0, gravity, 0.0)
	var size: float = preset["size"]
	particles.scale_amount_min = size * 0.6
	particles.scale_amount_max = size
	particles.color_ramp = gradient
	add_child(particles)
	particles.global_position = world_position
	particles.emitting = true
	get_tree().create_timer(lifetime + 0.3).timeout.connect(particles.queue_free)
