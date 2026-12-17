extends CharacterBody3D

@export var velocidade: float = 10.0
@export var velocidade_vr: float = 2.5
@export var velocidade_agachado_vr: float = 1.4
@export var zona_morta_stick: float = 0.20
@export var sensibilidade_mouse: float = 0.002
@export var forca_empurrao: float = 2.5

@export_group("Agachar")
@export var nome_botao_agachar: String = "ax_button" # "ax_button" (A/X), "by_button" (B/Y) ou "primary_click" (clique do analógico)
@export_enum("Ambas", "Direita", "Esquerda") var mao_botao_agachar: int = 0
@export var agachar_segurando: bool = false          # false = aperta uma vez pra agachar/levantar; true = segura o botão
@export var deslocamento_agachar: float = 0.65       # Quantos metros abaixa (ex.: 1,65 m -> 1,00 m)
@export var altura_minima_olhos: float = 0.60        # Trava mínima para não atravessar o chão se abaixar fisicamente
@export var velocidade_agachar: float = 10.0         # Suavidade da transição
@export var verificar_teto_ao_levantar: bool = true  # Evita atravessar mesas/tetos ao levantar

@export_group("Correr (VR e PC)")
@export var correr_ativo: bool = true
@export var velocidade_correndo_vr: float = 4.8      # Bem acima dos 2.5 de caminhada para sentir a diferença
@export var multiplicador_correr_pc: float = 1.6
@export var correr_segurando: bool = true            # true = segurar | false = apertar uma vez pra alternar
@export_enum("Ambas", "Direita", "Esquerda") var mao_botao_correr: int = 0
@export var nome_botao_correr: String = "by_button"  # B (direita) / Y (esquerda). Troque para "ax_button" se quiser A/X
@export var aceitar_a_e_b: bool = false              # Se marcar, mude Nome Botao Agachar para "primary_click"
@export var correr_levanta_agachado: bool = true     # Ao correr estando agachado, levanta se tiver espaço
@export var debug_corrida: bool = true               # Imprime no console os botões do VR e trocas de estado (desligue depois)

@export_group("Sincronização Corporal VR")
@export var colisor_corpo: CollisionShape3D # Arraste o CollisionShape3D filho do Player aqui
@export var malha_corpo: Node3D             # Opcional: arraste a malha visual do corpo/avatar aqui
@export var altura_padrao_pc: float = 1.70

var modo_pc: bool = false
var altura_calibrada: float = 1.70

# Controle de agachamento
var offset_y_base_vr: float = 0.0
var offset_agachar_atual: float = 0.0
var quer_agachar: bool = false
var esta_agachado: bool = false

# Controle de corrida (o gerenciador_sonar.gd lê `esta_correndo`)
var esta_correndo: bool = false
var _quer_correr: bool = false
var _botao_correr_ant: bool = false
var _esta_correndo_log_ant: bool = false

@onready var xr_origin: XROrigin3D = $XROrigin3D
@onready var camera: XRCamera3D = $XROrigin3D/XRCamera3D
@onready var mao_esquerda: XRController3D = $XROrigin3D/MaoEsquerda
@onready var mao_direita: XRController3D = $XROrigin3D/MaoDireita

func _ready() -> void:
	if not colisor_corpo:
		colisor_corpo = get_node_or_null("CollisionShape3D") as CollisionShape3D

	# No Godot 4, o XROrigin3D ativo é definido por `current = true`
	if XRServer.primary_interface != null and XRServer.primary_interface.is_initialized():
		xr_origin.current = true
		xr_origin.position.y += DadosJogo.offset_y_vr
	else:
		camera.position.y = DadosJogo.altura_real_vr

	offset_y_base_vr = xr_origin.position.y

	if correr_ativo and (nome_botao_correr == nome_botao_agachar or (aceitar_a_e_b and nome_botao_agachar in ["ax_button", "by_button"])):
		push_warning("Conflito de botões: Correr e Agachar estão usando o mesmo botão (%s). Mude o Agachar para 'primary_click' se quiser usar A/B para correr." % nome_botao_agachar)

	if is_instance_valid(mao_esquerda):
		mao_esquerda.button_pressed.connect(_on_vr_botao_pressionado.bind(false))
		mao_esquerda.button_released.connect(_on_vr_botao_solto.bind(false))
	if is_instance_valid(mao_direita):
		mao_direita.button_pressed.connect(_on_vr_botao_pressionado.bind(true))
		mao_direita.button_released.connect(_on_vr_botao_solto.bind(true))

func ativar_modo_pc() -> void:
	modo_pc = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.position = Vector3(0.0, altura_padrao_pc, 0.0)
	quer_agachar = false
	esta_agachado = false
	offset_agachar_atual = 0.0
	_quer_correr = false
	esta_correndo = false
	_botao_correr_ant = false

