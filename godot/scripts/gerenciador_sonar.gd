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
@export_range(0.0005, 0.1, 0.0005) var limiar_microfone: float = 0.002
@export var sensibilidade_volume: float = 300.0
@export var intervalo_entre_pulsos: float = 0.18
@export var player_referencia: Node3D
@export var mic_player: AudioStreamPlayer

@export_group("Passos do Jogador")
@export var passos_ativos: bool = true
@export var distancia_passo: float = 0.75 # metros por passo
@export var volume_passo: float = 0.35    # pulso mais suave que a voz
@export var camera_vr: Node3D             # arraste sua XRCamera3D aqui

var ultima_pos_horizontal: Vector2 = Vector2.ZERO
var distancia_acumulada: float = 0.0

var shader_pos_raio: Array[Vector4] = []
var shader_dados: Array[Vector4] = []

var intensidades_iniciais: PackedFloat32Array = PackedFloat32Array()
var alcances: PackedFloat32Array = PackedFloat32Array()
var velocidades: PackedFloat32Array = PackedFloat32Array()

var tempo_desde_ultimo_pulso: float = 0.0
var precisa_atualizar_shader: bool = false
var tempo_debug: float = 0.0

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
	print("[DEBUG SONAR] Materiais com shader encontrados: ", materiais_sonar.size())
	_enviar_arrays_para_shader()
	
	var bus_idx: int = AudioServer.get_bus_index("Microfone")
	if bus_idx != -1:
		analisador_espectro = AudioServer.get_bus_effect_instance(bus_idx, 0) as AudioEffectSpectrumAnalyzerInstance
	
	_iniciar_microfone_com_permissao()
	
	var ref_movimento: Node3D = camera_vr if camera_vr else player_referencia
	if ref_movimento:
		ultima_pos_horizontal = Vector2(ref_movimento.global_position.x, ref_movimento.global_position.z)

func _iniciar_microfone_com_permissao() -> void:
	if OS.get_name() == "Android":
		var permissoes: PackedStringArray = OS.get_granted_permissions()
		if not permissoes.has("android.permission.RECORD_AUDIO"):
			OS.request_permissions()
			if not get_tree().on_request_permissions_result.is_connected(_on_permissao_resultado):
				get_tree().on_request_permissions_result.connect(_on_permissao_resultado, CONNECT_ONE_SHOT)
			return
	
	call_deferred("_ativar_stream_microfone")

func _on_permissao_resultado(_permissao: String, concedida: bool) -> void:
	if concedida:
		call_deferred("_ativar_stream_microfone")

func _ativar_stream_microfone() -> void:
	if OS.get_name() == "Android":
		AudioServer.input_device = "Default"
	else:
		_selecionar_microfone_seguro()
	
	if not mic_player:
		print("[DEBUG MIC] ERRO: mic_player está nulo!")
		return
	
	if not mic_player.stream is AudioStreamMicrophone:
		mic_player.stream = AudioStreamMicrophone.new()
	
	if not mic_player.playing:
		mic_player.play()
	print("[DEBUG MIC] Microfone ativo. Tocando: ", mic_player.playing)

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
			emitir_pulso_sonoro(origem, 0.85, 1.0)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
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
	tempo_debug += delta
	
	if passos_ativos:
		var ref_movimento: Node3D = camera_vr if camera_vr else player_referencia
		if ref_movimento:
			var pos_atual := Vector2(ref_movimento.global_position.x, ref_movimento.global_position.z)
			var deslocamento: float = pos_atual.distance_to(ultima_pos_horizontal)
		
		# Ignora teletransportes maiores que 2m em um único frame
			if deslocamento < 2.0:
				distancia_acumulada += deslocamento
				if distancia_acumulada >= distancia_passo:
					distancia_acumulada = 0.0
				# Origem no chão (Y do Player), som grave (0.15) e volume suave
					var pos_chao := Vector3(pos_atual.x, player_referencia.global_position.y + 0.05, pos_atual.y)
					emitir_pulso_sonoro(pos_chao, volume_passo, 0.15)
					
			ultima_pos_horizontal = pos_atual
	
	# 1. Captura do microfone e disparo de novos pulsos
	if analisador_espectro and player_referencia:
		var grave: float = analisador_espectro.get_magnitude_for_frequency_range(85.0, 420.0).length()
		var agudo: float = analisador_espectro.get_magnitude_for_frequency_range(950.0, 4800.0).length() * 2.2
		var energia_total: float = grave + agudo
		
		if tempo_debug >= 0.5:
			tempo_debug = 0.0
			print("[DEBUG MIC] Energia: ", snappedf(energia_total, 0.0001), " | Limiar: ", limiar_microfone)
		
		if energia_total > limiar_microfone and tempo_desde_ultimo_pulso >= intervalo_entre_pulsos:
			var nivel_volume: float = clamp((energia_total - limiar_microfone) * sensibilidade_volume, 0.0, 1.0)
			var tom_agudo: float = clamp(agudo / max(energia_total, 0.00001), 0.0, 1.0)
			
			var origem_voz: Vector3 = player_referencia.global_position + Vector3(0, 1.6, 0)
			emitir_pulso_sonoro(origem_voz, nivel_volume, tom_agudo)
	
	# 2. Expansão das ondas ativas e envio para o shader
	var alguma_onda_ativa: bool = false
	for i: int in range(MAX_ONDAS):
		if shader_dados[i].x > 0.0:
			alguma_onda_ativa = true
			var novo_raio: float = shader_pos_raio[i].w + velocidades[i] * delta
			var alcance_max: float = max(alcances[i], 0.01)
			
			if novo_raio >= alcance_max:
				shader_pos_raio[i].w = 0.0
				shader_dados[i].x = 0.0
			else:
				shader_pos_raio[i].w = novo_raio
				var progresso: float = novo_raio / alcance_max
				shader_dados[i].x = intensidades_iniciais[i] * (1.0 - progresso)
			
			precisa_atualizar_shader = true
	
	if precisa_atualizar_shader:
		_enviar_arrays_para_shader()
		precisa_atualizar_shader = alguma_onda_ativa	
