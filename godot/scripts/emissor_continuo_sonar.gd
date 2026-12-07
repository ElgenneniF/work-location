extends Node3D

@export_group("Configuração do Som Constante")
@export var ativo: bool = true
@export var arquivo_audio: AudioStream         # Arquivo .wav (Mono) com Loop ativado na importação
@export_range(-40.0, 6.0) var volume_db: float = -4.0
@export var distancia_maxima_audio: float = 12.0
@export var unit_size_audio: float = 1.0

@export_group("Ondas do Sonar")
@export var intervalo_pulsos: float = 0.35     # Frequência das ondas (0.25 a 0.50 cria fluxo contínuo)
@export_range(0.0, 1.0) var intensidade_onda: float = 0.35 # Alcance curto para não engolir o mapa todo
@export_range(0.0, 1.0) var tom_onda: float = 0.65         # Define espessura e velocidade da onda

var gerenciador: Node
var player_3d: AudioStreamPlayer3D
var cronometro: float = 0.0

func _ready() -> void:
	gerenciador = get_tree().get_first_node_in_group("gerenciador_sonar")
	if not gerenciador:
		gerenciador = get_tree().current_scene.find_child("GerenciadorSonar", true, false)
	
	player_3d = get_node_or_null("AudioStreamPlayer3D")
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

func _process(delta: float) -> void:
	if not ativo:
		if player_3d and player_3d.playing:
			player_3d.stop()
		return
	
	# Garante que o áudio contínuo nunca pare se o arquivo não tiver loop interno
	if player_3d and player_3d.stream and not player_3d.playing:
		player_3d.play()
	
	cronometro += delta
	if cronometro >= intervalo_pulsos:
		cronometro = 0.0
		if gerenciador:
			gerenciador.emitir_pulso_sonoro(global_position, intensidade_onda, tom_onda)

## Chame esta função de outro script (ex: um interruptor) para ligar/desligar a máquina
func alternar_estado(ligar: bool) -> void:
	ativo = ligar
	if ativo and player_3d and player_3d.stream and not player_3d.playing:
		player_3d.play()
	elif not ativo and player_3d:
		player_3d.stop()
