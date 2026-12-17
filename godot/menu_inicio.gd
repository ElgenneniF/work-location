extends Control

@export_file("*.tscn") var cena_escritorio: String = "res://escritorio.tscn"

@export_group("Tutorial de Controles")
@export var incluir_tutorial_controles: bool = true
@export_multiline var tutorial_vr: Array[String] = [
	"CONTROLES — ANDAR E CÂMERA\n\nAnalógico Esquerdo: Andar na direção do olhar\nAnalógico Direito: Girar a câmera",
	"CONTROLES — PEGAR OBJETOS\n\nBotão Lateral (Grip) ou Gatilho: Segurar objeto\nSolte o botão: Largar ou arremessar",
	"CONTROLES — ECOLOCALIZAÇÃO\n\nFale no microfone, bata palmas juntando as mãos ou bata objetos para enxergar pelo som"
]

@export_group("Mensagens do Slider de Introdução")
@export_multiline var mensagens: Array[String] = [
	"A luz do escritório caiu",
	"Ache um martelo pelo escritório",
	"Vá para a sala de manutenção",
	"Repare o gerador usando o martelo"
]

@export_group("Referências da Interface")
@export var painel_inicio: Control
@export var painel_altura: Control
@export var painel_slider: Control

@export var btn_jogar: Button
@export var btn_sair: Button

@export var label_altura_valor: Label
@export var btn_diminuir_altura: Button
@export var btn_aumentar_altura: Button
@export var btn_confirmar_altura: Button

@export var label_mensagem: Label
@export var label_contador: Label
@export var btn_anterior: Button
@export var btn_proximo: Button

var camera_vr: XRCamera3D
var xr_origin: XROrigin3D
var em_vr: bool = false
var altura_escolhida: float = 1.65
var ajuste_manual: float = 0.0
var slides_ativos: Array[String] = []
var indice_mensagem: int = 0
var tween_texto: Tween

# Carregamento assíncrono do escritório
var pre_carregando: bool = false
var aguardando_entrar: bool = false
var transicionando: bool = false
var cena_pronta: PackedScene = null
var progresso_carga: Array = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS

	em_vr = XRServer.primary_interface != null and XRServer.primary_interface.is_initialized()
	camera_vr = get_tree().root.find_child("XRCamera3D", true, false) as XRCamera3D
	xr_origin = get_tree().root.find_child("XROrigin3D", true, false) as XROrigin3D

	if not painel_inicio: painel_inicio = find_child("PainelInicio", true, false) as Control
	if not painel_altura: painel_altura = find_child("PainelAltura", true, false) as Control
	if not painel_slider: painel_slider = find_child("PainelSlider", true, false) as Control

	_mapear_controles_automaticamente()
	_aplicar_layout_e_tamanhos()

	if btn_jogar and not btn_jogar.pressed.is_connected(_on_jogar_pressed):
		btn_jogar.pressed.connect(_on_jogar_pressed)
	if btn_sair and not btn_sair.pressed.is_connected(_on_sair_pressed):
		btn_sair.pressed.connect(_on_sair_pressed)

	if btn_diminuir_altura:
		btn_diminuir_altura.pressed.connect(func() -> void: _ajustar_altura(-0.05))
	if btn_aumentar_altura:
		btn_aumentar_altura.pressed.connect(func() -> void: _ajustar_altura(0.05))
	if btn_confirmar_altura and not btn_confirmar_altura.pressed.is_connected(_on_confirmar_altura_pressed):
		btn_confirmar_altura.pressed.connect(_on_confirmar_altura_pressed)

	if btn_anterior and not btn_anterior.pressed.is_connected(_on_anterior_pressed):
		btn_anterior.pressed.connect(_on_anterior_pressed)
	if btn_proximo and not btn_proximo.pressed.is_connected(_on_proximo_pressed):
		btn_proximo.pressed.connect(_on_proximo_pressed)

	_mostrar_etapa(painel_inicio)
	_iniciar_carregamento_assincrono()

func _iniciar_carregamento_assincrono() -> void:
	if cena_escritorio == "" or not ResourceLoader.exists(cena_escritorio):
		return
	var erro: Error = ResourceLoader.load_threaded_request(cena_escritorio)
	if erro == OK:
		pre_carregando = true

