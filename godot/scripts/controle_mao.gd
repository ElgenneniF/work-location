extends XRController3D

signal gatilho_pressionado
signal gatilho_solto
signal grip_pressionado
signal grip_solto

@export var eh_mao_direita: bool = true
@export var corpo_jogador: PhysicsBody3D # Arraste o nó Player (CharacterBody3D) aqui, ou será detetado automaticamente
@export var permitir_agarrar_com_gatilho: bool = true # Permite apanhar objetos tanto com o Grip como com o Trigger

@export_group("Palma (Sonar)")
@export var palma_ativa: bool = true
@export var audio_palma: AudioStream # Arraste o ficheiro .wav (Mono) da palma aqui
@export var som_palma: AudioStreamPlayer3D # Opcional: criado automaticamente se ficar vazio
@export var outra_mao: XRController3D # Opcional: localizado automaticamente entre os irmãos
@export var distancia_palma: float = 0.15 # Distância em metros para considerar o toque das mãos
@export var velocidade_minima_palma: float = 1.0 # Velocidade mínima de aproximação (m/s)
@export var velocidade_maxima_palma: float = 4.5 # Velocidade para força máxima da onda (m/s)
@export_range(0.0, 1.0) var tom_palma: float = 0.85
@export var exigir_maos_vazias: bool = true # Impede bater palmas enquanto segura objetos

var function_pickup: Node = null
var gatilho_segurando: bool = false
var grip_segurando: bool = false

var posicao_anterior: Vector3 = Vector3.ZERO
var velocidade_mao: Vector3 = Vector3.ZERO
var cooldown_batida_mao: float = 0.0

# Controlo da palma
var gerenciador_sonar: Node = null
var cooldown_palma: float = 0.0
var pode_bater_palma: bool = true

func _ready() -> void:
	posicao_anterior = global_position
	function_pickup = get_node_or_null("FunctionPickup")

	# Procura o corpo físico do Player automaticamente caso não tenha sido atribuído
	if not corpo_jogador:
		var candidato: Node = get_parent()
		while candidato:
			if candidato is PhysicsBody3D:
				corpo_jogador = candidato
				break
			candidato = candidato.get_parent()

	# Liga os sinais de apanhar e largar do XR Tools
	if function_pickup:
		if function_pickup.has_signal("has_picked_up"):
			function_pickup.has_picked_up.connect(_on_xrtools_pegou)
		if function_pickup.has_signal("has_dropped"):
			function_pickup.has_dropped.connect(_on_xrtools_soltou)

	# Localiza o GerenciadorSonar na cena
	gerenciador_sonar = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not gerenciador_sonar and get_tree().current_scene:
		gerenciador_sonar = get_tree().current_scene.find_child("GerenciadorSonar", true, false)

	# Apenas a mão direita gere a deteção e o áudio da palma para não disparar duas vezes
	if eh_mao_direita:
		_configurar_palma()

	button_pressed.connect(_on_vr_button_pressed)
	button_released.connect(_on_vr_button_released)

func _on_xrtools_pegou(objeto: Node3D) -> void:
	if not is_instance_valid(objeto):
		return
	if "esta_segurado" in objeto:
		objeto.esta_segurado = true
	if corpo_jogador and objeto is PhysicsBody3D:
		objeto.add_collision_exception_with(corpo_jogador)

func _on_xrtools_soltou(objeto: Node3D) -> void:
	if not is_instance_valid(objeto):
		return
	if "esta_segurado" in objeto:
		objeto.esta_segurado = false
	if corpo_jogador and objeto is PhysicsBody3D:
		get_tree().create_timer(0.25).timeout.connect(func() -> void:
			if is_instance_valid(objeto) and is_instance_valid(corpo_jogador):
				objeto.remove_collision_exception_with(corpo_jogador)
		)

func obter_objeto_segurado() -> Node3D:
	if function_pickup and "picked_up_object" in function_pickup:
		return function_pickup.picked_up_object
	return null

func _configurar_palma() -> void:
	if not outra_mao and get_parent():
		for irmao: Node in get_parent().get_children():
			if irmao is XRController3D and irmao != self:
				outra_mao = irmao as XRController3D
				break

	if not som_palma:
		som_palma = get_node_or_null("SomPalma") as AudioStreamPlayer3D
	if not som_palma:
		som_palma = AudioStreamPlayer3D.new()
		som_palma.name = "SomPalma"
		som_palma.unit_size = 1.5
		som_palma.max_distance = 16.0
		som_palma.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(som_palma)

	if audio_palma:
		som_palma.stream = audio_palma

func _process(delta: float) -> void:
	if cooldown_batida_mao > 0.0:
		cooldown_batida_mao -= delta
	if cooldown_palma > 0.0:
		cooldown_palma -= delta

	if delta > 0.0:
		velocidade_mao = (global_position - posicao_anterior) / delta
	posicao_anterior = global_position

	if eh_mao_direita and palma_ativa:
		_verificar_palma_vr()

