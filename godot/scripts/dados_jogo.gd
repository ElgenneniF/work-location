extends Node

var altura_alvo: float = 1.65      # Altura padrão dos olhos no jogo (em metros)
var altura_real_vr: float = 1.65   # Altura medida do capacete VR
var offset_y_vr: float = 0.0       # Diferença aplicada no XROrigin3D
var tempo_partida: float = 0.0

func _ready() -> void:
	var xr_interface := XRServer.find_interface("OpenXR")
	if xr_interface:
		if not xr_interface.is_initialized():
			xr_interface.initialize()
		if xr_interface.is_initialized():
			get_viewport().use_xr = true
