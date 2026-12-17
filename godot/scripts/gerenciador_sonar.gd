extends Node

const ONDAS_POR_EMISSOR: int = 8
const MAX_EMISSORES: int = 8
const MAX_SLOTS_TOTAIS: int = ONDAS_POR_EMISSOR * MAX_EMISSORES # 64 slots

@export_group("Tamanho e Tempo (Voz e Objetos)")
@export var alcance_minimo: float = 2.5
@export var alcance_maximo: float = 8.5
@export var duracao_grave: float = 1.05
@export var duracao_agudo: float = 0.45

@export_group("Espessura do Anel (Voz e Objetos)")
@export var espessura_grave: float = 0.55
@export var espessura_agudo: float = 0.10

@export_group("Microfone")
@export var microfone_ativo: bool = true
@export_range(0.0005, 0.1, 0.0005) var limiar_microfone: float = 0.002
@export var sensibilidade_volume: float = 350.0
@export var intervalo_entre_pulsos_mic: float = 0.5

@export_group("Passos do Jogador - Frequência e Áudio")
@export var passos_ativos: bool = true
@export var distancia_passo: float = 0.95
@export var sons_passos: Array[AudioStream] = []
@export_range(-40.0, 6.0) var volume_audio_passo_db: float = -6.0
@export var player_audio_passo: AudioStreamPlayer3D

@export_group("Passos do Jogador - Onda Visual")
@export var raio_alcance_passo: float = 2.8
@export var velocidade_onda_passo: float = 3.2
@export var espessura_onda_passo: float = 0.35
@export_range(0.1, 1.5) var brilho_onda_passo: float = 0.75

var player_referencia: Node3D
var camera_vr: Node3D
var ultima_cena: Node = null

var mic_player: AudioStreamPlayer
var analisador_espectro: AudioEffectSpectrumAnalyzerInstance
var tempo_desde_ultimo_pulso_mic: float = 0.0
var tempo_debug: float = 0.0

# Estado da calibração / leitura em tempo real
var ultima_energia_mic: float = 0.0
var pausar_pulsos_voz: bool = false
var microfone_calibrado: bool = false
var ruido_base_calibrado: float = 0.0005
var limiar_base_calibrado: float = 0.002
var energia_fala_calibrada: float = 0.006
var sensibilidade_base_calibrada: float = 350.0
var multiplicador_sensibilidade: float = 1.0

var ultima_pos_horizontal: Vector2 = Vector2.ZERO
var distancia_acumulada: float = 0.0
var indice_passo_atual: int = 0

var shader_pos_raio: Array[Vector4] = []
var shader_dados: Array[Vector4] = []

var intensidades_iniciais: PackedFloat32Array = PackedFloat32Array()
var alcances: PackedFloat32Array = PackedFloat32Array()
var velocidades: PackedFloat32Array = PackedFloat32Array()

# Mapeia cada ID de objeto/emissor para um bloco exclusivo de 8 ondas (0..7)
var emissores_ids: PackedInt64Array = PackedInt64Array()
var ponteiro_anel_emissor: PackedInt32Array = PackedInt32Array()

var precisa_atualizar_shader: bool = false
var materiais_sonar: Array[ShaderMaterial] = []

func _ready() -> void:
	add_to_group("gerenciador_sonar")
	_limpar_slots()

	limiar_base_calibrado = limiar_microfone
	sensibilidade_base_calibrada = sensibilidade_volume

	if not is_instance_valid(player_audio_passo):
		player_audio_passo = AudioStreamPlayer3D.new()
		player_audio_passo.name = "AudioPassos3D"
		player_audio_passo.unit_size = 2.0
		player_audio_passo.max_distance = 12.0
		add_child(player_audio_passo)

	_configurar_no_microfone()

	if get_tree().current_scene:
		_vincular_cena_atual(get_tree().current_scene)

	if microfone_ativo:
		await _iniciar_captura_microfone()

func _limpar_slots() -> void:
	shader_pos_raio.resize(MAX_SLOTS_TOTAIS)
	shader_pos_raio.fill(Vector4.ZERO)
	shader_dados.resize(MAX_SLOTS_TOTAIS)
	shader_dados.fill(Vector4.ZERO)

	intensidades_iniciais.resize(MAX_SLOTS_TOTAIS)
	intensidades_iniciais.fill(0.0)
	alcances.resize(MAX_SLOTS_TOTAIS)
	alcances.fill(0.0)
	velocidades.resize(MAX_SLOTS_TOTAIS)
	velocidades.fill(8.0)

	emissores_ids.resize(MAX_EMISSORES)
	emissores_ids.fill(0)
	ponteiro_anel_emissor.resize(MAX_EMISSORES)
	ponteiro_anel_emissor.fill(0)

