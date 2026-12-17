extends RigidBody3D

@export_group("Configuração da Porta")
@export var travada: bool = true
@export var velocidade_maxima_abertura: float = 1.5
@export var angulo_abertura_graus: float = 95.0

@export_group("Impacto para Destravar (Threshold)")
@export var velocidade_minima_golpe: float = 2.4 # m/s (abaixo disso é só esbarrão leve)
@export var golpes_para_quebrar: int = 1

@export_group("Áudio da Porta")
@export var som_porta_trancada: AudioStreamPlayer3D
@export var som_macaneta_quebrando: AudioStreamPlayer3D

@export_group("Cores do Shader (Maçanetas)")
@export var cor_travada: Color = Color(1.0, 0.12, 0.12, 1.0)  # Vermelho
@export var cor_liberada: Color = Color(0.85, 0.97, 1.0, 1.0) # Branco-ciano padrão

var knob1: Node3D
var knob2: Node3D
var area_knob1: Area3D
var hinge_joint: HingeJoint3D
var batente: Node
var gerenciador_sonar: Node

var materiais_knobs: Array[ShaderMaterial] = []
var rotacoes_iniciais: Dictionary = {}
var golpes_restantes: int = 1
var cooldown_som_trancada: float = 0.0
var cooldown_golpe: float = 0.0

func _ready() -> void:
	# Ativa detecção de contato no painel para tocar o som de porta trancada ao empurrar/esbarrar
	contact_monitor = true
	max_contacts_reported = 4
	if not body_entered.is_connected(_on_painel_body_entered):
		body_entered.connect(_on_painel_body_entered)

	knob1 = find_child("Knob1", true, false) as Node3D
	knob2 = find_child("Knob2", true, false) as Node3D

	if not som_porta_trancada:
		som_porta_trancada = get_node_or_null("SomPortaTrancada") as AudioStreamPlayer3D
	if not som_macaneta_quebrando:
		som_macaneta_quebrando = get_node_or_null("SomMacanetaQuebrando") as AudioStreamPlayer3D

	if get_parent():
		hinge_joint = get_parent().get_node_or_null("HingeJoint3D") as HingeJoint3D
		batente = get_parent().get_node_or_null("StaticBody3D")

	gerenciador_sonar = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not gerenciador_sonar and get_tree().current_scene:
		gerenciador_sonar = get_tree().current_scene.find_child("GerenciadorSonar", true, false)

	golpes_restantes = maxi(golpes_para_quebrar, 1)

	_coletar_malhas_e_materiais()
	_conectar_area_knob1()
	_aplicar_estado_porta()

func _process(delta: float) -> void:
	if cooldown_som_trancada > 0.0:
		cooldown_som_trancada -= delta
	if cooldown_golpe > 0.0:
		cooldown_golpe -= delta

func _coletar_malhas_e_materiais() -> void:
	materiais_knobs.clear()
	rotacoes_iniciais.clear()

	var mat_painel: Material = null
	for filho: Node in get_children():
		if filho is MeshInstance3D:
			mat_painel = filho.get_active_material(0)
			break

	for knob: Node3D in [knob1, knob2]:
		if not knob:
			continue
		rotacoes_iniciais[knob] = knob.rotation_degrees

		var malha: MeshInstance3D = knob as MeshInstance3D
		if not malha:
			malha = knob.find_child("*", true, false) as MeshInstance3D
		if not malha:
			continue

		var mat_atual: Material = malha.get_active_material(0)
		if mat_atual is ShaderMaterial:
			var shader_mat: ShaderMaterial = mat_atual as ShaderMaterial
			if shader_mat == mat_painel:
				shader_mat = shader_mat.duplicate() as ShaderMaterial
				malha.material_override = shader_mat
				_registrar_material_no_sonar(shader_mat)
			if not materiais_knobs.has(shader_mat):
				materiais_knobs.append(shader_mat)

func _registrar_material_no_sonar(mat: ShaderMaterial) -> void:
	for no: Node in get_tree().root.find_children("*", "", true, false):
		for prop: Dictionary in no.get_property_list():
			if prop.type == TYPE_ARRAY:
				var lista: Variant = no.get(prop.name)
				if lista is Array and not lista.is_empty() and lista[0] is ShaderMaterial:
					if not lista.has(mat):
						lista.append(mat)

