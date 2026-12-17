extends Node3D

var tela_mesh: MeshInstance3D
var corpo_tela: StaticBody3D
var subviewport: SubViewport
var camera: XRCamera3D

var maos_vr: Array[XRController3D] = []
var raios_vr: Dictionary = {} # XRController3D -> RayCast3D
var lasers_vr: Dictionary = {} # XRController3D -> MeshInstance3D
var mao_apontando_atual: XRController3D = null

var em_vr: bool = false
var mouse_dentro_viewport: bool = false
var ultima_pos_viewport: Vector2 = Vector2.ZERO

func _ready() -> void:
	var xr_interface := XRServer.find_interface("OpenXR")
	if xr_interface and not xr_interface.is_initialized():
		xr_interface.initialize()

	em_vr = XRServer.primary_interface != null and XRServer.primary_interface.is_initialized()
	if em_vr:
		get_viewport().use_xr = true

	tela_mesh = find_child("TelaFlutuante", true, false) as MeshInstance3D
	subviewport = find_child("SubViewport", true, false) as SubViewport
	camera = find_child("XRCamera3D", true, false) as XRCamera3D

	if tela_mesh:
		_garantir_colisor_tela()

	_configurar_controles_vr()

	if camera:
		camera.current = true

	if subviewport:
		subviewport.use_xr = false
		subviewport.gui_disable_input = false
		subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if tela_mesh:
			var mat := tela_mesh.material_override as StandardMaterial3D
			if not mat:
				mat = StandardMaterial3D.new()
				tela_mesh.material_override = mat
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.albedo_texture = subviewport.get_texture()

	if not em_vr:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _configurar_controles_vr() -> void:
	maos_vr.clear()
	raios_vr.clear()
	lasers_vr.clear()

	# Encontra automaticamente MaoDireita e MaoEsquerda dentro da instância do Player
	for no: Node in find_children("*", "XRController3D", true, false):
		var ctrl := no as XRController3D
		maos_vr.append(ctrl)

		var ray: RayCast3D = null
		for filho: Node in ctrl.get_children():
			if filho is RayCast3D:
				ray = filho
				break
		if not ray:
			ray = RayCast3D.new()
			ray.name = "RayCast3D"
			ctrl.add_child(ray)

		ray.enabled = true
		ray.target_position = Vector3(0.0, 0.0, -5.0)
		ray.collide_with_bodies = true
		raios_vr[ctrl] = ray

		if em_vr:
			_criar_laser_visual_vr(ctrl, ray)
			var callback := _on_vr_button_pressed.bind(ctrl)
			if not ctrl.button_pressed.is_connected(callback):
				ctrl.button_pressed.connect(callback)

func _garantir_colisor_tela() -> void:
	for filho: Node in tela_mesh.get_children():
		if filho is StaticBody3D:
			corpo_tela = filho
			break

	if not corpo_tela:
		corpo_tela = StaticBody3D.new()
		corpo_tela.name = "StaticBody3D"
		tela_mesh.add_child(corpo_tela)

	var tem_shape: bool = false
	for filho: Node in corpo_tela.get_children():
		if filho is CollisionShape3D and filho.shape != null:
			tem_shape = true
			break

	if not tem_shape:
		var tamanho_quad := Vector2(2.4, 1.35)
		if tela_mesh.mesh is QuadMesh:
			tamanho_quad = (tela_mesh.mesh as QuadMesh).size

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(tamanho_quad.x, tamanho_quad.y, 0.05)
		col.shape = box
		corpo_tela.add_child(col)

func _criar_laser_visual_vr(ctrl: XRController3D, ray: RayCast3D) -> void:
	var existente := ray.get_node_or_null("LinhaLaser") as MeshInstance3D
	if existente:
		lasers_vr[ctrl] = existente
		return

	var laser := MeshInstance3D.new()
	laser.name = "LinhaLaser"
	var cilindro := CylinderMesh.new()
	cilindro.top_radius = 0.003
	cilindro.bottom_radius = 0.003
	cilindro.height = 4.0
	laser.mesh = cilindro
	laser.rotation_degrees.x = 90.0
	laser.position = Vector3(0.0, 0.0, -2.0)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.2, 0.9, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	laser.material_override = mat
	ray.add_child(laser)
	lasers_vr[ctrl] = laser

func _mao_esta_segurando(ctrl: XRController3D) -> bool:
	if ctrl.has_method("obter_objeto_segurado"):
		return ctrl.obter_objeto_segurado() != null
	return false

