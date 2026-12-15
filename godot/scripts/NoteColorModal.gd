extends Control
## Edição de UMA cor, em tela cheia. Slider de matiz grande em vez de roda de
## cor miúda -- roda pequena é hostil pra baixa visão e pra motricidade reduzida.
##
## Monta a UI em código, como GameHUD.gd já faz.

signal color_confirmed(chromatic_index: int, color: Color)

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const ColorDistance := preload("res://scripts/ColorDistance.gd")
const FatiaCor := preload("res://scripts/FatiaCor.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")
const FocoPreso := preload("res://scripts/FocoPreso.gd")

const PREVIEW_MIN := Vector2(160, 200)
## Altura do trilho do slider. O padrão do tema desenha um fio de ~8px com
## pegador de 16x16 -- alvo pequeno demais para o público do jogo, que tem
## baixa visão e pode ter motricidade reduzida.
const SLIDER_TRACK_H := 40
const GRABBER_PX := 56
const ANEL_DO_PEGADOR := 5.0
const BORDER := Color(0.12, 0.10, 0.09)
const PEGADOR := Color(0.98, 0.97, 0.94)
## O pegador com o foco: o mesmo âmbar do tema.
const PEGADOR_EM_FOCO := Color(1.0, 0.82, 0.48)
## Quanto os botões de menos e mais andam no matiz, em graus.
const PASSO_DO_MATIZ := 5.0
const WARNING_BG := Color(0.32, 0.24, 0.06)
## O Label do aviso herdava a fonte escura do tema (0.16, 0.13, 0.10) sobre o
## oliva escuro do painel: 1,53:1, abaixo até do piso de 3:1 de texto grande. É
## a única frase que explica POR QUE o aviso apareceu, num jogo para baixa visão.
const WARNING_TEXT := Color(0.98, 0.97, 0.94)

## ΔE de piora a partir do qual um conflito que já existia passa a ser culpa do
## jogador. Abaixo do JND (~2,3) a diferença nem é perceptível, então acusá-lo
## seria ruído.
const AGRAVO_MIN := 2.0

var _index: int = -1
var _pending: Color = Color.WHITE
## ΔE dos conflitos que a cor DE FÁBRICA desta nota já tinha, medidos na
## abertura -- ver _baseline_for(), que é quem decide se há cor de fábrica.
## O aviso só fala dos conflitos que o jogador criou ou agravou: as paletas
## embarcadas têm pares abaixo de MIN_DELTA_E de propósito (o Alto Contraste
## repete matiz entre natural e sustenido em 8 das 12 notas), e acusá-lo por
## eles é culpar o jogador por um conflito que veio de fábrica.
var _baseline_conflicts: Dictionary = {}
var _warning_dismissed := false

