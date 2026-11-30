extends RigidBody3D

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

func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 4
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	
	gerenciador = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not gerenciador:
		gerenciador = get_tree().current_scene.find_child("GerenciadorSonar", true, false)
	
	if not som_impacto:
		som_impacto = get_node_or_null("AudioStreamPlayer3D")
	
	pos_anterior_fisica = global_position

func _physics_process(delta: float) -> void:
	tempo_ultimo_impacto += delta
	
	# Calcula a velocidade real pela posição (funciona tanto solto quanto segurado na mão!)
	if delta > 0.0:
		var vel_frame: float = global_position.distance_to(pos_anterior_fisica) / delta
		if vel_frame > velocidade_real:
			velocidade_real = vel_frame
		else:
			velocidade_real = move_toward(velocidade_real, vel_frame, 18.0 * delta)
	pos_anterior_fisica = global_position

func _on_body_entered(body: Node) -> void:
	# Ignora colisão com o próprio jogador
	if body is CharacterBody3D or tempo_ultimo_impacto < cooldown_impacto:
		return
	
	if velocidade_real >= velocidade_minima_impacto:
		tempo_ultimo_impacto = 0.0
		var intensidade: float = clamp(inverse_lerp(velocidade_minima_impacto, velocidade_maxima_impacto, velocidade_real), 0.3, 1.0)
		velocidade_real = 0.0
		
		if gerenciador:
			gerenciador.emitir_pulso_sonoro(global_position, intensidade, tom_material)
		
		if som_impacto and som_impacto.stream:
			som_impacto.volume_db = lerpf(-12.0, 2.0, intensidade)
			som_impacto.pitch_scale = randf_range(0.92, 1.08)
			som_impacto.play()