func _process(_delta: float) -> void:
	if not em_vr:
		return

	# Atualiza visibilidade do laser: oculta quando a mão está segurando um objeto de teste
	for ctrl: XRController3D in maos_vr:
		var laser := lasers_vr.get(ctrl) as MeshInstance3D
		if laser:
			laser.visible = not _mao_esta_segurando(ctrl)

	# Mantém a mão ativa se ela ainda estiver apontando e com a mão livre
	if is_instance_valid(mao_apontando_atual) and not _mao_esta_segurando(mao_apontando_atual) and raios_vr.has(mao_apontando_atual):
		var ray_atual := raios_vr[mao_apontando_atual] as RayCast3D
		if ray_atual and ray_atual.is_colliding() and ray_atual.get_collider() == corpo_tela:
			_enviar_hover(ray_atual.get_collision_point())
			return

	# Caso contrário, verifica se alguma das duas mãos livres está apontando para o painel
	for ctrl: XRController3D in maos_vr:
		if _mao_esta_segurando(ctrl):
			continue
		var ray := raios_vr.get(ctrl) as RayCast3D
		if ray and ray.is_colliding() and ray.get_collider() == corpo_tela:
			mao_apontando_atual = ctrl
			_enviar_hover(ray.get_collision_point())
			return

	mao_apontando_atual = null
	_enviar_saida_mouse()

func _input(event: InputEvent) -> void:
	if em_vr:
		return

	if event is InputEventMouseMotion:
		var ponto: Variant = _raycast_mouse(event.position)
		if ponto is Vector3:
			_enviar_hover(ponto)
		else:
			_enviar_saida_mouse()

	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var ponto: Variant = _raycast_mouse(event.position)
		if ponto is Vector3:
			_enviar_clique(ponto)

func _on_vr_button_pressed(botao: String, ctrl: XRController3D) -> void:
	if botao != "trigger_click" and botao != "grip_click" and botao != "primary_click":
		return
	if _mao_esta_segurando(ctrl):
		return

	var ray := raios_vr.get(ctrl) as RayCast3D
	if ray and ray.is_colliding() and ray.get_collider() == corpo_tela:
		mao_apontando_atual = ctrl
		_enviar_clique(ray.get_collision_point())

func _raycast_mouse(pos_tela: Vector2) -> Variant:
	if not camera or not corpo_tela:
		return null
	var origem: Vector3 = camera.project_ray_origin(pos_tela)
	var destino: Vector3 = origem + camera.project_ray_normal(pos_tela) * 10.0
	var query := PhysicsRayQueryParameters3D.create(origem, destino)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.get("collider") == corpo_tela:
		return hit.get("position")
	return null

func _mundo_para_viewport(ponto_mundo: Vector3) -> Vector2:
	var local: Vector3 = tela_mesh.to_local(ponto_mundo)
	var tamanho_quad := Vector2(2.4, 1.35)
	if tela_mesh.mesh is QuadMesh:
		tamanho_quad = (tela_mesh.mesh as QuadMesh).size

	var u: float = (local.x / tamanho_quad.x) + 0.5
	var v: float = 0.5 - (local.y / tamanho_quad.y)
	return Vector2(
		clampf(u, 0.0, 1.0) * subviewport.size.x,
		clampf(v, 0.0, 1.0) * subviewport.size.y
	)

func _enviar_saida_mouse() -> void:
	if mouse_dentro_viewport and subviewport:
		mouse_dentro_viewport = false
		subviewport.notification(Viewport.NOTIFICATION_VP_MOUSE_EXIT)

func _enviar_hover(ponto_mundo: Vector3) -> void:
	if not is_instance_valid(subviewport) or not subviewport.is_inside_tree() or not tela_mesh:
		return
	if not mouse_dentro_viewport:
		mouse_dentro_viewport = true
		subviewport.notification(Viewport.NOTIFICATION_VP_MOUSE_ENTER)

	var pos_vp: Vector2 = _mundo_para_viewport(ponto_mundo)
	var ev := InputEventMouseMotion.new()
	ev.position = pos_vp
	ev.global_position = pos_vp
	ev.relative = pos_vp - ultima_pos_viewport
	ultima_pos_viewport = pos_vp
	subviewport.push_input(ev)

func _enviar_clique(ponto_mundo: Vector3) -> void:
	if not is_instance_valid(subviewport) or not subviewport.is_inside_tree() or not tela_mesh:
		return
	_enviar_hover(ponto_mundo)
	if not is_instance_valid(subviewport) or not subviewport.is_inside_tree():
		return

	var pos_vp: Vector2 = _mundo_para_viewport(ponto_mundo)

	var ev_down := InputEventMouseButton.new()
	ev_down.button_index = MOUSE_BUTTON_LEFT
	ev_down.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev_down.pressed = true
	ev_down.position = pos_vp
	ev_down.global_position = pos_vp
	subviewport.push_input(ev_down)

	if not is_instance_valid(subviewport) or not subviewport.is_inside_tree():
		return

	var ev_up := InputEventMouseButton.new()
	ev_up.button_index = MOUSE_BUTTON_LEFT
	ev_up.button_mask = 0
	ev_up.pressed = false
	ev_up.position = pos_vp
	ev_up.global_position = pos_vp
	subviewport.push_input(ev_up)