var _title: Label
var _preview: FatiaCor
var _hue: HSlider
var _minus_btn: Button
var _plus_btn: Button
var _warning: PanelContainer
var _warning_label: Label
var _auto_btn: Button
var _keep_btn: Button
var _confirm_btn: BotaoLinha
var _cancel_btn: BotaoLinha

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := PanelContainer.new()
	bg.theme_type_variation = &"Tela"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# O fundo "Tela" já recua 16: com mais 32 os botões ficam na coluna de 624.
	var margin := MarginContainer.new()
	for lado in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(lado, 32)
	for lado in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(lado, 16)
	bg.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	margin.add_child(col)

	_title = Label.new()
	_title.theme_type_variation = &"TituloFolha"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)

	# A fatia e o matiz no mesmo cartão de papel: o contorno de tinta dela precisa do papel
	# para as cores claras aparecerem.
	var cartao := PanelContainer.new()
	cartao.theme_type_variation = &"CartaoPapel"
	cartao.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(cartao)
	var dentro := VBoxContainer.new()
	dentro.add_theme_constant_override("separation", 16)
	cartao.add_child(dentro)

	_preview = FatiaCor.new()
	_preview.contorno = BORDER
	_preview.custom_minimum_size = PREVIEW_MIN
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dentro.add_child(_preview)

	var matiz := HBoxContainer.new()
	matiz.add_theme_constant_override("separation", 16)
	dentro.add_child(matiz)
	_minus_btn = _passo(&"menos", "Diminuir matiz", -PASSO_DO_MATIZ)
	matiz.add_child(_minus_btn)
	_hue = HSlider.new()
	_hue.min_value = 0.0
	_hue.max_value = 360.0
	_hue.step = 1.0
	_hue.custom_minimum_size = Vector2(0, maxi(SLIDER_TRACK_H + 8, 96))
	_hue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hue.accessibility_name = "Matiz da cor"
	_hue.add_theme_stylebox_override("slider", _make_hue_track())
	# "grabber_area" é a parte preenchida, desenhada POR CIMA do trilho: em tinta,
	# ela taparia justamente a parte do espectro para onde o jogador arrasta.
	_hue.add_theme_stylebox_override("grabber_area", StyleBoxEmpty.new())
	_hue.add_theme_stylebox_override("grabber_area_highlight", StyleBoxEmpty.new())
	# O HSlider não desenha anel de foco: é o pegador destacado que mostra onde se está.
	_hue.add_theme_icon_override("grabber", _make_grabber(PEGADOR))
	_hue.add_theme_icon_override("grabber_highlight", _make_grabber(PEGADOR_EM_FOCO))
	_hue.value_changed.connect(_on_hue_changed)
	_hue.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s. Use esquerda e direita." % _fala_do_matiz())
	)
	matiz.add_child(_hue)
	_plus_btn = _passo(&"mais", "Aumentar matiz", PASSO_DO_MATIZ)
	matiz.add_child(_plus_btn)

	_warning = PanelContainer.new()
	_warning.visible = false
	var wbox := StyleBoxFlat.new()
	wbox.bg_color = WARNING_BG
	for lado in ["content_margin_left", "content_margin_top", "content_margin_right", "content_margin_bottom"]:
		wbox.set(lado, 10)
	_warning.add_theme_stylebox_override("panel", wbox)
	col.add_child(_warning)
	var wcol := VBoxContainer.new()
	wcol.add_theme_constant_override("separation", 8)
	_warning.add_child(wcol)
	_warning_label = Label.new()
	_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning_label.add_theme_color_override("font_color", WARNING_TEXT)
	wcol.add_child(_warning_label)
	# Um sobre o outro: lado a lado os dois rótulos passam da largura da tela.
	var wbtns := VBoxContainer.new()
	wbtns.add_theme_constant_override("separation", 16)
	wcol.add_child(wbtns)
	_auto_btn = Button.new()
	_auto_btn.text = "Ajustar automaticamente"
	_auto_btn.pressed.connect(_on_auto_adjust_pressed)
	wbtns.add_child(_auto_btn)
	# A spec define o aviso como não-bloqueante: precisa existir uma saída que
	# preserve a escolha do jogador, não só a que "corrige" pra ele.
	_keep_btn = Button.new()
	_keep_btn.text = "Manter assim mesmo"
	_keep_btn.pressed.connect(_on_keep_pressed)
	wbtns.add_child(_keep_btn)

	_confirm_btn = BotaoLinha.new("Confirmar", 120.0, &"BotaoPrincipal")
	_confirm_btn.centralizado = true
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	col.add_child(_confirm_btn)
	_cancel_btn = BotaoLinha.new("Cancelar", 96.0, &"BotaoSecundario")
	_cancel_btn.centralizado = true
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	col.add_child(_cancel_btn)

	add_child(FocoPreso.new())
	visible = false

func _passo(glifo: StringName, fala: String, graus: float) -> Button:
	var botao := Button.new()
	botao.custom_minimum_size = Vector2(96, 96)
	botao.accessibility_name = fala
	var sinal := UiIcon.new(glifo, 40.0)
	sinal.position = Vector2(28, 28)
	botao.add_child(sinal)
	botao.pressed.connect(_andar.bind(graus))
	botao.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s. Botão." % fala)
	)
	return botao

## O matiz é um círculo: passar de uma ponta volta pela outra.
func _andar(graus: float) -> void:
	_hue.value = fposmod(_hue.value + graus, 360.0)
	AccessibleAnnouncer.announce("focus", "%s." % _fala_do_matiz())

func _fala_do_matiz() -> String:
	return "Matiz: %d graus" % roundi(_hue.value)

