extends XRController3D

signal gatilho_pressionado
signal gatilho_solto
signal grip_pressionado
signal grip_solto

@export var eh_mao_direita: bool = true
@export var corpo_jogador: PhysicsBody3D # Arraste o nó Player (CharacterBody3D) aqui, ou ele acha sozinho

@export_group("Palma (Sonar)")
@export var palma_ativa: bool = true
@export var audio_palma: AudioStream # Arraste o .wav (Mono) da palma aqui!
@export var som_palma: AudioStreamPlayer3D # Opcional: criado automaticamente se ficar vazio
@export var outra_mao: XRController3D # Opcional: localizado automaticamente entre os irmãos
@export var distancia_palma: float = 0.15 # Distância em metros para considerar toque das mãos
@export var velocidade_minima_palma: float = 1.0 # Velocidade mínima de aproximação (m/s)
@export var velocidade_maxima_palma: float = 4.5 # Velocidade para força máxima da onda (m/s)
@export_range(0.0, 1.0) var tom_palma: float = 0.85 # Som agudo/estalado no shader
@export var exigir_maos_vazias: bool = true # Impede bater palma segurando objetos

var em_modo_vr: bool = false
var distancia_pc: float = 0.65
var camera_ref: Camera3D

var area_deteccao: Area3D
var objeto_segurado: RigidBody3D = null
var pai_original: Node = null
var layer_original: int = 1
var mask_original: int = 1
var gatilho_segurando: bool = false
var grip_segurando: bool = false

var posicao_anterior: Vector3 = Vector3.ZERO
var velocidade_mao: Vector3 = Vector3.ZERO
var cooldown_batida_mao: float = 0.0

# Controle da palma
var gerenciador_sonar: Node = null
var cooldown_palma: float = 0.0
var pode_bater_palma: bool = true
var animacao_palma_pc: float = 0.0

func _ready() -> void:
	em_modo_vr = XRServer.primary_interface != null and XRServer.primary_interface.is_initialized()
	area_deteccao = get_node_or_null("Area3D")
	posicao_anterior = global_position
	
	# Tenta encontrar o corpo físico do Player automaticamente se não for atribuído
	if not corpo_jogador:
		var candidato: Node = get_parent()
		while candidato:
			if candidato is PhysicsBody3D:
				corpo_jogador = candidato
				break
			candidato = candidato.get_parent()

	# Localiza o GerenciadorSonar da cena
	gerenciador_sonar = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not gerenciador_sonar and get_tree().current_scene:
		gerenciador_sonar = get_tree().current_scene.find_child("GerenciadorSonar", true, false)

	# Apenas a mão direita gerencia a detecção e o áudio da palma para não disparar duas vezes
	if eh_mao_direita:
		_configurar_palma()
	
	# Permite pegar e soltar com QUALQUER UM dos dois gatilhos (frontal ou grip lateral)
	gatilho_pressionado.connect(_on_gatilho_agarrar)
	gatilho_solto.connect(_on_gatilho_soltar)
	grip_pressionado.connect(_on_grip_agarrar)
	grip_solto.connect(_on_grip_soltar)
	
	if em_modo_vr:
		button_pressed.connect(_on_vr_button_pressed)
		button_released.connect(_on_vr_button_released)
	else:
		camera_ref = get_parent().get_node_or_null("XRCamera3D")

func _on_gatilho_agarrar() -> void:
	gatilho_segurando = true
	_tentar_pegar()

func _on_gatilho_soltar() -> void:
	gatilho_segurando = false
	if not grip_segurando:
		_soltar_objeto()

func _on_grip_agarrar() -> void:
	grip_segurando = true
	_tentar_pegar()

func _on_grip_soltar() -> void:
	grip_segurando = false
	if not gatilho_segurando:
		_soltar_objeto()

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
	if animacao_palma_pc > 0.0:
		animacao_palma_pc = maxf(0.0, animacao_palma_pc - delta * 4.5)

	if not em_modo_vr and camera_ref:
		var lado_base: float = 0.25 if eh_mao_direita else -0.25
		var fator_juntar: float = sin(animacao_palma_pc * PI)
		var lado: float = lerpf(lado_base, 0.03 if eh_mao_direita else -0.03, fator_juntar)
		var offset := Vector3(lado, -0.22, -distancia_pc)
		global_transform = camera_ref.global_transform.translated_local(offset)
	
	if delta > 0.0:
		velocidade_mao = (global_position - posicao_anterior) / delta
	posicao_anterior = global_position

	if eh_mao_direita and palma_ativa and em_modo_vr:
		_verificar_palma_vr()

