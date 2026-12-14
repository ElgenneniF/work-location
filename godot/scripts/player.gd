extends CharacterBody3D

@export var velocidade: float = 10.0
@export var velocidade_vr: float = 2.5
@export var angulo_giro_vr: float = 30.0
@export var sensibilidade_mouse: float = 0.002
@export var forca_empurrao: float = 2.5

@export_group("Sincronização Corporal VR")
@export var colisor_corpo: CollisionShape3D # Arraste o CollisionShape3D filho do Player aqui
@export var malha_corpo: Node3D             # Opcional: arraste a malha visual do corpo/avatar aqui
@export var altura_padrao_pc: float = 1.70

var modo_pc: bool = false
var pode_girar_vr: bool = true
var altura_calibrada: float = 1.70

@onready var xr_origin: XROrigin3D = $XROrigin3D
@onready var camera: XRCamera3D = $XROrigin3D/XRCamera3D
@onready var mao_esquerda: XRController3D = $XROrigin3D/MaoEsquerda
@onready var mao_direita: XRController3D = $XROrigin3D/MaoDireita

func _ready() -> void:
	if not colisor_corpo:
		colisor_corpo = get_node_or_null("CollisionShape3D")
	
	# Garante que o rastreamento do Quest 3S use o chão físico real
	if XRServer.primary_interface and XRServer.primary_interface.is_initialized():
		XRServer.primary_interface.xr_origin = xr_origin
		
	if XRServer.primary_interface != null and XRServer.primary_interface.is_initialized():
		$XROrigin3D.position.y += DadosJogo.offset_y_vr
	else:
		$XROrigin3D/XRCamera3D.position.y = DadosJogo.altura_real_vr

func ativar_modo_pc() -> void:
	modo_pc = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.position = Vector3(0.0, altura_padrao_pc, 0.0)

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
		
	mao_esquerda.transform = camera.transform * Transform3D(Basis(), Vector3(-0.3, -0.3, -0.5))
	mao_direita.transform = camera.transform * Transform3D(Basis(), Vector3(0.3, -0.3, -0.5))

func _physics_process(delta: float) -> void:
	# 1. Sincroniza altura e posição do corpo/colisor com a cabeça ANTES de mover
	_sincronizar_corpo_com_cabeca()

	# 2. Aplica a gravidade do projeto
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

		# MODO VR: Analógico direito gira o jogador exatamente em torno da cabeça (Snap Turn)
		if mao_direita:
			var stick_dir: Vector2 = mao_direita.get_vector2("primary")
			if abs(stick_dir.x) > 0.6 and pode_girar_vr:
				_girar_em_torno_da_cabeca(deg_to_rad(-sign(stick_dir.x) * angulo_giro_vr))
				pode_girar_vr = false
			elif abs(stick_dir.x) < 0.3:
				pode_girar_vr = true

	move_and_slide()

	# 3. Empurra objetos físicos (como a porta) quando o jogador encosta neles
	for i in get_slide_collision_count():
		var colisao: KinematicCollision3D = get_slide_collision(i)
		var corpo := colisao.get_collider() as RigidBody3D
		if corpo:
			var ponto_impacto: Vector3 = colisao.get_position() - corpo.global_position
			var direcao_empurrao: Vector3 = -colisao.get_normal()
			direcao_empurrao.y = 0.0
			corpo.apply_impulse(direcao_empurrao * forca_empurrao, ponto_impacto)

func _sincronizar_corpo_com_cabeca() -> void:
	if not camera or not colisor_corpo:
		return
	
	# Mede a altura real atual da cabeça acima do chão (no PC fica em altura_padrao_pc)
	var altura_olhos: float = altura_padrao_pc if modo_pc else clamp(camera.position.y, 0.55, 2.25)
	var altura_total: float = altura_olhos + 0.12 # +12 cm dos olhos até o topo da cabeça
	
	# Ajusta a cápsula de colisão para acompanhar sua altura real (inclusive ao agachar)
	if colisor_corpo.shape is CapsuleShape3D:
		colisor_corpo.shape.height = altura_total
		colisor_corpo.shape.radius = 0.22
	
	# Calcula um leve recuo de 8cm para trás da cabeça para o pescoço/peito ficarem alinhados ao olhar
	var tras_local := Vector3(camera.transform.basis.z.x, 0.0, camera.transform.basis.z.z).normalized()
	var offset_tronco: Vector3 = tras_local * 0.08
	
	var pos_cabeca_local: Vector3 = xr_origin.position + camera.position
	colisor_corpo.position = Vector3(
		pos_cabeca_local.x + offset_tronco.x,
		altura_total * 0.5,
		pos_cabeca_local.z + offset_tronco.z
	)
	
	# Sincroniza a malha visual do corpo (se houver)
	if malha_corpo:
		malha_corpo.position = Vector3(colisor_corpo.position.x, 0.0, colisor_corpo.position.z)
		malha_corpo.rotation.y = camera.rotation.y
		var escala_y: float = altura_total / altura_calibrada
		malha_corpo.scale = Vector3(escala_y, escala_y, escala_y)

func _girar_em_torno_da_cabeca(angulo_rad: float) -> void:
	# Guarda onde sua cabeça estava no mundo antes de girar
	var pos_cabeca_antes: Vector3 = camera.global_position
	
	rotate_y(angulo_rad)
	
	# Compensa o deslocamento do Player para que sua cabeça continue exatamente no mesmo lugar
	var pos_cabeca_depois: Vector3 = camera.global_position
	var diferenca: Vector3 = pos_cabeca_antes - pos_cabeca_depois
	diferenca.y = 0.0
	global_position += diferenca