## Trilho com o espectro de matiz desenhado nele -- o jogador vê para onde está
## arrastando, em vez de adivinhar num trilho cinza.
func _make_hue_track() -> StyleBoxTexture:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0 / 6.0, 2.0 / 6.0, 3.0 / 6.0, 4.0 / 6.0, 5.0 / 6.0, 1.0])
	grad.colors = PackedColorArray([
		Color.from_hsv(0.0, 0.85, 0.95), Color.from_hsv(1.0 / 6.0, 0.85, 0.95),
		Color.from_hsv(2.0 / 6.0, 0.85, 0.95), Color.from_hsv(3.0 / 6.0, 0.85, 0.95),
		Color.from_hsv(4.0 / 6.0, 0.85, 0.95), Color.from_hsv(5.0 / 6.0, 0.85, 0.95),
		Color.from_hsv(1.0, 0.85, 0.95),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = SLIDER_TRACK_H
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(1, 0)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	# O HSlider desenha o trilho com a altura mínima da stylebox, que sem margem é 0.
	sb.content_margin_top = SLIDER_TRACK_H * 0.5
	sb.content_margin_bottom = SLIDER_TRACK_H * 0.5
	return sb

## Pegador circular grande, gerado em código (o projeto não usa asset de imagem
## para UI). O padrão do tema é 16x16, menos da metade do alvo de toque mínimo.
func _make_grabber(miolo: Color) -> ImageTexture:
	var img := Image.create(GRABBER_PX, GRABBER_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var raio := GRABBER_PX * 0.5
	for y in range(GRABBER_PX):
		for x in range(GRABBER_PX):
			var d := Vector2(x - raio + 0.5, y - raio + 0.5).length()
			if d <= raio - ANEL_DO_PEGADOR:
				img.set_pixel(x, y, miolo)
			elif d <= raio:
				img.set_pixel(x, y, BORDER)
	return ImageTexture.create_from_image(img)

func open_for(chromatic_index: int) -> void:
	var key := NoteMapping.note_key_at(chromatic_index)
	if key == "":
		# Índice fora da faixa: não há nota para editar. Antes daqui o código
		# seguia e quebrava ao pedir a cor de uma chave vazia.
		push_warning("NoteColorModal.open_for: índice cromático inválido (%d)" % chromatic_index)
		return
	_index = chromatic_index
	_title.text = "Cor de %s" % NoteMapping.label_for(key)
	_warning_dismissed = false
	var original := NoteMapping.color_for(key)
	_baseline_conflicts = _baseline_for(chromatic_index, original)
	_set_pending(original, false)
	_hue.set_value_no_signal(_pending.h * 360.0)
	visible = true
	_apresentar.call_deferred()

## Ao abrir: o foco no matiz, e o editor diz de que nota é.
func _apresentar() -> void:
	if not is_visible_in_tree():
		return
	_hue.grab_focus()
	AccessibleAnnouncer.announce("focus", "%s. %s. Use esquerda e direita." % [
		_title.text, _fala_do_matiz()])

## Conflitos que NÃO são culpa do jogador -- só a cor DE FÁBRICA da nota dá álibi.
##
## Enquanto a linha de base era recalculada a partir da cor gravada, o conflito
## que o próprio jogador criou virava desculpa para si mesmo: confirmar no Dó uma
## cor igual à do Dó# gravava uma linha de base de ΔE ~0, e como ΔE nunca é
## negativo a comparação `atuais >= antes - AGRAVO_MIN` passava a ser sempre
## verdadeira. Reabrir o Dó justamente para consertar não avisava mais nunca --
## num público que não julga a colisão a olho, o editor cegava exatamente na nota
## que o jogador já tinha errado.
##
## Cor escolhida pelo jogador não tem álibi: responde por todos os conflitos que
## tiver. Dicionário vazio = nenhuma isenção, porque `_refresh_warning` usa INF
## como padrão para índice ausente.
func _baseline_for(chromatic_index: int, atual: Color) -> Dictionary:
	if not ColorSchemes.is_stock_color(chromatic_index, atual):
		return {}
	return ColorDistance.conflict_distances(
		atual, ColorSchemeSettings.active_palette(), chromatic_index)

func _on_hue_changed(value: float) -> void:
	# Mexe só no matiz: alterar a luminância quebraria a regra altura<->luminosidade
	# que organiza a paleta inteira.
	_set_pending(Color.from_hsv(value / 360.0, _pending.s, _pending.v, 1.0))

func _set_pending(c: Color, from_user: bool = true) -> void:
	_pending = c
	_preview.color = c
	if from_user:
		_warning_dismissed = false
	_refresh_warning()

## Aviso não-bloqueante: mostra COM QUAL nota a cor escolhida se parece e
## oferece o atalho, mas nunca impede confirmar -- autonomia do jogador vem
## antes da "correção" do sistema.
##
## Só entram no aviso os conflitos que o jogador CRIOU ou AGRAVOU. Um flag de
## "já mexeu" não bastava: mexer um grau no slider já acendia o aviso por um
## conflito que a paleta de fábrica trazia desde sempre.
func _refresh_warning() -> void:
	if _warning_dismissed:
		_warning.visible = false
		return
	var palette := ColorSchemeSettings.active_palette()
	var atuais := ColorDistance.conflict_distances(_pending, palette, _index)
	var nomes := []
	for idx in ColorDistance.conflicts_for(_pending, palette, _index):
		var antes: float = _baseline_conflicts.get(idx, INF)
		if atuais[idx] >= antes - AGRAVO_MIN:
			continue
		nomes.append(NoteMapping.label_for(NoteMapping.note_key_at(idx)))
	if nomes.is_empty():
		_warning.visible = false
		return
	_warning_label.text = "Essa cor está parecida com a de %s" % ", ".join(nomes)
	_warning.visible = true

func _on_auto_adjust_pressed() -> void:
	var palette := ColorSchemeSettings.active_palette()
	_set_pending(ColorDistance.suggest_adjustment(_pending, palette, _index))
	_hue.set_value_no_signal(_pending.h * 360.0)

func _on_keep_pressed() -> void:
	_warning_dismissed = true
	_warning.visible = false

func _on_confirm_pressed() -> void:
	ColorSchemeSettings.set_custom_color(_index, _pending)
	ColorSchemeSettings.save_to_disk()
	color_confirmed.emit(_index, _pending)
	visible = false

func _on_cancel_pressed() -> void:
	visible = false

func handle_go_back() -> void:
	_on_cancel_pressed()