func _unhandled_input(event: InputEvent) -> void:
	if not modo_pc:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * sensibilidade_mouse)
		camera.rotate_x(-event.relative.y * sensibilidade_mouse)
		camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(-80.0), deg_to_rad(80.0))

	if event is InputEventKey and not event.echo and event.keycode == KEY_C:
		if agachar_segurando:
			_definir_agachar(event.pressed)
		elif event.pressed:
			_definir_agachar(not quer_agachar)

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_vr_botao_pressionado(nome_botao: String, eh_direita: bool) -> void:
	if modo_pc:
		return

	if debug_corrida:
		var lado: String = "Direita" if eh_direita else "Esquerda"
		print("[VR BOTAO] %s -> %s" % [lado, nome_botao])

	if nome_botao != nome_botao_agachar or not _mao_permitida_agachar(eh_direita):
		return

	if agachar_segurando:
		_definir_agachar(true)
	else:
		_definir_agachar(not quer_agachar)

func _on_vr_botao_solto(nome_botao: String, eh_direita: bool) -> void:
	if modo_pc or not agachar_segurando or nome_botao != nome_botao_agachar or not _mao_permitida_agachar(eh_direita):
		return

	_definir_agachar(false)

func _mao_permitida_agachar(eh_direita: bool) -> bool:
	match mao_botao_agachar:
		1:
			return eh_direita
		2:
			return not eh_direita
		_:
			return true

func _definir_agachar(ativar: bool) -> void:
	quer_agachar = ativar
	if ativar:
		esta_agachado = true
	elif not verificar_teto_ao_levantar or _tem_espaco_para_levantar():
		esta_agachado = false

func _atualizar_corrida() -> void:
	if not correr_ativo:
		_quer_correr = false
		esta_correndo = false
		_botao_correr_ant = false
		return

	var pressionado: bool = Input.is_physical_key_pressed(KEY_SHIFT) if modo_pc else _ler_botao_correr_vr()

	if correr_segurando:
		_quer_correr = pressionado
	elif pressionado and not _botao_correr_ant:
		_quer_correr = not _quer_correr

	_botao_correr_ant = pressionado

	if _quer_correr and esta_agachado and correr_levanta_agachado:
		_definir_agachar(false)

	esta_correndo = _quer_correr and not esta_agachado

	if debug_corrida and esta_correndo != _esta_correndo_log_ant:
		_esta_correndo_log_ant = esta_correndo
		var vel_debug: float = velocidade_vr
		if esta_agachado:
			vel_debug = velocidade_agachado_vr
		elif esta_correndo:
			vel_debug = velocidade_correndo_vr
		print("[CORRER] esta_correndo=%s | esta_agachado=%s | vel_alvo_vr=%.2f" % [esta_correndo, esta_agachado, vel_debug])

func _ler_botao_correr_vr() -> bool:
	var checar_esq: bool = (mao_botao_correr == 0 or mao_botao_correr == 2) and is_instance_valid(mao_esquerda)
	var checar_dir: bool = (mao_botao_correr == 0 or mao_botao_correr == 1) and is_instance_valid(mao_direita)
	return (checar_esq and _botao_correr_pressionado(mao_esquerda)) or (checar_dir and _botao_correr_pressionado(mao_direita))

func _botao_correr_pressionado(mao: XRController3D) -> bool:
	if aceitar_a_e_b:
		return mao.is_button_pressed("by_button") or mao.is_button_pressed("ax_button")
	return mao.is_button_pressed(nome_botao_correr)

func _process(_delta: float) -> void:
	if not modo_pc:
		return

	mao_esquerda.transform = camera.transform * Transform3D(Basis(), Vector3(-0.3, -0.3, -0.5))
	mao_direita.transform = camera.transform * Transform3D(Basis(), Vector3(0.3, -0.3, -0.5))

func _physics_process(delta: float) -> void:
	# 1. Atualiza corrida e agachamento e sincroniza o colisor com a cabeça ANTES de mover
	_atualizar_corrida()
	_atualizar_agachamento(delta)
	_sincronizar_corpo_com_cabeca()

	# 2. Aplica a gravidade do projeto
	if not is_on_floor():
		velocity += get_gravity() * delta

	if modo_pc:
		var vel_pc_atual: float = velocidade
		if esta_agachado:
			vel_pc_atual *= 0.55
		elif esta_correndo:
			vel_pc_atual *= multiplicador_correr_pc

		var input_dir: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		var direcao: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

		if direcao:
			velocity.x = direcao.x * vel_pc_atual
			velocity.z = direcao.z * vel_pc_atual
		else:
			velocity.x = move_toward(velocity.x, 0.0, vel_pc_atual)
			velocity.z = move_toward(velocity.z, 0.0, vel_pc_atual)
	else:
		# MODO VR: Analógico esquerdo anda na direção do olhar; analógico direito não gira a câmera
		var vel_max_atual: float = velocidade_vr
		if esta_agachado:
			vel_max_atual = velocidade_agachado_vr
		elif esta_correndo:
			vel_max_atual = velocidade_correndo_vr

		if is_instance_valid(mao_esquerda) and is_instance_valid(camera):
			var stick_esq: Vector2 = mao_esquerda.get_vector2("primary")
			var magnitude: float = stick_esq.length()
			if magnitude > zona_morta_stick:
				var frente := Vector3(-camera.global_basis.z.x, 0.0, -camera.global_basis.z.z)
				var direita := Vector3(camera.global_basis.x.x, 0.0, camera.global_basis.x.z)
				if frente.length_squared() > 0.001:
					frente = frente.normalized()
				if direita.length_squared() > 0.001:
					direita = direita.normalized()

				var direcao_vr: Vector3 = (frente * stick_esq.y + direita * stick_esq.x).normalized()
				var fator_stick: float = clampf((magnitude - zona_morta_stick) / maxf(1.0 - zona_morta_stick, 0.01), 0.0, 1.0)
				var vel_alvo: float = vel_max_atual * fator_stick
				velocity.x = direcao_vr.x * vel_alvo
				velocity.z = direcao_vr.z * vel_alvo
			else:
				velocity.x = move_toward(velocity.x, 0.0, vel_max_atual)
				velocity.z = move_toward(velocity.z, 0.0, vel_max_atual)

	move_and_slide()

	# 3. Empurra objetos físicos (como a porta) quando o jogador encosta neles
	for i: int in get_slide_collision_count():
		var colisao: KinematicCollision3D = get_slide_collision(i)
		var corpo := colisao.get_collider() as RigidBody3D
		if corpo:
			var ponto_impacto: Vector3 = colisao.get_position() - corpo.global_position
			var direcao_empurrao: Vector3 = -colisao.get_normal()
			direcao_empurrao.y = 0.0
			corpo.apply_impulse(direcao_empurrao * forca_empurrao, ponto_impacto)