func _mapear_controles_automaticamente() -> void:
	if not btn_jogar: btn_jogar = find_child("BtnJogar", true, false) as Button
	if not btn_sair: btn_sair = find_child("BtnSair", true, false) as Button

	if painel_inicio and (not btn_jogar or not btn_sair):
		var botoes_ini: Array[Node] = painel_inicio.find_children("*", "Button", true, false)
		for b_node: Node in botoes_ini:
			var b := b_node as Button
			var txt: String = b.text.to_lower()
			if not btn_jogar and (txt.contains("jogar") or txt.contains("play") or txt.contains("iniciar")):
				btn_jogar = b
			elif not btn_sair and (txt.contains("sair") or txt.contains("exit") or txt.contains("fechar")):
				btn_sair = b
		if not btn_jogar and botoes_ini.size() >= 1:
			btn_jogar = botoes_ini[0] as Button
		if not btn_sair and botoes_ini.size() >= 2:
			btn_sair = botoes_ini[1] as Button

	if not label_altura_valor: label_altura_valor = find_child("LabelAlturaValor", true, false) as Label
	if not btn_diminuir_altura: btn_diminuir_altura = find_child("BtnDiminuirAltura", true, false) as Button
	if not btn_aumentar_altura: btn_aumentar_altura = find_child("BtnAumentarAltura", true, false) as Button
	if not btn_confirmar_altura: btn_confirmar_altura = find_child("BtnConfirmarAltura", true, false) as Button

	if painel_altura:
		var botoes_alt: Array[Node] = painel_altura.find_children("*", "Button", true, false)
		for b_node: Node in botoes_alt:
			var b := b_node as Button
			var txt: String = b.text.strip_edges().to_lower()
			if not btn_diminuir_altura and txt == "-":
				btn_diminuir_altura = b
			elif not btn_aumentar_altura and txt == "+":
				btn_aumentar_altura = b
			elif not btn_confirmar_altura and (txt.contains("confirmar") or txt.contains("ok") or txt.contains("próximo")):
				btn_confirmar_altura = b

		if not label_altura_valor:
			for l_node: Node in painel_altura.find_children("*", "Label", true, false):
				var l := l_node as Label
				if l.text.contains("m") or l.text.contains("1."):
					label_altura_valor = l
					break

	if not label_mensagem: label_mensagem = find_child("LabelMensagem", true, false) as Label
	if not label_contador: label_contador = find_child("LabelContador", true, false) as Label
	if not btn_anterior: btn_anterior = find_child("BtnAnterior", true, false) as Button
	if not btn_proximo: btn_proximo = find_child("BtnProximo", true, false) as Button

	if painel_slider:
		var botoes_sld: Array[Node] = painel_slider.find_children("*", "Button", true, false)
		for b_node: Node in botoes_sld:
			var b := b_node as Button
			var txt: String = b.text.to_lower()
			if not btn_anterior and (txt.contains("anterior") or txt.contains("voltar")):
				btn_anterior = b
			elif not btn_proximo and (txt.contains("próximo") or txt.contains("proximo") or txt.contains("começar") or txt.contains("avancar")):
				btn_proximo = b
		if not btn_anterior and botoes_sld.size() >= 2:
			btn_anterior = botoes_sld[0] as Button
		if not btn_proximo and botoes_sld.size() >= 1:
			btn_proximo = botoes_sld[botoes_sld.size() - 1] as Button

		if not label_mensagem:
			var labels_sld: Array[Node] = painel_slider.find_children("*", "Label", true, false)
			if labels_sld.size() >= 1:
				label_mensagem = labels_sld[0] as Label
			if not label_contador and labels_sld.size() >= 2:
				label_contador = labels_sld[1] as Label

