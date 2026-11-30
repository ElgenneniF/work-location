extends XRController3D

signal gatilho_pressionado
signal gatilho_solto
signal grip_pressionado
signal grip_solto

@export var eh_mao_direita: bool = true
@export var corpo_jogador: PhysicsBody3D # Arraste o nó Player (CharacterBody3D) aqui, ou ele acha sozinho

var em_modo_vr: bool = false
var distancia_pc: float = 0.65
var camera_ref: Camera3D

var area_deteccao: Area3D
var objeto_segurado: RigidBody3D = null
var pai_original: Node = null
var layer_original: int = 1
var mask_original: int = 1

var posicao_anterior: Vector3 = Vector3.ZERO
var velocidade_mao: Vector3 = Vector3.ZERO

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
	
	grip_pressionado.connect(_tentar_pegar)
	grip_solto.connect(_soltar_objeto)
	
	if em_modo_vr:
		button_pressed.connect(_on_vr_button_pressed)
		button_released.connect(_on_vr_button_released)
	else:
		camera_ref = get_parent().get_node_or_null("XRCamera3D")

func _process(delta: float) -> void:
	if not em_modo_vr and camera_ref:
		var lado: float = 0.25 if eh_mao_direita else -0.25
		var offset: Vector3 = Vector3(lado, -0.22, -distancia_pc)
		global_transform = camera_ref.global_transform.translated_local(offset)
	
	if delta > 0.0:
		velocidade_mao = (global_position - posicao_anterior) / delta
	posicao_anterior = global_position

func _tentar_pegar() -> void:
	if objeto_segurado or not area_deteccao:
		return
	
	for corpo: Node3D in area_deteccao.get_overlapping_bodies():
		if corpo is RigidBody3D:
			objeto_segurado = corpo
			pai_original = objeto_segurado.get_parent()
			layer_original = objeto_segurado.collision_layer
			mask_original = objeto_segurado.collision_mask
			
			# Mantém colisão APENAS com o cenário (Camada 1) para detectar batidas na mesa/parede
			objeto_segurado.collision_layer = 0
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
	
	# Restaura camadas e física
	obj.collision_layer = layer_original
	obj.collision_mask = mask_original
	obj.freeze = false
	obj.linear_velocity = velocidade_mao * 1.2
	
	if "esta_segurado" in obj:
		obj.esta_segurado = false
	
	# Remove a exceção de colisão com o jogador após 0.25s (tempo do objeto sair de perto do corpo)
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
		if eh_mao_direita and event.keycode == KEY_E:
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