func _configurar_no_microfone() -> void:
	mic_player = find_child("AudioMicrofone", true, false) as AudioStreamPlayer
	if not is_instance_valid(mic_player):
		mic_player = AudioStreamPlayer.new()
		mic_player.name = "AudioMicrofone"
		add_child(mic_player)

	if not (mic_player.stream is AudioStreamMicrophone):
		mic_player.stream = AudioStreamMicrophone.new()

	var bus_idx: int = AudioServer.get_bus_index("Microfone")
	if bus_idx != -1:
		mic_player.bus = "Microfone"
		analisador_espectro = AudioServer.get_bus_effect_instance(bus_idx, 0) as AudioEffectSpectrumAnalyzerInstance
	else:
		push_warning("[DEBUG MIC] Barramento 'Microfone' não encontrado!")

func _iniciar_captura_microfone() -> void:
	if OS.get_name() == "Android":
		var permissoes: PackedStringArray = OS.get_granted_permissions()
		if not permissoes.has("android.permission.RECORD_AUDIO"):
			OS.request_permissions()
			var resultado: Array = await get_tree().on_request_permissions_result
			if not resultado[1]:
				print("[DEBUG MIC] ERRO: Permissão RECORD_AUDIO negada no Quest.")
				return
		if AudioServer.input_device != "Default":
			AudioServer.input_device = "Default"
	else:
		var dispositivos: PackedStringArray = AudioServer.get_input_device_list()
		var vr_ativo: bool = XRServer.primary_interface != null and XRServer.primary_interface.is_initialized()
		var escolhido: String = "Default"

		if vr_ativo:
			for nome: String in dispositivos:
				if "Oculus" in nome or "Quest" in nome or "Headset" in nome or "Index" in nome or "Vive" in nome:
					escolhido = nome
					break

		if AudioServer.input_device != escolhido:
			AudioServer.input_device = escolhido

	mic_player.stop()
	await get_tree().create_timer(0.15).timeout
	if not is_inside_tree():
		return
	mic_player.play()
	print("[DEBUG MIC] Mic global ativo. Dispositivo: ", AudioServer.input_device, " | Bus: ", mic_player.bus, " | Tocando: ", mic_player.playing)

func _vincular_cena_atual(cena: Node) -> void:
	ultima_cena = cena
	_limpar_slots()
	materiais_sonar.clear()

	player_referencia = cena.find_child("Player", true, false) as Node3D
	camera_vr = null
	if is_instance_valid(player_referencia):
		camera_vr = player_referencia.find_child("XRCamera3D", true, false) as Node3D
	if not is_instance_valid(camera_vr):
		camera_vr = cena.find_child("XRCamera3D", true, false) as Node3D

	_coletar_materiais(cena)
	_enviar_arrays_para_shader(0)

	distancia_acumulada = 0.0
	var ref_movimento: Node3D = camera_vr if is_instance_valid(camera_vr) else player_referencia
	if is_instance_valid(ref_movimento):
		ultima_pos_horizontal = Vector2(ref_movimento.global_position.x, ref_movimento.global_position.z)

	print("[DEBUG SONAR] Cena vinculada: ", cena.name, " | Materiais: ", materiais_sonar.size(), " | Player: ", is_instance_valid(player_referencia))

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

func _enviar_arrays_para_shader(limite_ativo: int) -> void:
	for mat: ShaderMaterial in materiais_sonar:
		if is_instance_valid(mat):
			mat.set_shader_parameter("total_ondas_ativas", limite_ativo)
			mat.set_shader_parameter("sonar_pos_raio", shader_pos_raio)
			mat.set_shader_parameter("sonar_dados", shader_dados)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var origem: Vector3 = player_referencia.global_position if is_instance_valid(player_referencia) else Vector3.ZERO
		if event.button_index == MOUSE_BUTTON_LEFT:
			emitir_pulso_sonoro(origem, 0.85, 1.0, -1)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			emitir_pulso_sonoro(origem, 0.85, 0.0, -1)

