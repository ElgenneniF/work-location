extends Node3D

@export_group("Emissão Periódica (Loop)")
@export var ativo: bool = true
@export var intervalo_loop: float = 1.2
@export var variacao_intervalo: float = 0.0 # Ex: 0.3 faz variar +/- 0.3s (bom para gotas)
@export_range(0.0, 1.0) var intensidade_loop: float = 0.45
@export_range(0.0, 1.0) var tom_loop: float = 0.8

@export_group("Áudio 3D")
@export var sons_loop: Array[AudioStream] = [] # Arraste seus arquivos .wav (Mono) aqui!
@export var ordem_aleatoria: bool = false      # False = sequência (tick-tock), True = aleatório (gotas)
@export var som_loop: AudioStreamPlayer3D      # Opcional: cria automaticamente se ficar vazio
@export var distancia_maxima_audio: float = 15.0

var gerenciador: Node
var cronometro: float = 0.0
var proximo_disparo: float = 0.0
var indice_som_atual: int = 0

func _ready() -> void:
	gerenciador = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not gerenciador:
		gerenciador = get_tree().current_scene.find_child("GerenciadorSonar", true, false)
	
	if not som_loop:
		som_loop = get_node_or_null("AudioStreamPlayer3D")
	if not som_loop:
		som_loop = AudioStreamPlayer3D.new()
		som_loop.name = "AudioStreamPlayer3D"
		som_loop.unit_size = 1.5
		som_loop.max_distance = distancia_maxima_audio
		som_loop.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(som_loop)
	
	# Se você já tinha colocado um stream direto no AudioStreamPlayer3D filho e deixou a lista vazia, reaproveita ele
	if sons_loop.is_empty() and som_loop.stream:
		sons_loop.append(som_loop.stream)
	
	_calcular_proximo_intervalo()

func _process(delta: float) -> void:
	if not ativo:
		return
	
	cronometro += delta
	if cronometro >= proximo_disparo:
		cronometro = 0.0
		_calcular_proximo_intervalo()
		_emitir_pulso()

func _calcular_proximo_intervalo() -> void:
	if variacao_intervalo > 0.0:
		proximo_disparo = max(0.1, intervalo_loop + randf_range(-variacao_intervalo, variacao_intervalo))
	else:
		proximo_disparo = intervalo_loop

func _obter_proximo_audio() -> AudioStream:
	if sons_loop.is_empty():
		return null
	
	if ordem_aleatoria and sons_loop.size() > 1:
		var novo_indice: int = randi() % sons_loop.size()
		# Evita repetir exatamente o mesmo som duas vezes seguidas
		if novo_indice == indice_som_atual:
			novo_indice = (novo_indice + 1) % sons_loop.size()
		indice_som_atual = novo_indice
		return sons_loop[indice_som_atual]
	else:
		var stream_escolhido: AudioStream = sons_loop[indice_som_atual]
		indice_som_atual = (indice_som_atual + 1) % sons_loop.size()
		return stream_escolhido

func _emitir_pulso() -> void:
	var stream_atual: AudioStream = _obter_proximo_audio()
	if som_loop and stream_atual:
		som_loop.stop()
		som_loop.stream = stream_atual
		som_loop.volume_db = lerpf(-14.0, 0.0, intensidade_loop)
		som_loop.pitch_scale = randf_range(0.96, 1.04)
		som_loop.play()
	
	if gerenciador:
		gerenciador.emitir_pulso_sonoro(global_position, intensidade_loop, tom_loop)
