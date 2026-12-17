extends Node3D

var xr_interface: XRInterface

func _ready() -> void:
	
	xr_interface = XRServer.find_interface("OpenXR")
	if xr_interface and xr_interface.is_initialized():
		print("OpenXR iniciado com sucesso!")
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
	else:
		print("Headset VR não detectado. Ativando modo PC.")
		# Procura o nó do jogador independentemente de se chamar Player ou XROrigin3D
		var player = find_child("Player", true, false)
		if not player:
			player = find_child("XROrigin3D", true, false)
		
		if player and player.has_method("ativar_modo_pc"):
			player.ativar_modo_pc()
	
	for no: Node in get_tree().current_scene.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = no as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			print("MALHA VAZIA ENCONTRADA EM: ", mi.get_path(), " | Recurso: ", mi.mesh)

func _process(delta: float) -> void:
	DadosJogo.tempo_partida += delta