func _obter_bloco_emissor(id_emissor: int) -> int:
	for b: int in range(MAX_EMISSORES):
		if emissores_ids[b] == id_emissor:
			return b

	for b: int in range(MAX_EMISSORES):
		var inicio_bloco: int = b * ONDAS_POR_EMISSOR
		var bloco_vazio: bool = true
		for k: int in range(ONDAS_POR_EMISSOR):
			if shader_dados[inicio_bloco + k].x > 0.0:
				bloco_vazio = false
				break
		if bloco_vazio:
			emissores_ids[b] = id_emissor
			ponteiro_anel_emissor[b] = 0
			return b

	for b: int in range(MAX_EMISSORES):
		if emissores_ids[b] != -1 and emissores_ids[b] != -2:
			var inicio_bloco: int = b * ONDAS_POR_EMISSOR
			for k: int in range(ONDAS_POR_EMISSOR):
				shader_pos_raio[inicio_bloco + k].w = 0.0
				shader_dados[inicio_bloco + k].x = 0.0
			emissores_ids[b] = id_emissor
			ponteiro_anel_emissor[b] = 0
			return b

	return 0

func _obter_slot_exclusivo(id_emissor: int) -> int:
	var bloco: int = _obter_bloco_emissor(id_emissor)
	var inicio_bloco: int = bloco * ONDAS_POR_EMISSOR

	for k: int in range(ONDAS_POR_EMISSOR):
		var slot: int = inicio_bloco + k
		if shader_dados[slot].x <= 0.0:
			return slot

	var offset: int = ponteiro_anel_emissor[bloco]
	ponteiro_anel_emissor[bloco] = (offset + 1) % ONDAS_POR_EMISSOR
	return inicio_bloco + offset

## id_emissor: -1 = Voz | -2 = Passos | -3 = Palma | get_instance_id() = Objeto
func emitir_pulso_sonoro(origem: Vector3, nivel_volume: float, tom_agudo: float = 0.5, id_emissor: int = 0) -> void:
	var vol: float = clampf(nivel_volume, 0.0, 1.0)
	var tom: float = clampf(tom_agudo, 0.0, 1.0)

	var alcance_onda: float = lerpf(alcance_minimo, alcance_maximo, vol)
	var duracao_onda: float = maxf(lerpf(duracao_grave, duracao_agudo, tom), 0.05)
	var espessura_onda: float = lerpf(espessura_grave, espessura_agudo, tom)
	var int_inicial: float = lerpf(0.65, 1.35, vol)
	var vel_onda: float = alcance_onda / duracao_onda

	emitir_pulso_personalizado(origem, alcance_onda, vel_onda, espessura_onda, int_inicial, id_emissor)

func emitir_pulso_personalizado(origem: Vector3, raio_max: float, velocidade_expansao: float, espessura: float, brilho_inicial: float, id_emissor: int = 0) -> void:
	if materiais_sonar.is_empty() and is_instance_valid(get_tree().current_scene):
		_coletar_materiais(get_tree().current_scene)

	var id_real: int = id_emissor if id_emissor != 0 else get_instance_id()
	var idx: int = _obter_slot_exclusivo(id_real)

	shader_pos_raio[idx] = Vector4(origem.x, origem.y, origem.z, 0.0)
	shader_dados[idx] = Vector4(brilho_inicial, espessura, 0.0, 0.0)

	intensidades_iniciais[idx] = brilho_inicial
	alcances[idx] = maxf(raio_max, 0.1)
	velocidades[idx] = maxf(velocidade_expansao, 0.1)

	precisa_atualizar_shader = true

func _executar_passo(pos_chao: Vector3) -> void:
	emitir_pulso_personalizado(
		pos_chao,
		raio_alcance_passo,
		velocidade_onda_passo,
		espessura_onda_passo,
		brilho_onda_passo,
		-2
	)

	if not sons_passos.is_empty() and is_instance_valid(player_audio_passo):
		var stream_passo: AudioStream = sons_passos[indice_passo_atual]
		indice_passo_atual = (indice_passo_atual + 1) % sons_passos.size()

		if stream_passo:
			player_audio_passo.global_position = pos_chao
			player_audio_passo.stream = stream_passo
			player_audio_passo.volume_db = volume_audio_passo_db
			player_audio_passo.pitch_scale = randf_range(0.95, 1.05)
			player_audio_passo.play()