func _aplicar_layout_e_tamanhos() -> void:
	if not get_node_or_null("FundoPainel"):
		var fundo := ColorRect.new()
		fundo.name = "FundoPainel"
		fundo.color = Color(0.05, 0.07, 0.09, 0.85)
		fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(fundo)
		move_child(fundo, 0)

	for painel: Control in [painel_inicio, painel_altura, painel_slider]:
		if not painel:
			continue
		painel.mouse_filter = Control.MOUSE_FILTER_PASS
		painel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if painel is BoxContainer:
			(painel as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
			painel.add_theme_constant_override("separation", 24)

	for hbox_node: Node in find_children("*", "HBoxContainer", true, false):
		var hbox := hbox_node as HBoxContainer
		hbox.mouse_filter = Control.MOUSE_FILTER_PASS
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.add_theme_constant_override("separation", 32)

	for lbl_node: Node in find_children("*", "Label", true, false):
		var lbl := lbl_node as Label
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if lbl == label_mensagem:
			lbl.custom_minimum_size = Vector2(1060.0, 240.0)
			lbl.add_theme_font_size_override("font_size", 34)
		else:
			lbl.custom_minimum_size = Vector2(980.0, 50.0)
			var eh_destaque: bool = lbl.name.to_lower().contains("titulo") or lbl == label_altura_valor
			lbl.add_theme_font_size_override("font_size", 54 if eh_destaque else 34)

	for btn_node: Node in find_children("*", "Button", true, false):
		var btn := btn_node as Button
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.add_theme_font_size_override("font_size", 34)
		var eh_ajuste: bool = (btn == btn_diminuir_altura or btn == btn_aumentar_altura)
		btn.custom_minimum_size = Vector2(110.0, 80.0) if eh_ajuste else Vector2(360.0, 80.0)

func _process(_delta: float) -> void:
	if painel_altura and painel_altura.visible:
		if em_vr and camera_vr and camera_vr.position.y > 0.4:
			altura_escolhida = clampf(camera_vr.position.y + ajuste_manual, 1.0, 2.3)
		else:
			altura_escolhida = clampf(1.65 + ajuste_manual, 1.0, 2.3)

		if label_altura_valor:
			label_altura_valor.text = "%.2f m" % altura_escolhida

	if pre_carregando:
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(cena_escritorio, progresso_carga)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if aguardando_entrar and label_mensagem and not progresso_carga.is_empty():
				var pct: int = int(progresso_carga[0] * 100.0)
				label_mensagem.text = "Carregando escritório... %d%%" % pct
		elif status == ResourceLoader.THREAD_LOAD_LOADED:
			cena_pronta = ResourceLoader.load_threaded_get(cena_escritorio) as PackedScene
			pre_carregando = false
			if aguardando_entrar and cena_pronta:
				_entrar_no_escritorio()
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			pre_carregando = false
			if aguardando_entrar:
				_entrar_no_escritorio()

func _mostrar_etapa(painel_ativo: Control) -> void:
	if painel_inicio: painel_inicio.visible = (painel_ativo == painel_inicio)
	if painel_altura: painel_altura.visible = (painel_ativo == painel_altura)
	if painel_slider: painel_slider.visible = (painel_ativo == painel_slider)

func _on_jogar_pressed() -> void:
	ajuste_manual = 0.0
	_mostrar_etapa(painel_altura)

func _on_sair_pressed() -> void:
	get_tree().quit.call_deferred()

func _ajustar_altura(delta_metros: float) -> void:
	ajuste_manual = clampf(ajuste_manual + delta_metros, -0.6, 0.6)

func _on_confirmar_altura_pressed() -> void:
	DadosJogo.altura_real_vr = altura_escolhida
	DadosJogo.offset_y_vr = DadosJogo.altura_alvo - altura_escolhida

	if em_vr and xr_origin:
		xr_origin.position.y = DadosJogo.offset_y_vr

	slides_ativos.clear()
	if incluir_tutorial_controles:
		slides_ativos.append_array(tutorial_vr)
	slides_ativos.append_array(mensagens)

	if slides_ativos.is_empty():
		_iniciar_jogo()
		return

	indice_mensagem = 0
	_mostrar_etapa(painel_slider)
	_atualizar_slider()

func _atualizar_slider() -> void:
	if slides_ativos.is_empty() or aguardando_entrar or transicionando:
		return

	indice_mensagem = clampi(indice_mensagem, 0, slides_ativos.size() - 1)

	if label_mensagem:
		if tween_texto and tween_texto.is_running():
			tween_texto.kill()
		label_mensagem.modulate.a = 0.0
		label_mensagem.text = slides_ativos[indice_mensagem]
		tween_texto = create_tween()
		tween_texto.tween_property(label_mensagem, "modulate:a", 1.0, 0.25)

	if label_contador:
		label_contador.text = "%d / %d" % [indice_mensagem + 1, slides_ativos.size()]

	if btn_anterior:
		btn_anterior.visible = indice_mensagem > 0

	if btn_proximo:
		var ultima_mensagem: bool = (indice_mensagem == slides_ativos.size() - 1)
		btn_proximo.text = "Começar" if ultima_mensagem else "Próximo"

func _on_anterior_pressed() -> void:
	if not aguardando_entrar and not transicionando and indice_mensagem > 0:
		indice_mensagem -= 1
		_atualizar_slider()

func _on_proximo_pressed() -> void:
	if aguardando_entrar or transicionando:
		return
	if indice_mensagem < slides_ativos.size() - 1:
		indice_mensagem += 1
		_atualizar_slider()
	else:
		_iniciar_jogo()

func _iniciar_jogo() -> void:
	if cena_escritorio == "" or transicionando:
		return

	aguardando_entrar = true
	if btn_proximo:
		btn_proximo.disabled = true
	if btn_anterior:
		btn_anterior.disabled = true

	if cena_pronta:
		_entrar_no_escritorio()
	else:
		if label_mensagem:
			label_mensagem.text = "Carregando escritório... 0%"
		if not pre_carregando:
			_iniciar_carregamento_assincrono()

func _entrar_no_escritorio() -> void:
	if transicionando:
		return
	transicionando = true
	aguardando_entrar = false

	if cena_pronta:
		get_tree().change_scene_to_packed.call_deferred(cena_pronta)
	else:
		get_tree().change_scene_to_file.call_deferred(cena_escritorio)
