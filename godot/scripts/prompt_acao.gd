extends Node3D

@export var texto_vr: String = "[TRIGGER / GRIP] Pegar"
@export var texto_pc: String = "[E / Q] Pegar"
@export var cor_destaque: Color = Color(0.0, 0.94, 1.0, 1.0)
@export var altura_acima: float = 0.45
@export var distancia_ativacao: float = 2.6
@export var pixel_size: float = 0.0024
@export var ativo: bool = true

var label_3d: Label3D
var em_vr: bool = false
var tempo: float = 0.0
var camera_atual: Node3D
var alfa_atual: float = 0.0

func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	em_vr = (xr != null and xr.is_initialized())

	label_3d = Label3D.new()
	label_3d.name = "PromptLabel3D"
	label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_3d.no_depth_test = true
	label_3d.shaded = false
	label_3d.render_priority = 10
	label_3d.font_size = 44
	label_3d.outline_size = 10
	label_3d.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	label_3d.modulate = Color(cor_destaque.r, cor_destaque.g, cor_destaque.b, 0.0)
	label_3d.pixel_size = pixel_size
	label_3d.position = Vector3(0.0, altura_acima, 0.0)
	label_3d.text = texto_vr if em_vr else texto_pc
	add_child(label_3d)

func _process(delta: float) -> void:
	if not camera_atual or not is_instance_valid(camera_atual):
		camera_atual = get_viewport().get_camera_3d()

	var alvo_alfa := 0.0
	if ativo and camera_atual:
		if global_position.distance_to(camera_atual.global_position) <= distancia_ativacao:
			alvo_alfa = 1.0

	alfa_atual = move_toward(alfa_atual, alvo_alfa, delta * 5.0)
	label_3d.visible = alfa_atual > 0.01
	if not label_3d.visible:
		return

	tempo += delta
	var pulso := 0.85 + 0.15 * sin(tempo * 5.0)
	label_3d.position.y = altura_acima + sin(tempo * 3.0) * 0.03
	label_3d.modulate = Color(cor_destaque.r, cor_destaque.g, cor_destaque.b, alfa_atual * pulso)
	label_3d.outline_modulate = Color(0.0, 0.0, 0.0, alfa_atual * 0.92)

func atualizar_texto(novo_vr: String, novo_pc: String = "") -> void:
	texto_vr = novo_vr
	texto_pc = novo_pc if novo_pc != "" else novo_vr
	if label_3d:
		label_3d.text = texto_vr if em_vr else texto_pc

func definir_ativo(estado: bool) -> void:
	ativo = estado
