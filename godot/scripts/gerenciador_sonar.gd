extends Node

const MAX_ONDAS: int = 8

@export_group("Tamanho e Tempo (Compacto)")
@export var alcance_minimo: float = 2.5
@export var alcance_maximo: float = 8.5
@export var duracao_grave: float = 1.05
@export var duracao_agudo: float = 0.45

@export_group("Espessura do Anel")
@export var espessura_grave: float = 0.55
@export var espessura_agudo: float = 0.10

@export_group("Microfone e Referências")
@export_range(0.0005, 0.1, 0.0005) var limiar_microfone: float = 0.004
@export var sensibilidade_volume: float = 180.0
@export var intervalo_entre_pulsos: float = 0.18
@export var player_referencia: Node3D
@export var mic_player: AudioStreamPlayer

var shader_pos_raio: Array[Vector4] = []
var shader_dados: Array[Vector4] = []

var intensidades_iniciais: PackedFloat32Array = PackedFloat32Array()
var alcances: PackedFloat32Array = PackedFloat32Array()
var velocidades: PackedFloat32Array = PackedFloat32Array()

var tempo_desde_ultimo_pulso: float = 0.0
var precisa_atualizar_shader: bool = false

var analisador_espectro: AudioEffectSpectrumAnalyzerInstance
var materiais_sonar: Array[ShaderMaterial] = []

func _ready() -> void:
	shader_pos_raio.resize(MAX_ONDAS)
	shader_pos_raio.fill(Vector4.ZERO)
	shader_dados.resize(MAX_ONDAS)
	shader_dados.fill(Vector4.ZERO)
	
	intensidades_iniciais.resize(MAX_ONDAS)
	intensidades_iniciais.fill(0.0)
	alcances.resize(MAX_ONDAS)
	alcances.fill(0.0)
	velocidades.resize(MAX_ONDAS)
	velocidades.fill(8.0)
	
	if not player_referencia:
		player_referencia = get_tree().current_scene.find_child("Player", true, false)
	if not mic_player:
		mic_player = find_child("AudioStreamPlayer", true, false)
	
	_coletar_materiais(get_tree().current_scene)
	_enviar_arrays_para_shader()
	_selecionar_microfone_seguro()
	
	var bus_idx: int = AudioServer.get_bus_index("Microfone")
	if bus_idx != -1:
		analisador_espectro = AudioServer.get_bus_effect_instance(bus_idx, 0) as AudioEffectSpectrumAnalyzerInstance

func _selecionar_microfone_seguro() -> void:
	var dispositivos: PackedStringArray = AudioServer.get_input_device_list()
	var vr_ativo: bool = XRServer.primary_interface != null and XRServer.primary_interface.is_initialized()
	var escolhido: String = "Default"
	
	if vr_ativo:
		for nome: String in dispositivos:
			if "Oculus" in nome or "Quest" in nome or "Index" in nome or "Vive" in nome:
				escolhido = nome
				break
	else:
		for nome: String in dispositivos:
			var eh_virtual: bool = "Oculus" in nome or "Virtual" in nome or "Stereo Mix" in nome or "Mixagem" in nome
			if nome != "Default" and not eh_virtual:
				escolhido = nome
				break
	
	if AudioServer.input_device != escolhido:
		AudioServer.input_device = escolhido
	
	if mic_player and not mic_player.playing:
		mic_player.play()

func _coletar_materiais(no: Node) -> void:
	if no is MeshInstance3D:
		if no.material_override is ShaderMaterial and not materiais_sonar.has(no.material_override):
			materiais_sonar.append(no.material_override)
		for i: int in range(no.get_surface_override_material_count()):
			var mat_override: Material = no.get_surface_override_material(i)
			if mat_override is ShaderMaterial and not materiais_sonar.has(mat_override):
				materiais_sonar.append(mat_override)
		if no.mesh:
			for i: int in range(no.mesh.get_surface_count()):
				var mat_mesh: Material = no.mesh.surface_get_material(i)
				if mat_mesh is ShaderMaterial and not materiais_sonar.has(mat_mesh):
					materiais_sonar.append(mat_mesh)
	for filho: Node in no.get_children():
		_coletar_materiais(filho)

