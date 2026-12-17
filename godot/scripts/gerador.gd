extends Node3D

@export_group("Configuração do Som Constante")
@export var ativo: bool = true
@export var arquivo_audio: AudioStream         # Som contínuo do gerador (Loop ativado na importação)
@export_range(-40.0, 6.0) var volume_db: float = -4.0
@export var distancia_maxima_audio: float = 12.0
@export var unit_size_audio: float = 2.5

@export_group("Ondas do Sonar (Contínuo)")
@export var intervalo_pulsos: float = 0.35
@export_range(0.0, 1.0) var intensidade_onda: float = 0.35
@export_range(0.0, 1.0) var tom_onda: float = 0.65

@export_group("Impacto e Conserto (Martelo)")
@export var som_batida: AudioStreamPlayer3D    # Arraste o AudioStreamPlayer3D de impacto aqui
@export var area_impacto: Area3D               # Opcional: se vazio, cria automático
@export var apenas_martelo: bool = true        # Exige que o objeto esteja no grupo "martelo"
@export var velocidade_minima_batida: float = 0.7
@export var ligar_ao_consertar: bool = true

@export_group("Cores dos Estágios no Shader")
@export var cores_estagios: Array[Color] = [
	Color(1.0, 0.12, 0.12, 1.0), # 0: Vermelho (Quebrado)
	Color(1.0, 0.45, 0.05, 1.0), # 1: Laranja (1ª martelada)
	Color(1.0, 0.90, 0.10, 1.0), # 2: Amarelo (2ª martelada)
	Color(0.15, 1.0, 0.30, 1.0)  # 3: Verde (Consertado)
]

var gerenciador: Node
var player_3d: AudioStreamPlayer3D
var cronometro: float = 0.0

var material_gerador: ShaderMaterial
var estagio_atual: int = 0
var consertado: bool = false
var cooldown_batida: float = 0.0

func _ready() -> void:
	gerenciador = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not gerenciador and get_tree().current_scene:
		gerenciador = get_tree().current_scene.find_child("GerenciadorSonar", true, false)
	
	player_3d = get_node_or_null("AudioStreamPlayer3D") as AudioStreamPlayer3D
	if not player_3d:
		player_3d = AudioStreamPlayer3D.new()
		player_3d.name = "AudioStreamPlayer3D"
		add_child(player_3d)
	
	player_3d.unit_size = unit_size_audio
	player_3d.max_distance = distancia_maxima_audio
	player_3d.volume_db = volume_db
	player_3d.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	
	if arquivo_audio:
		player_3d.stream = arquivo_audio
	
	if ativo and player_3d.stream:
		player_3d.play()

	if not som_batida:
		som_batida = get_node_or_null("SomBatida") as AudioStreamPlayer3D

	_configurar_area_impacto()
	_preparar_material_sonar()
	_atualizar_cor_shader()

func _configurar_area_impacto() -> void:
	if not area_impacto:
		for filho: Node in get_children():
			if filho is Area3D:
				area_impacto = filho
				break

	if not area_impacto:
		area_impacto = Area3D.new()
		area_impacto.name = "AreaImpactoAuto"
		add_child(area_impacto)

		var criou_shape: bool = false
		for malha_node: Node in find_children("*", "MeshInstance3D", true, false):
			var malha := malha_node as MeshInstance3D
			var aabb: AABB = malha.get_aabb()
			if aabb.size.length() > 0.01:
				var col := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = aabb.size + Vector3(0.08, 0.08, 0.08)
				col.shape = box
				col.transform = malha.transform.translated_local(aabb.get_center())
				area_impacto.add_child(col)
				criou_shape = true
				break

		if not criou_shape:
			var col_fallback := CollisionShape3D.new()
			var box_fallback := BoxShape3D.new()
			box_fallback.size = Vector3(1.2, 1.2, 1.2)
			col_fallback.shape = box_fallback
			area_impacto.add_child(col_fallback)

	area_impacto.collision_layer = 0
	area_impacto.collision_mask = 1 | 8
	area_impacto.monitoring = true
	if not area_impacto.body_entered.is_connected(_on_area_impacto_body_entered):
		area_impacto.body_entered.connect(_on_area_impacto_body_entered)

func _process(delta: float) -> void:
	if cooldown_batida > 0.0:
		cooldown_batida -= delta

	if not ativo:
		if player_3d and player_3d.playing:
			player_3d.stop()
		return
	
	if player_3d and player_3d.stream and not player_3d.playing:
		player_3d.play()
	
	cronometro += delta
	if cronometro >= intervalo_pulsos:
		cronometro = 0.0
		if gerenciador and gerenciador.has_method("emitir_pulso_sonoro"):
			gerenciador.emitir_pulso_sonoro(global_position, intensidade_onda, tom_onda)

func _preparar_material_sonar() -> void:
	for no: Node in find_children("*", "MeshInstance3D", true, false):
		var malha := no as MeshInstance3D
		var mat_atual: Material = malha.get_active_material(0)
		if mat_atual is ShaderMaterial:
			if not material_gerador:
				material_gerador = (mat_atual as ShaderMaterial).duplicate() as ShaderMaterial
				_registrar_material_no_sonar(material_gerador)
			malha.material_override = material_gerador

func _registrar_material_no_sonar(mat: ShaderMaterial) -> void:
	for no: Node in get_tree().root.find_children("*", "", true, false):
		for prop: Dictionary in no.get_property_list():
			if prop.type == TYPE_ARRAY:
				var lista: Variant = no.get(prop.name)
				if lista is Array and not lista.is_empty() and lista[0] is ShaderMaterial:
					if not lista.has(mat):
						lista.append(mat)

func _atualizar_cor_shader() -> void:
	if not material_gerador or cores_estagios.is_empty():
		return
	var indice: int = clampi(estagio_atual, 0, cores_estagios.size() - 1)
	material_gerador.set_shader_parameter("cor_onda", cores_estagios[indice])

func _on_area_impacto_body_entered(body: Node3D) -> void:
	if not (body is RigidBody3D):
		return
	var vel: float = body.linear_velocity.length()
	if "velocidade_real" in body:
		vel = maxf(vel, body.velocidade_real)
	registrar_batida(body, vel, body.global_position)

func registrar_batida(objeto: Node3D, velocidade_impacto: float, _ponto: Vector3) -> void:
	if cooldown_batida > 0.0:
		return
	if velocidade_impacto < velocidade_minima_batida:
		return

	cooldown_batida = 0.35

	if som_batida and som_batida.stream:
		som_batida.stop()
		som_batida.pitch_scale = randf_range(0.92, 1.08)
		som_batida.play()

	if gerenciador and gerenciador.has_method("emitir_pulso_sonoro"):
		gerenciador.emitir_pulso_sonoro(global_position, 0.85, 0.8)

	if consertado:
		return
	if apenas_martelo and not objeto.is_in_group("martelo"):
		return

	estagio_atual += 1
	_atualizar_cor_shader()

	if estagio_atual >= cores_estagios.size() - 1:
		consertado = true
		if ligar_ao_consertar:
			alternar_estado(true)

func alternar_estado(ligar: bool) -> void:
	ativo = ligar
	if ativo and player_3d and player_3d.stream and not player_3d.playing:
		player_3d.play()
	elif not ativo and player_3d:
		player_3d.stop()
