extends XRController3D

signal gatilho_pressionado
signal gatilho_solto
signal grip_pressionado
signal grip_solto

@export var eh_mao_direita: bool = true

var em_modo_vr: bool = false
var distancia_pc: float = 0.65
var camera_ref: Camera3D

var area_deteccao: Area3D
var objeto_segurado: RigidBody3D = null
var pai_original: Node = null

var posicao_anterior: Vector3 = Vector3.ZERO
var velocidade_mao: Vector3 = Vector3.ZERO

func _ready() -> void:
	em_modo_vr = XRServer.primary_interface != null and XRServer.primary_interface.is_initialized()
	area_deteccao = get_node_or_null("Area3D")
	posicao_anterior = global_position
	
	# Conecta os sinais de agarrar às funções de pegar e soltar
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
	
	# Calcula a velocidade instantânea da mão para arremessos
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
			
			# Congela a física enquanto estiver na mão e prende como filho da mão
			objeto_segurado.freeze = true
			objeto_segurado.reparent(self, true)
			break

func _soltar_objeto() -> void:
	if not objeto_segurado:
		return
	
	# Devolve o objeto para a cena e reativa a física com a velocidade da mão
	if pai_original:
		objeto_segurado.reparent(pai_original, true)
	
	objeto_segurado.freeze = false
	objeto_segurado.linear_velocity = velocidade_mao * 1.2
	objeto_segurado = null
	pai_original = null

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