func _enviar_arrays_para_shader() -> void:
	for mat: ShaderMaterial in materiais_sonar:
		mat.set_shader_parameter("sonar_pos_raio", shader_pos_raio)
		mat.set_shader_parameter("sonar_dados", shader_dados)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var origem: Vector3 = player_referencia.global_position if player_referencia else Vector3.ZERO
		if event.button_index == MOUSE_BUTTON_LEFT:
			# Clique esquerdo: agudo (fino, rápido e muito breve)
			emitir_pulso_sonoro(origem, 0.85, 1.0)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			# Clique direito: grave (grosso, mais cadenciado e curto)
			emitir_pulso_sonoro(origem, 0.85, 0.0)

## nivel_volume: 0.0 a 1.0 | tom_agudo: 0.0 (grave) a 1.0 (agudo)
func emitir_pulso_sonoro(origem: Vector3, nivel_volume: float, tom_agudo: float = 0.5) -> void:
	var indice_escolhido: int = 0
	var menor_intensidade: float = INF
	
	for i: int in range(MAX_ONDAS):
		var intensidade_atual: float = shader_dados[i].x
		if intensidade_atual <= 0.0:
			indice_escolhido = i
			break
		if intensidade_atual < menor_intensidade:
			menor_intensidade = intensidade_atual
			indice_escolhido = i
	
	var vol: float = clamp(nivel_volume, 0.0, 1.0)
	var tom: float = clamp(tom_agudo, 0.0, 1.0)
	
	var alcance_onda: float = lerpf(alcance_minimo, alcance_maximo, vol)
	var duracao_onda: float = max(lerpf(duracao_grave, duracao_agudo, tom), 0.05)
	var espessura_onda: float = lerpf(espessura_grave, espessura_agudo, tom)
	var int_inicial: float = lerpf(0.65, 1.35, vol)
	
	shader_pos_raio[indice_escolhido] = Vector4(origem.x, origem.y, origem.z, 0.0)
	shader_dados[indice_escolhido] = Vector4(int_inicial, espessura_onda, 0.0, 0.0)
	
	intensidades_iniciais[indice_escolhido] = int_inicial
	alcances[indice_escolhido] = alcance_onda
	velocidades[indice_escolhido] = alcance_onda / duracao_onda
	
	tempo_desde_ultimo_pulso = 0.0
	precisa_atualizar_shader = true

func _process(delta: float) -> void:
	tempo_desde_ultimo_pulso += delta
	
	if analisador_espectro and player_referencia:
		var grave: float = analisador_espectro.get_magnitude_for_frequency_range(85.0, 420.0).length()
		var agudo: float = analisador_espectro.get_magnitude_for_frequency_range(950.0, 4800.0).length() * 2.2
		var energia_total: float = grave + agudo
		
		if energia_total > limiar_microfone and tempo_desde_ultimo_pulso >= intervalo_entre_pulsos:
			var nivel_volume: float = clamp((energia_total - limiar_microfone) * sensibilidade_volume, 0.0, 1.0)
			var tom_agudo: float = clamp(agudo / max(energia_total, 0.00001), 0.0, 1.0)
			
			var origem_voz: Vector3 = player_referencia.global_position + Vector3(0, 1.6, 0)
			emitir_pulso_sonoro(origem_voz, nivel_volume, tom_agudo)

	var alguma_onda_ativa: bool = false
	
	for i: int in range(MAX_ONDAS):
		var pos_r: Vector4 = shader_pos_raio[i]
		var dados: Vector4 = shader_dados[i]
		
		if dados.x > 0.0:
			pos_r.w += velocidades[i] * delta
			var progresso: float = clamp(pos_r.w / max(alcances[i], 0.01), 0.0, 1.0)
			
			if progresso >= 1.0:
				dados.x = 0.0
			else:
				# Curva quadrática faz a onda apagar mais rápido no final sem rastro fantasma
				dados.x = pow(1.0 - progresso, 1.6) * intensidades_iniciais[i]
				alguma_onda_ativa = true
			
			shader_pos_raio[i] = pos_r
			shader_dados[i] = dados
	
	if alguma_onda_ativa or precisa_atualizar_shader:
		_enviar_arrays_para_shader()
		precisa_atualizar_shader = alguma_onda_ativa
