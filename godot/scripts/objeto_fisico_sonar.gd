@tool
extends XRToolsPickable

@export_group("Configuração de Impacto")
@export var velocidade_minima_impacto: float = 0.45
@export var velocidade_maxima_impacto: float = 5.0
@export_range(0.0, 1.0) var tom_material: float = 0.5
@export var cooldown_impacto: float = 0.18

@export_group("Áudio do Objeto")
@export var som_impacto: AudioStreamPlayer3D

var esta_segurado: bool = false
var gerenciador: Node
var tempo_ultimo_impacto: float = 0.0
var pos_anterior_fisica: Vector3 = Vector3.ZERO
var velocidade_real: float = 0.0

var colisor_principal: CollisionShape3D
var estava_colidindo_segurado: bool = false

func _ready() -> void:
	super._ready() # Obrigatório no Godot 4 para ativar o agarre do XRToolsPickable

	picked_up.connect(func(_pickable: Node) -> void: esta_segurado = true)
	dropped.connect(func(_pickable: Node) -> void: esta_segurado = false)

	contact_monitor = true
	max_contacts_reported = 4
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	
	gerenciador = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not gerenciador and get_tree().current_scene:
		gerenciador = get_tree().current_scene.find_child("GerenciadorSonar", true, false)
	
	if not som_impacto:
		som_impacto = get_node_or_null("AudioStreamPlayer3D")
	
	for filho: Node in get_children():
		if filho is CollisionShape3D and not filho.disabled and filho.shape:
			colisor_principal = filho
			break
	
	pos_anterior_fisica = global_position

func _physics_process(delta: float) -> void:
	tempo_ultimo_impacto += delta
	
	# Calcula a velocidade real pela posição (funciona tanto solto quanto segurado na mão)
	if delta > 0.0:
		var vel_frame: float = global_position.distance_to(pos_anterior_fisica) / delta
		if vel_frame > velocidade_real:
			velocidade_real = vel_frame
		else:
			velocidade_real = move_toward(velocidade_real, vel_frame, 18.0 * delta)
	pos_anterior_fisica = global_position

	# Detecta batidas em paredes, chão e móveis enquanto o objeto está segurado na mão
	if esta_segurado:
		_verificar_colisao_segurado()
	else:
		estava_colidindo_segurado = false

func _verificar_colisao_segurado() -> void:
	if not colisor_principal or not colisor_principal.shape:
		return

	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = colisor_principal.shape
	params.transform = colisor_principal.global_transform
	params.collision_mask = 1
	params.collide_with_bodies = true
	params.collide_with_areas = false

	# Ignora a si mesmo e o corpo do próprio jogador
	var exclusoes: Array[RID] = [get_rid()]
	var ancestral: Node = get_parent()
	while ancestral:
		if ancestral is PhysicsBody3D:
			exclusoes.append(ancestral.get_rid())
		ancestral = ancestral.get_parent()
	params.exclude = exclusoes

	var hits: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(params, 4)
	var tocou_superficie: bool = false
	for hit: Dictionary in hits:
		var alvo: Object = hit.get("collider")
		if alvo and not (alvo is CharacterBody3D):
			tocou_superficie = true
			break

	if tocou_superficie:
		if not estava_colidindo_segurado:
			estava_colidindo_segurado = true
			_disparar_impacto()
	else:
		estava_colidindo_segurado = false

func _on_body_entered(body: Node) -> void:
	if body is CharacterBody3D:
		return
	_disparar_impacto()

func _disparar_impacto() -> void:
	if tempo_ultimo_impacto < cooldown_impacto:
		return
	
	if velocidade_real >= velocidade_minima_impacto:
		tempo_ultimo_impacto = 0.0
		var intensidade: float = clampf(inverse_lerp(velocidade_minima_impacto, velocidade_maxima_impacto, velocidade_real), 0.3, 1.0)
		velocidade_real = 0.0
		
		if gerenciador and gerenciador.has_method("emitir_pulso_sonoro"):
			gerenciador.emitir_pulso_sonoro(global_position, intensidade, tom_material)
		
		if som_impacto and som_impacto.stream:
			som_impacto.volume_db = lerpf(-12.0, 2.0, intensidade)
			som_impacto.pitch_scale = randf_range(0.92, 1.08)
			som_impacto.play()
