extends StaticBody3D

@export_group("Áudio da Superfície")
@export var arquivo_audio: AudioStream
@export_range(-20.0, 12.0) var volume_min_db: float = -4.0
@export_range(-20.0, 12.0) var volume_max_db: float = 4.0
@export var variar_pitch: bool = true

@export_group("Sensibilidade e Sonar")
@export var velocidade_minima: float = 0.45
@export var velocidade_maxima: float = 4.5
@export_range(0.0, 1.0) var tom_material: float = 0.4
@export var alcance_minimo_som: float = 4.0
@export var alcance_maximo_som: float = 14.0
@export var cooldown: float = 0.15

var gerenciador: Node
var player_3d: AudioStreamPlayer3D
var area_sensor: Area3D
var tempo_desde_ultimo_som: float = 0.0

func _ready() -> void:
	gerenciador = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not gerenciador and get_tree().current_scene:
		gerenciador = get_tree().current_scene.find_child("GerenciadorSonar", true, false)

	_configurar_audio()
	_configurar_sensor_arremesso()

func _process(delta: float) -> void:
	tempo_desde_ultimo_som += delta

func _configurar_audio() -> void:
	player_3d = get_node_or_null("AudioStreamPlayer3D") as AudioStreamPlayer3D
	if not player_3d:
		player_3d = AudioStreamPlayer3D.new()
		player_3d.name = "AudioStreamPlayer3D"
		add_child(player_3d)

	player_3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
	player_3d.unit_size = 4.0
	player_3d.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED

	if arquivo_audio:
		player_3d.stream = arquivo_audio

func _configurar_sensor_arremesso() -> void:
	for filho: Node in get_children():
		if filho is Area3D:
			area_sensor = filho
			break

	if not area_sensor:
		area_sensor = Area3D.new()
		area_sensor.name = "SensorArremessoAuto"
		add_child(area_sensor)

		for filho: Node in get_children():
			if filho is CollisionShape3D and not filho.disabled and filho.shape:
				# Ignora ConcavePolygonShape3D aqui (objetos na mão usam intersect_shape direto)
				if filho.shape is ConcavePolygonShape3D:
					continue
				var col_sensor := CollisionShape3D.new()
				col_sensor.transform = filho.transform
				col_sensor.shape = _criar_shape_expandido(filho.shape)
				if filho.shape is ConvexPolygonShape3D:
					col_sensor.scale = filho.scale * 1.03
				area_sensor.add_child(col_sensor)

	area_sensor.collision_layer = 0
	area_sensor.collision_mask = 1
	area_sensor.monitoring = true
	area_sensor.monitorable = false

	if not area_sensor.body_entered.is_connected(_on_body_entered):
		area_sensor.body_entered.connect(_on_body_entered)

func _criar_shape_expandido(shape_original: Shape3D) -> Shape3D:
	var copia: Shape3D = shape_original.duplicate()
	if copia is BoxShape3D:
		copia.size += Vector3(0.05, 0.05, 0.05)
	elif copia is SphereShape3D:
		copia.radius += 0.025
	elif copia is CapsuleShape3D or copia is CylinderShape3D:
		copia.radius += 0.025
		copia.height += 0.05
	return copia

func _on_body_entered(body: Node3D) -> void:
	if not (body is RigidBody3D) or body.freeze:
		return
	var vel: float = body.linear_velocity.length()
	if "velocidade_real" in body:
		vel = maxf(vel, body.velocidade_real)
	registrar_batida(body, vel, body.global_position)

func registrar_batida(_objeto: Node3D, velocidade_impacto: float, ponto_impacto: Vector3) -> void:
	if tempo_desde_ultimo_som < cooldown:
		return
	if velocidade_impacto < velocidade_minima:
		return

	tempo_desde_ultimo_som = 0.0
	var intensidade: float = clampf(
		inverse_lerp(velocidade_minima, velocidade_maxima, velocidade_impacto),
		0.3,
		1.0
	)
	var raio_onda: float = lerpf(alcance_minimo_som, alcance_maximo_som, intensidade)

	if gerenciador and gerenciador.has_method("emitir_pulso_sonoro"):
		gerenciador.emitir_pulso_sonoro(ponto_impacto, intensidade, tom_material)

	if player_3d and player_3d.stream:
		player_3d.stop()
		player_3d.global_position = ponto_impacto
		player_3d.max_distance = raio_onda
		player_3d.volume_db = lerpf(volume_min_db, volume_max_db, intensidade)
		player_3d.pitch_scale = randf_range(0.92, 1.08) if variar_pitch else 1.0
		player_3d.play()