# --- API DE CALIBRAÇÃO DO MICROFONE ---

func microfone_esta_pronto() -> bool:
	return microfone_ativo and is_instance_valid(mic_player) and mic_player.playing and is_instance_valid(analisador_espectro)

func obter_energia_microfone() -> float:
	return ultima_energia_mic

func aplicar_calibracao_microfone(media_silencio: float, desvio_silencio: float, media_fala: float, pico_fala: float) -> Dictionary:
	var margem_ruido: float = maxf(desvio_silencio * 2.5, media_silencio * 0.35 + 0.00015)
	var piso_ruido: float = media_silencio + margem_ruido
	var diferenca_minima: float = maxf(0.0003, desvio_silencio * 1.5)

	if media_fala <= media_silencio + diferenca_minima or pico_fala <= piso_ruido * 1.05:
		return {
			"sucesso": false,
			"motivo": "Diferença muito pequena entre silêncio e voz.\nFale um pouco mais alto ou verifique o microfone."
		}

	# Usa a média do silêncio + margem de segurança (nunca ultrapassando 55% do caminho até a fala)
	var limiar_sugerido: float = maxf(piso_ruido, lerpf(media_silencio, media_fala, 0.22))
	var teto_inicial: float = maxf(0.0002, lerpf(media_silencio, media_fala, 0.55))

	ruido_base_calibrado = maxf(media_silencio, 0.0)
	energia_fala_calibrada = maxf(media_fala, limiar_sugerido + 0.0003)
	limiar_base_calibrado = clampf(limiar_sugerido, 0.0002, minf(0.1, teto_inicial))

	# Faz a fala normal calibrada atingir ~0.75 de volume (sobrando margem para sussurros e gritos)
	var faixa_fala: float = maxf(energia_fala_calibrada - limiar_base_calibrado, 0.0005)
	sensibilidade_base_calibrada = clampf(0.75 / faixa_fala, 5.0, 2000.0)

	multiplicador_sensibilidade = 1.0
	microfone_calibrado = true
	_reaplicar_multiplicador_sensibilidade()

	print("[DEBUG MIC] Calibrado! Silêncio: ", snappedf(media_silencio, 0.0001),
		" | Fala: ", snappedf(media_fala, 0.0001),
		" | Limiar: ", snappedf(limiar_microfone, 0.0001),
		" | Sens: ", snappedf(sensibilidade_volume, 0.1))

	return {
		"sucesso": true,
		"media_silencio": media_silencio,
		"media_fala": media_fala,
		"limiar": limiar_microfone,
		"sensibilidade": sensibilidade_volume
	}

func ajustar_sensibilidade_usuario(delta_mult: float) -> float:
	multiplicador_sensibilidade = clampf(multiplicador_sensibilidade + delta_mult, 0.4, 2.5)
	_reaplicar_multiplicador_sensibilidade()
	return multiplicador_sensibilidade

func _reaplicar_multiplicador_sensibilidade() -> void:
	var mult: float = clampf(multiplicador_sensibilidade, 0.4, 2.5)
	sensibilidade_volume = clampf(sensibilidade_base_calibrada * mult, 5.0, 2500.0)

	if mult >= 1.0:
		# Mais sensível: aproxima o limiar da média do silêncio sem descer abaixo dela
		var t: float = clampf((mult - 1.0) / 1.5, 0.0, 1.0)
		limiar_microfone = lerpf(limiar_base_calibrado, ruido_base_calibrado + 0.0001, t * 0.55)
	else:
		# Menos sensível: sobe o limiar para ignorar ruídos mais fortes
		var t: float = clampf((1.0 - mult) / 0.6, 0.0, 1.0)
		var teto_limiar: float = maxf(limiar_base_calibrado, lerpf(ruido_base_calibrado, energia_fala_calibrada, 0.6))
		limiar_microfone = lerpf(limiar_base_calibrado, teto_limiar, t * 0.6)

# --- LOOP PRINCIPAL ---