func _atualizar_agachamento(delta: float) -> void:
	if not quer_agachar and esta_agachado:
		if not verificar_teto_ao_levantar or _tem_espaco_para_levantar():
			esta_agachado = false

	var altura_base: float = altura_padrao_pc if modo_pc else (camera.position.y + offset_y_base_vr)
	var reducao_max: float = maxf(0.0, altura_base - altura_minima_olhos)
	var alvo_offset: float = -minf(deslocamento_agachar, reducao_max) if esta_agachado else 0.0

	offset_agachar_atual = lerpf(offset_agachar_atual, alvo_offset, clampf(velocidade_agachar * delta, 0.0, 1.0))
	if absf(offset_agachar_atual - alvo_offset) < 0.002:
		offset_agachar_atual = alvo_offset

	if modo_pc:
		camera.position.y = altura_padrao_pc + offset_agachar_atual
	elif is_instance_valid(xr_origin):
		xr_origin.position.y = offset_y_base_vr + offset_agachar_atual

func _tem_espaco_para_levantar() -> bool:
	if not colisor_corpo or not camera:
		return true

	var altura_em_pe: float = altura_padrao_pc if modo_pc else clampf(camera.position.y + offset_y_base_vr, 0.55, 2.25)
	var altura_topo_em_pe: float = altura_em_pe + 0.12
	var altura_olhos_atual: float = (altura_padrao_pc + offset_agachar_atual) if modo_pc else clampf(camera.position.y + xr_origin.position.y, 0.55, 2.25)
	var altura_topo_atual: float = altura_olhos_atual + 0.12

	if altura_topo_em_pe <= altura_topo_atual + 0.05:
		return true

	var inicio: Vector3 = to_global(Vector3(colisor_corpo.position.x, maxf(altura_topo_atual - 0.15, 0.3), colisor_corpo.position.z))
	var fim: Vector3 = to_global(Vector3(colisor_corpo.position.x, altura_topo_em_pe, colisor_corpo.position.z))

	var query := PhysicsRayQueryParameters3D.create(inicio, fim, 1)
	var exclusoes: Array[RID] = [get_rid()]
	for mao: XRController3D in [mao_esquerda, mao_direita]:
		if is_instance_valid(mao) and mao.has_method("obter_objeto_segurado"):
			var obj: Node3D = mao.obter_objeto_segurado()
			if is_instance_valid(obj) and obj is CollisionObject3D:
				exclusoes.append(obj.get_rid())
	query.exclude = exclusoes

	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _sincronizar_corpo_com_cabeca() -> void:
	if not camera or not colisor_corpo:
		return

	# Já considera o offset calibrado no menu e o deslocamento atual de agachamento
	var altura_olhos: float = (altura_padrao_pc + offset_agachar_atual) if modo_pc else clampf(camera.position.y + xr_origin.position.y, 0.55, 2.25)
	var altura_total: float = altura_olhos + 0.12 # +12 cm dos olhos até o topo da cabeça

	# Ajusta a cápsula de colisão para acompanhar sua altura real (inclusive ao agachar)
	if colisor_corpo.shape is CapsuleShape3D:
		(colisor_corpo.shape as CapsuleShape3D).height = altura_total
		(colisor_corpo.shape as CapsuleShape3D).radius = 0.22

	# Calcula um leve recuo de 8 cm para trás da cabeça para o pescoço/peito ficarem alinhados ao olhar
	var tras_local := Vector3(camera.transform.basis.z.x, 0.0, camera.transform.basis.z.z)
	if tras_local.length_squared() > 0.001:
		tras_local = tras_local.normalized()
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
