extends CharacterBody3D

@export var velocidade: float = 10.0
@export var velocidade_vr: float = 2.5
@export var angulo_giro_vr: float = 30.0
@export var sensibilidade_mouse: float = 0.002

var modo_pc: bool = false
var pode_girar_vr: bool = true

@onready var camera: XRCamera3D = $XROrigin3D/XRCamera3D
@onready var mao_esquerda: XRController3D = $XROrigin3D/MaoEsquerda
@onready var mao_direita: XRController3D = $XROrigin3D/MaoDireita

func ativar_modo_pc() -> void:
	modo_pc = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.position.y = 1.7

func _unhandled_input(event: InputEvent) -> void:
	if not modo_pc:
		return
		
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * sensibilidade_mouse)
		camera.rotate_x(-event.relative.y * sensibilidade_mouse)
		camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-80), deg_to_rad(80))
		
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_delta: float) -> void:
	if not modo_pc:
		return
		
	# Mantém as mãos acompanhando a visão no modo PC
	mao_esquerda.transform = camera.transform * Transform3D(Basis(), Vector3(-0.3, -0.3, -0.5))
	mao_direita.transform = camera.transform * Transform3D(Basis(), Vector3(0.3, -0.3, -0.5))

func _physics_process(delta: float) -> void:
	# Aplica a gravidade do projeto sempre que o jogador não estiver tocando o chão
	if not is_on_floor():
		velocity += get_gravity() * delta

	if modo_pc:
		var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		var direcao := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
		
		if direcao:
			velocity.x = direcao.x * velocidade
			velocity.z = direcao.z * velocidade
		else:
			velocity.x = move_toward(velocity.x, 0, velocidade)
			velocity.z = move_toward(velocity.z, 0, velocidade)
	else:
		# MODO VR: Analógico esquerdo movimenta na direção em que a câmera olha
		if mao_esquerda and camera:
			var stick_esq: Vector2 = mao_esquerda.get_vector2("primary")
			if stick_esq.length() > 0.25:
				var frente: Vector3 = -camera.global_basis.z
				frente.y = 0.0
				frente = frente.normalized()
				
				var direita: Vector3 = camera.global_basis.x
				direita.y = 0.0
				direita = direita.normalized()
				
				var direcao_vr: Vector3 = (frente * stick_esq.y + direita * stick_esq.x).normalized()
				velocity.x = direcao_vr.x * velocidade_vr
				velocity.z = direcao_vr.z * velocidade_vr
			else:
				velocity.x = move_toward(velocity.x, 0.0, velocidade_vr)
				velocity.z = move_toward(velocity.z, 0.0, velocidade_vr)

		# MODO VR: Analógico direito gira o corpo em passos de 30 graus (Snap Turn)
		if mao_direita:
			var stick_dir: Vector2 = mao_direita.get_vector2("primary")
			if abs(stick_dir.x) > 0.6 and pode_girar_vr:
				rotate_y(deg_to_rad(-sign(stick_dir.x) * angulo_giro_vr))
				pode_girar_vr = false
			elif abs(stick_dir.x) < 0.3:
				pode_girar_vr = true

	# Executa o movimento respeitando paredes, rampas e o chão
	move_and_slide()