func _processar_microfone(delta: float) -> void:
	if not microfone_ativo:
		ultima_energia_mic = 0.0
		return

	tempo_desde_ultimo_pulso_mic += delta
	tempo_debug += delta

	if not is_instance_valid(analisador_espectro):
		var bus_idx: int = AudioServer.get_bus_index("Microfone")
		if bus_idx != -1:
			analisador_espectro = AudioServer.get_bus_effect_instance(bus_idx, 0) as AudioEffectSpectrumAnalyzerInstance
		ultima_energia_mic = 0.0
		return

	var grave: float = analisador_espectro.get_magnitude_for_frequency_range(85.0, 420.0).length()
	var agudo: float = analisador_espectro.get_magnitude_for_frequency_range(950.0, 4800.0).length() * 2.2
	var energia_total: float = grave + agudo
	ultima_energia_mic = energia_total

	if tempo_debug >= 0.5:
		tempo_debug = 0.0
		var bus_idx: int = AudioServer.get_bus_index("Microfone")
		var pico_db: float = AudioServer.get_bus_peak_volume_left_db(bus_idx, 0) if bus_idx != -1 else -200.0
		var nome_cena: String = ultima_cena.name if is_instance_valid(ultima_cena) else "nenhuma"
		print("[DEBUG MIC] Cena: ", nome_cena,
			" | Tocando: ", mic_player.playing if is_instance_valid(mic_player) else false,
			" | Pico dB: ", snappedf(pico_db, 0.1),
			" | Energia: ", snappedf(energia_total, 0.0001),
			" | Limiar: ", snappedf(limiar_microfone, 0.0001),
			" | Sens: ", snappedf(sensibilidade_volume, 0.1))

	if pausar_pulsos_voz:
		return

	if energia_total > limiar_microfone and tempo_desde_ultimo_pulso_mic >= intervalo_entre_pulsos_mic:
		tempo_desde_ultimo_pulso_mic = 0.0
		var nivel_volume: float = clampf((energia_total - limiar_microfone) * sensibilidade_volume, 0.0, 1.0)
		var tom_agudo: float = clampf(agudo / maxf(energia_total, 0.00001), 0.0, 1.0)

		var origem_voz: Vector3 = Vector3.ZERO
		if is_instance_valid(camera_vr):
			origem_voz = camera_vr.global_position
		elif is_instance_valid(player_referencia):
			origem_voz = player_referencia.global_position + Vector3(0.0, 1.6, 0.0)

		emitir_pulso_sonoro(origem_voz, nivel_volume, tom_agudo, -1)

func _process(delta: float) -> void:
	# 1. Detecta automaticamente quando você muda de cena (TelaInicio -> escritorio -> próximas)
	var cena_atual: Node = get_tree().current_scene
	if is_instance_valid(cena_atual) and cena_atual != ultima_cena:
		_vincular_cena_atual(cena_atual)

	# 2. Microfone contínuo
	_processar_microfone(delta)

	# 3. Passos do jogador (Bloco próprio de até 8 ondas, id = -2)
	if passos_ativos and is_instance_valid(player_referencia):
		var ref_movimento: Node3D = camera_vr if is_instance_valid(camera_vr) else player_referencia
		if is_instance_valid(ref_movimento):
			var pos_atual := Vector2(ref_movimento.global_position.x, ref_movimento.global_position.z)
			var deslocamento: float = pos_atual.distance_to(ultima_pos_horizontal)

			if deslocamento < 2.0:
				distancia_acumulada += deslocamento
				if distancia_acumulada >= distancia_passo:
					distancia_acumulada = 0.0
					var pos_chao := Vector3(pos_atual.x, player_referencia.global_position.y + 0.05, pos_atual.y)
					_executar_passo(pos_chao)

			ultima_pos_horizontal = pos_atual

	# 4. Expansão das ondas ativas e envio para o shader
	var alguma_onda_ativa: bool = false
	var maior_indice_ativo: int = 0

	for i: int in range(MAX_SLOTS_TOTAIS):
		if shader_dados[i].x > 0.0:
			alguma_onda_ativa = true
			maior_indice_ativo = i + 1
			var novo_raio: float = shader_pos_raio[i].w + velocidades[i] * delta
			var alcance_max: float = maxf(alcances[i], 0.01)

			if novo_raio >= alcance_max:
				shader_pos_raio[i].w = 0.0
				shader_dados[i].x = 0.0
			else:
				shader_pos_raio[i].w = novo_raio
				var progresso: float = novo_raio / alcance_max
				shader_dados[i].x = intensidades_iniciais[i] * (1.0 - progresso)

			precisa_atualizar_shader = true

	if precisa_atualizar_shader:
		_enviar_arrays_para_shader(maior_indice_ativo)
		precisa_atualizar_shader = alguma_onda_ativa