func _verificar_palma_vr() -> void:
	if not is_instance_valid(outra_mao):
		return

	if exigir_maos_vazias:
		var outra_segurando: bool = ("objeto_segurado" in outra_mao) and outra_mao.objeto_segurado != null
		if objeto_segurado != null or outra_segurando:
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

	if em_modo_vr:
		var forca_haptica: float = clampf(intensidade * 0.85, 0.3, 1.0)
		trigger_haptic_pulse("haptic", 180.0, forca_haptica, 0.07, 0.0)
		if is_instance_valid(outra_mao):
			outra_mao.trigger_haptic_pulse("haptic", 180.0, forca_haptica, 0.07, 0.0)

func _physics_process(_delta: float) -> void:
	if objeto_segurado and cooldown_batida_mao <= 0.0:
		_verificar_batida_com_objeto()

func _verificar_batida_com_objeto() -> void:
	var vel: float = velocidade_mao.length()
	if vel < 0.35:
		return

	var col_shape: CollisionShape3D = null
	for filho: Node in objeto_segurado.get_children():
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

	var exclusoes: Array[RID] = [objeto_segurado.get_rid()]
	if corpo_jogador:
		exclusoes.append(corpo_jogador.get_rid())
	params.exclude = exclusoes

	var hits: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(params, 6)
	for hit: Dictionary in hits:
		var alvo: Object = hit.get("collider")
		if not alvo:
			continue

		if alvo.has_method("registrar_batida"):
			alvo.registrar_batida(objeto_segurado, vel, objeto_segurado.global_position)
			cooldown_batida_mao = 0.18
			return

		if alvo is Node:
			var no_atual: Node = alvo as Node
			while no_atual:
				if no_atual.has_method("registrar_batida"):
					no_atual.registrar_batida(objeto_segurado, vel, objeto_segurado.global_position)
					cooldown_batida_mao = 0.25
					return
				no_atual = no_atual.get_parent()

func _tentar_pegar() -> void:
	if objeto_segurado or not area_deteccao:
		return
	
	for corpo: Node3D in area_deteccao.get_overlapping_bodies():
		if corpo.is_in_group("nao_agarrar"):
			continue
		if corpo is RigidBody3D:
			objeto_segurado = corpo
			pai_original = objeto_segurado.get_parent()
			layer_original = objeto_segurado.collision_layer
			mask_original = objeto_segurado.collision_mask
			
			objeto_segurado.collision_layer = 8
			objeto_segurado.collision_mask = 1
			if corpo_jogador:
				objeto_segurado.add_collision_exception_with(corpo_jogador)
			
			if "esta_segurado" in objeto_segurado:
				objeto_segurado.esta_segurado = true
			
			objeto_segurado.freeze = true
			objeto_segurado.reparent(self, true)
			break

func _soltar_objeto() -> void:
	if not objeto_segurado:
		return
	
	var obj: RigidBody3D = objeto_segurado
	objeto_segurado = null
	
	if pai_original:
		obj.reparent(pai_original, true)
	pai_original = null
	
	obj.collision_layer = layer_original
	obj.collision_mask = mask_original
	obj.freeze = false
	obj.linear_velocity = velocidade_mao * 1.2
	
	if "esta_segurado" in obj:
		obj.esta_segurado = false
	
	if corpo_jogador:
		get_tree().create_timer(0.25).timeout.connect(func() -> void:
			if is_instance_valid(obj) and is_instance_valid(corpo_jogador):
				obj.remove_collision_exception_with(corpo_jogador)
		)

func _input(event: InputEvent) -> void:
	if em_modo_vr:
		return
	
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			distancia_pc = clamp(distancia_pc - 0.08, 0.3, 1.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			distancia_pc = clamp(distancia_pc + 0.08, 0.3, 1.5)
		elif eh_mao_direita and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				gatilho_pressionado.emit()
			else:
				gatilho_solto.emit()

	if event is InputEventKey and not event.echo:
		if event.pressed and event.keycode == KEY_C and palma_ativa:
			animacao_palma_pc = 1.0
			if eh_mao_direita and cooldown_palma <= 0.0:
				var ponto_pc: Vector3 = (global_position + outra_mao.global_position) * 0.5 if is_instance_valid(outra_mao) else global_position
				_executar_palma(ponto_pc, 0.85)
		elif eh_mao_direita and event.keycode == KEY_E:
			if event.pressed:
				grip_pressionado.emit()
			else:
				grip_solto.emit()
		elif not eh_mao_direita and event.keycode == KEY_Q:
			if event.pressed:
				grip_pressionado.emit()
			else:
				grip_solto.emit()

func _on_vr_button_pressed(nome_botao: String) -> void:
	if nome_botao == "trigger_click":
		gatilho_pressionado.emit()
	elif nome_botao == "grip_click":
		grip_pressionado.emit()

func _on_vr_button_released(nome_botao: String) -> void:
	if nome_botao == "trigger_click":
		gatilho_solto.emit()
	elif nome_botao == "grip_click":
		grip_solto.emit()