func _conectar_area_knob1() -> void:
	if not knob1:
		return
	for filho: Node in knob1.get_children():
		if filho is Area3D:
			area_knob1 = filho
			break
	if area_knob1 and not area_knob1.body_entered.is_connected(_on_area_knob1_body_entered):
		area_knob1.body_entered.connect(_on_area_knob1_body_entered)

func _aplicar_estado_porta() -> void:
	var cor_atual: Color = cor_travada if travada else cor_liberada
	for mat: ShaderMaterial in materiais_knobs:
		mat.set_shader_parameter("cor_onda", cor_atual)

	if hinge_joint:
		if travada:
			hinge_joint.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-1.5))
			hinge_joint.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(1.5))
		else:
			hinge_joint.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-angulo_abertura_graus))
			hinge_joint.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(angulo_abertura_graus))

	var offset_trava: Vector3 = Vector3(0.0, 0.0, 22.0) if travada else Vector3.ZERO
	for knob: Node3D in [knob1, knob2]:
		if knob and rotacoes_iniciais.has(knob):
			knob.rotation_degrees = rotacoes_iniciais[knob] + offset_trava

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	state.angular_velocity.y = clampf(
		state.angular_velocity.y,
		-velocidade_maxima_abertura,
		velocidade_maxima_abertura
	)

# Toca o som de porta trancada quando o jogador ou um objeto empurra/bate no painel travado
func _on_painel_body_entered(body: Node) -> void:
	if not travada or body == self or body == batente:
		return
	# Ignora colisão contínua com o chão
	if body is StaticBody3D:
		return

	_tocar_som_trancada()

# Detecta pancada de objeto na maçaneta (Knob1)
func _on_area_knob1_body_entered(body: Node3D) -> void:
	if not travada or body == self or cooldown_golpe > 0.0:
		return

	# Exige um objeto físico (RigidBody3D); mão vazia ou corpo do jogador só fazem barulho de trancada
	if not (body is RigidBody3D):
		_tocar_som_trancada()
		return

	# Mede a maior velocidade disponível (funciona tanto arremessado quanto segurado na mão)
	var velocidade_impacto: float = body.linear_velocity.length()
	if "velocidade_real" in body:
		velocidade_impacto = maxf(velocidade_impacto, body.velocidade_real)
	if body.freeze and body.get_parent() and "velocidade_mao" in body.get_parent():
		velocidade_impacto = maxf(velocidade_impacto, body.get_parent().velocidade_mao.length())

	# Se encostou devagar (abaixo do threshold), apenas toca o som de porta trancada
	if velocidade_impacto < velocidade_minima_golpe:
		_tocar_som_trancada()
		return

	# Golpe forte confirmado!
	cooldown_golpe = 0.35
	golpes_restantes -= 1

	if golpes_restantes <= 0:
		destravar_porta()
	else:
		# Golpe forte, mas precisa de mais pancadas para quebrar de vez
		if som_macaneta_quebrando and som_macaneta_quebrando.stream:
			som_macaneta_quebrando.pitch_scale = 1.25
			som_macaneta_quebrando.play()
		if gerenciador_sonar and area_knob1:
			gerenciador_sonar.emitir_pulso_sonoro(area_knob1.global_position, 0.7, 0.85)

func _tocar_som_trancada() -> void:
	if cooldown_som_trancada > 0.0:
		return
	cooldown_som_trancada = 0.45

	if som_porta_trancada and som_porta_trancada.stream:
		som_porta_trancada.pitch_scale = randf_range(0.95, 1.05)
		som_porta_trancada.play()

	if gerenciador_sonar:
		var pos_som: Vector3 = area_knob1.global_position if area_knob1 else global_position
		gerenciador_sonar.emitir_pulso_sonoro(pos_som, 0.45, 0.4)

func destravar_porta() -> void:
	if not travada:
		return
	travada = false
	_aplicar_estado_porta()

	if som_macaneta_quebrando and som_macaneta_quebrando.stream:
		som_macaneta_quebrando.pitch_scale = 1.0
		som_macaneta_quebrando.play()

	if gerenciador_sonar:
		var pos_som: Vector3 = area_knob1.global_position if area_knob1 else global_position
		gerenciador_sonar.emitir_pulso_sonoro(pos_som, 1.0, 0.9)

	# Dá um leve tranco na folha mostrando que destravou
	apply_impulse(-global_basis.z * 2.5, Vector3(0.35, 0.0, 0.0))