func _verificar_palma_vr() -> void:
	if not is_instance_valid(outra_mao):
		return

	if exigir_maos_vazias:
		var outra_segurando: bool = outra_mao.has_method("obter_objeto_segurado") and outra_mao.obter_objeto_segurado() != null
		if obter_objeto_segurado() != null or outra_segurando:
			return

	var vetor_entre_maos: Vector3 = outra_mao.global_position - global_position
	var dist: float = vetor_entre_maos.length()

	if dist > distancia_palma * 1.6:
		pode_bater_palma = true
		return

	if not pode_bater_palma or cooldown_palma > 0.0 or dist > distancia_palma:
		return

	var vel_outra: Vector3 = outra_mao.velocidade_mao if ("velocidade_mao" in outra_mao) else Vector3.ZERO
	var dir_aproximacao: Vector3 = vetor_entre_maos.normalized() if dist > 0.0001 else Vector3.ZERO
	var vel_aproximacao: float = (velocidade_mao - vel_outra).dot(dir_aproximacao)

	if vel_aproximacao >= velocidade_minima_palma:
		var intensidade: float = clampf(
			inverse_lerp(velocidade_minima_palma, velocidade_maxima_palma, vel_aproximacao),
			0.45,
			1.0
		)
		var ponto_palma: Vector3 = (global_position + outra_mao.global_position) * 0.5
		_executar_palma(ponto_palma, intensidade)

func _executar_palma(ponto_mundo: Vector3, intensidade: float) -> void:
	pode_bater_palma = false
	cooldown_palma = 0.25

	if som_palma and som_palma.stream:
		som_palma.global_position = ponto_mundo
		som_palma.stop()
		som_palma.volume_db = lerpf(-8.0, 3.0, intensidade)
		som_palma.pitch_scale = randf_range(0.94, 1.06)
		som_palma.play()

	if gerenciador_sonar and gerenciador_sonar.has_method("emitir_pulso_sonoro"):
		gerenciador_sonar.emitir_pulso_sonoro(ponto_mundo, intensidade, tom_palma, -3)

	var forca_haptica: float = clampf(intensidade * 0.85, 0.3, 1.0)
	trigger_haptic_pulse("haptic", 180.0, forca_haptica, 0.07, 0.0)
	if is_instance_valid(outra_mao):
		outra_mao.trigger_haptic_pulse("haptic", 180.0, forca_haptica, 0.07, 0.0)

func _physics_process(_delta: float) -> void:
	var obj_segurado: Node3D = obter_objeto_segurado()
	if obj_segurado and cooldown_batida_mao <= 0.0:
		_verificar_batida_com_objeto(obj_segurado)

func _verificar_batida_com_objeto(obj_segurado: Node3D) -> void:
	var vel: float = velocidade_mao.length()
	if vel < 0.35:
		return

	var col_shape: CollisionShape3D = null
	for filho: Node in obj_segurado.get_children():
		if filho is CollisionShape3D and not filho.disabled and filho.shape:
			col_shape = filho
			break
	if not col_shape:
		return

	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = col_shape.shape
	params.transform = col_shape.global_transform
	params.collide_with_bodies = true
	params.collide_with_areas = true
	params.collision_mask = 1 | 8

	var exclusoes: Array[RID] = []
	if obj_segurado is CollisionObject3D:
		exclusoes.append(obj_segurado.get_rid())
	if corpo_jogador:
		exclusoes.append(corpo_jogador.get_rid())
	params.exclude = exclusoes

	var hits: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(params, 6)
	for hit: Dictionary in hits:
		var alvo: Object = hit.get("collider")
		if not alvo:
			continue

		if alvo.has_method("registrar_batida"):
			alvo.registrar_batida(obj_segurado, vel, obj_segurado.global_position)
			cooldown_batida_mao = 0.18
			return

		if alvo is Node:
			var no_atual: Node = alvo as Node
			while no_atual:
				if no_atual.has_method("registrar_batida"):
					no_atual.registrar_batida(obj_segurado, vel, obj_segurado.global_position)
					cooldown_batida_mao = 0.25
					return
				no_atual = no_atual.get_parent()

func _on_vr_button_pressed(nome_botao: String) -> void:
	if nome_botao == "trigger_click":
		gatilho_segurando = true
		gatilho_pressionado.emit()
		if permitir_agarrar_com_gatilho and not grip_segurando:
			input_float_changed.emit("grip", 1.0)
	elif nome_botao == "grip_click":
		grip_segurando = true
		grip_pressionado.emit()

func _on_vr_button_released(nome_botao: String) -> void:
	if nome_botao == "trigger_click":
		gatilho_segurando = false
		gatilho_solto.emit()
		if permitir_agarrar_com_gatilho and not grip_segurando:
			input_float_changed.emit("grip", 0.0)
	elif nome_botao == "grip_click":
		grip_segurando = false
		grip_solto.emit()
