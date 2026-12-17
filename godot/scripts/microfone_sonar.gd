extends Node

@export_group("Sensibilidade do Microfone")
@export_range(0.0005, 0.1, 0.0005) var limiar_microfone: float = 0.002
@export var sensibilidade_volume: float = 350.0
@export var intervalo_entre_pulsos: float = 0.18
@export var nome_bus_microfone: String = "Microfone"

var mic_player: AudioStreamPlayer = null
var camera_vr: Node3D = null
var player_referencia: Node3D = null
var gerenciador_sonar: Node = null
var analisador_espectro: AudioEffectSpectrumAnalyzerInstance = null
var ultima_cena: Node = null

var tempo_desde_ultimo_pulso: float = 0.0
var tempo_debug: float = 0.0
var captura_iniciada: bool = false

func _ready() -> void:
	mic_player = AudioStreamPlayer.new()
	mic_player.name = "AudioMicrofoneGlobal"
	mic_player.stream = AudioStreamMicrophone.new()
	add_child(mic_player)

	var bus_idx: int = AudioServer.get_bus_index(nome_bus_microfone)
	if bus_idx != -1:
		mic_player.bus = StringName(nome_bus_microfone)
		analisador_espectro = _obter_analisador_espectro(bus_idx)
	else:
		push_warning("[DEBUG MIC] Barramento '%s' não encontrado na aba Áudio." % nome_bus_microfone)

	if is_instance_valid(get_tree().current_scene):
		_atualizar_referencias_cena(get_tree().current_scene)

	await _iniciar_captura_microfone()

func _obter_analisador_espectro(bus_idx: int) -> AudioEffectSpectrumAnalyzerInstance:
	for i: int in range(AudioServer.get_bus_effect_count(bus_idx)):
		if AudioServer.get_bus_effect(bus_idx, i) is AudioEffectSpectrumAnalyzer:
			return AudioServer.get_bus_effect_instance(bus_idx, i) as AudioEffectSpectrumAnalyzerInstance
	return null

func _atualizar_referencias_cena(cena: Node) -> void:
	ultima_cena = cena
	player_referencia = null
	camera_vr = null
	gerenciador_sonar = null

	if not is_instance_valid(cena):
		return

	player_referencia = cena.find_child("Player", true, false) as Node3D
	if is_instance_valid(player_referencia):
		camera_vr = player_referencia.find_child("XRCamera3D", true, false) as Node3D
	if not is_instance_valid(camera_vr):
		camera_vr = cena.find_child("XRCamera3D", true, false) as Node3D

	gerenciador_sonar = cena.find_child("GerenciadorSonar", true, false)
	if not is_instance_valid(gerenciador_sonar):
		gerenciador_sonar = get_tree().get_first_node_in_group("gerenciador_sonar")

func _iniciar_captura_microfone() -> void:
	if OS.get_name() == "Android":
		var permissoes: PackedStringArray = OS.get_granted_permissions()
		if not permissoes.has("android.permission.RECORD_AUDIO"):
			OS.request_permissions()
			var resultado: Array = await get_tree().on_request_permissions_result
			if not resultado[1]:
				print("[DEBUG MIC] ERRO: Permissão RECORD_AUDIO negada no Quest.")
				return

	# Evita reatribuir input_device se já estiver em Default (no Android isso reinicia a captura)
	if AudioServer.input_device != "Default":
		AudioServer.input_device = "Default"

	await get_tree().create_timer(0.15).timeout
	if not is_inside_tree() or not is_instance_valid(mic_player):
		return

	if not mic_player.playing:
		mic_player.play()
	captura_iniciada = true
	print("[DEBUG MIC] Mic global ativo. Dispositivo: ", AudioServer.input_device, " | Bus: ", mic_player.bus, " | Tocando: ", mic_player.playing)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and captura_iniciada and is_instance_valid(mic_player):
		if not mic_player.playing:
			mic_player.play()

func _process(delta: float) -> void:
	tempo_desde_ultimo_pulso += delta
	tempo_debug += delta

	var cena_atual: Node = get_tree().current_scene
	if is_instance_valid(cena_atual) and cena_atual != ultima_cena:
		_atualizar_referencias_cena(cena_atual)

	var bus_idx: int = AudioServer.get_bus_index(nome_bus_microfone)
	if analisador_espectro == null and bus_idx != -1:
		analisador_espectro = _obter_analisador_espectro(bus_idx)

	if analisador_espectro == null:
		return

	var grave: float = analisador_espectro.get_magnitude_for_frequency_range(85.0, 420.0).length()
	var agudo: float = analisador_espectro.get_magnitude_for_frequency_range(950.0, 4800.0).length() * 2.2
	var energia_total: float = grave + agudo

	if tempo_debug >= 0.5:
		tempo_debug = 0.0
		if is_instance_valid(cena_atual) and (not is_instance_valid(gerenciador_sonar) or not is_instance_valid(camera_vr)):
			_atualizar_referencias_cena(cena_atual)
		var nome_cena: String = ultima_cena.name if is_instance_valid(ultima_cena) else "nenhuma"
		var pico_db: float = AudioServer.get_bus_peak_volume_left_db(bus_idx, 0) if bus_idx != -1 else -200.0
		print("[DEBUG MIC] Cena: ", nome_cena, " | Tocando: ", mic_player.playing, " | Pico dB: ", snappedf(pico_db, 0.1), " | Energia: ", snappedf(energia_total, 0.0001), " | Gerenciador: ", is_instance_valid(gerenciador_sonar))

	if energia_total > limiar_microfone and tempo_desde_ultimo_pulso >= intervalo_entre_pulsos:
		if not is_instance_valid(gerenciador_sonar) or not gerenciador_sonar.has_method("emitir_pulso_sonoro"):
			return

		var origem_voz: Vector3
		if is_instance_valid(camera_vr):
			origem_voz = camera_vr.global_position
		elif is_instance_valid(player_referencia):
			origem_voz = player_referencia.global_position + Vector3(0.0, 1.6, 0.0)
		else:
			return

		tempo_desde_ultimo_pulso = 0.0
		var nivel_volume: float = clampf((energia_total - limiar_microfone) * sensibilidade_volume, 0.0, 1.0)
		var tom_agudo: float = clampf(agudo / maxf(energia_total, 0.00001), 0.0, 1.0)
		gerenciador_sonar.emitir_pulso_sonoro(origem_voz, nivel_volume, tom_agudo, -1)
