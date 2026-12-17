class_name EstiloSonar
extends RefCounted

const COR_CIANO := Color(0.0, 0.94, 1.0, 1.0)
const COR_VERDE := Color(0.22, 1.0, 0.53, 1.0)
const COR_FUNDO_PAINEL := Color(0.02, 0.06, 0.09, 0.90)
const COR_FUNDO_BOTAO := Color(0.04, 0.11, 0.16, 0.92)
const COR_TEXTO := Color(0.88, 0.97, 1.0, 1.0)
const COR_TEXTO_SUAVE := Color(0.58, 0.78, 0.86, 1.0)

# Opcional: baixe uma fonte .ttf gratuita (ex.: Oxanium, Orbitron ou Share Tech Mono)
# e salve neste caminho. Se o arquivo não existir, o Godot usa a fonte padrão sem erro.
const CAMINHO_FONTE := "res://assets/fontes/fonte_sonar.ttf"

static func obter_fonte() -> Font:
	if ResourceLoader.exists(CAMINHO_FONTE):
		return load(CAMINHO_FONTE) as Font
	return null

static func _criar_caixa(
	cor_fundo: Color,
	cor_borda: Color,
	largura_borda: int = 2,
	raio: int = 12,
	margem_h: float = 28.0,
	margem_v: float = 14.0,
	tamanho_sombra: int = 0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = cor_fundo
	sb.border_color = cor_borda
	sb.set_border_width_all(largura_borda)
	sb.set_corner_radius_all(raio)
	sb.content_margin_left = margem_h
	sb.content_margin_right = margem_h
	sb.content_margin_top = margem_v
	sb.content_margin_bottom = margem_v
	if tamanho_sombra > 0:
		sb.shadow_color = Color(cor_borda.r, cor_borda.g, cor_borda.b, 0.30)
		sb.shadow_size = tamanho_sombra
	return sb

static func criar_tema(cor_destaque: Color = COR_CIANO) -> Theme:
	var tema := Theme.new()
	var fonte := obter_fonte()
	if fonte:
		tema.default_font = fonte

	tema.set_stylebox("normal", "Button", _criar_caixa(
		COR_FUNDO_BOTAO,
		Color(cor_destaque.r, cor_destaque.g, cor_destaque.b, 0.55),
		2, 12, 28, 14, 0
	))
	tema.set_stylebox("hover", "Button", _criar_caixa(
		Color(cor_destaque.r * 0.16, cor_destaque.g * 0.16, cor_destaque.b * 0.16, 0.96),
		cor_destaque,
		3, 12, 28, 14, 14
	))
	tema.set_stylebox("pressed", "Button", _criar_caixa(
		Color(cor_destaque.r * 0.32, cor_destaque.g * 0.32, cor_destaque.b * 0.32, 1.0),
		Color.WHITE,
		3, 12, 28, 14, 18
	))
	tema.set_stylebox("disabled", "Button", _criar_caixa(
		Color(0.03, 0.05, 0.06, 0.55),
		Color(0.30, 0.35, 0.40, 0.35),
		1, 12, 28, 14, 0
	))
	tema.set_stylebox("focus", "Button", StyleBoxEmpty.new())

	tema.set_color("font_color", "Button", COR_TEXTO)
	tema.set_color("font_hover_color", "Button", Color.WHITE)
	tema.set_color("font_pressed_color", "Button", Color.WHITE)
	tema.set_color("font_disabled_color", "Button", Color(0.5, 0.55, 0.6, 0.6))
	tema.set_font_size("font_size", "Button", 28)

	tema.set_color("font_color", "Label", COR_TEXTO)
	tema.set_font_size("font_size", "Label", 26)
	return tema

static func estilizar_botao_principal(botao: Button, cor_destaque: Color = COR_CIANO) -> void:
	if not botao:
		return
	botao.add_theme_stylebox_override("normal", _criar_caixa(
		Color(cor_destaque.r * 0.20, cor_destaque.g * 0.20, cor_destaque.b * 0.20, 0.95),
		cor_destaque, 3, 14, 38, 16, 12
	))
	botao.add_theme_stylebox_override("hover", _criar_caixa(
		Color(cor_destaque.r * 0.36, cor_destaque.g * 0.36, cor_destaque.b * 0.36, 1.0),
		Color.WHITE, 3, 14, 38, 16, 20
	))
	botao.add_theme_stylebox_override("pressed", _criar_caixa(
		Color(cor_destaque.r * 0.50, cor_destaque.g * 0.50, cor_destaque.b * 0.50, 1.0),
		Color.WHITE, 3, 14, 38, 16, 24
	))
	botao.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	botao.add_theme_font_size_override("font_size", 32)
	botao.add_theme_color_override("font_color", Color.WHITE)

static func estilizar_titulo(label: Label, cor_destaque: Color = COR_CIANO, tamanho: int = 58) -> void:
	if not label:
		return
	var ls := LabelSettings.new()
	var fonte := obter_fonte()
	if fonte:
		ls.font = fonte
	ls.font_size = tamanho
	ls.font_color = Color.WHITE
	ls.outline_size = 6
	ls.outline_color = Color(cor_destaque.r, cor_destaque.g, cor_destaque.b, 0.45)
	ls.shadow_size = 18
	ls.shadow_color = Color(cor_destaque.r, cor_destaque.g, cor_destaque.b, 0.55)
	ls.shadow_offset = Vector2.ZERO
	label.label_settings = ls

static func estilizar_subtitulo(label: Label, tamanho: int = 24) -> void:
	if not label:
		return
	var ls := LabelSettings.new()
	var fonte := obter_fonte()
	if fonte:
		ls.font = fonte
	ls.font_size = tamanho
	ls.font_color = COR_TEXTO_SUAVE
	label.label_settings = ls

static func adicionar_fundo_cartao(raiz: Control, cor_destaque: Color = COR_CIANO) -> Panel:
	var existente := raiz.get_node_or_null("FundoSonar") as Panel
	if existente:
		return existente

	var fundo := Panel.new()
	fundo.name = "FundoSonar"
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fundo.offset_left = 48
	fundo.offset_top = 36
	fundo.offset_right = -48
	fundo.offset_bottom = -36
	fundo.add_theme_stylebox_override("panel", _criar_caixa(COR_FUNDO_PAINEL, cor_destaque, 3, 24, 0, 0, 28))

	# Linha luminosa no topo do cartão
	var barra := ColorRect.new()
	barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	barra.color = cor_destaque
	barra.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	barra.offset_left = 90
	barra.offset_right = -90
	barra.offset_top = 0
	barra.offset_bottom = 5
	fundo.add_child(barra)

	raiz.add_child(fundo)
	raiz.move_child(fundo, 0)
	return fundo
