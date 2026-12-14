extends RigidBody3D

@export var velocidade_maxima_abertura: float = 3 # rad/s (quanto menor, mais pesada parece)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	state.angular_velocity.y = clampf(
		state.angular_velocity.y,
		-velocidade_maxima_abertura,
		velocidade_maxima_abertura
	)
