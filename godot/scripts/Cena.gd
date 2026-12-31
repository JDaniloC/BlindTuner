extends Control
## Cena animada entre fases: uma ilustração, a luz que fecha e a melodia, quadro a quadro. O plano de cada uma está em
## docs/campanha/backlog-assets.md; aqui ela é dado, em CENAS.
##
## Cada quadro toca a sua melodia e espera: um toque na tela, "Continuar" ou Enter passa para o próximo, e no último
## encerra. "Pular" sai da cena inteira. Com os efeitos visuais desligados (Ajustes) não há zoom nem transição: a luz
## muda de uma vez a cada quadro. Esc e voltar sobem até o Playground, que pausa.

signal finished  ## o último quadro foi dispensado, ou o jogador pulou

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const SHADER := preload("res://shaders/cena.gdshader")
const TouchButtonScript := preload("res://scripts/TouchButton.gd")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")

## Do começo do quadro: o toque da última nota da fase não leva a cena, e o toque repetido não pula um quadro.
const GUARDA_SEG := 0.6
const TRANSICAO_SEG := 0.7  ## a luz de um quadro para o outro
const SOME_SEG := 0.22
const BOCA_ABERTA := 0.7  ## fração de cada nota em que a boca fica aberta
## Com a voz do narrador, as notas esperam a fala: a descida de oitavas é o que diz que a luz desce.
const FALA_SEG := 1.1
const AVISO_SEG := 1.6  ## o tempo a mais do aviso, antes da primeira legenda
const AVISO := "Toque na tela para continuar."
const AVISO_NO_ESCURO_SEG := 1.2  ## no quadro sem legenda, o aviso vem depois do papel

## Cada quadro: em quanto tempo a câmera chega ("dura"), a legenda, a luz e o zoom em que termina e as notas
## [nota, oitava, começo, duração]. Na luz, "dentro" e "fora" são raios em volta da boca em fração da largura da tela
## (até "dentro" fica aceso, de "fora" em diante é o máximo), "altura" achata a elipse e "forca" é o quanto escurece.
const CENAS := {
	"luz_desce": {
		"imagem": "res://assets/sprites/pipeline/scene/luz_desce_180x320.png",
		"falando": "res://assets/sprites/pipeline/scene/luz_desce_falando_180x320.png",
		"foco": Vector2(0.464, 0.421),  # a boca, em fração da arte
		"quadros": [
			{
				"dura": 2.0, "legenda": "Vê a luz?", "zoom": 1.08,
				"luz": {"dentro": 1.2, "fora": 1.6, "forca": 0.0, "altura": 1.15},
				"notas": [["C4", 5, 0.0, 0.5], ["C4", 5, 0.5, 0.5], ["C4", 5, 1.0, 1.0]],
			},
			{
				"dura": 2.0, "legenda": "Não volta.", "zoom": 1.2,
				"luz": {"dentro": 0.27, "fora": 0.58, "forca": 0.97, "altura": 1.15},
				"notas": [["C4", 4, 0.0, 0.5], ["C4", 4, 0.5, 0.5], ["C4", 4, 1.0, 1.0]],
			},
			{
				"dura": 2.0, "legenda": "Vai sumir.", "zoom": 1.42,
				"luz": {"dentro": 0.09, "fora": 0.16, "forca": 1.0, "altura": 0.62},
				"notas": [["C4", 3, 0.0, 0.5], ["C4", 3, 0.5, 0.5], ["C4", 3, 1.0, 1.0]],
			},
			{
				"dura": 2.0, "legenda": "", "zoom": 1.42, "som": "papel",
				"luz": {"dentro": -0.2, "fora": -0.1, "forca": 1.0, "altura": 0.62},
				"notas": [],
			},
		],
	},
}

## Com o menu de pausa por cima, o tempo da cena não anda. Na volta, a legenda se repete.
var paused := false:
	set(valor):
		var voltando := paused and not valor
		paused = valor
		if is_instance_valid(_papel):
			_papel.stream_paused = valor
		if voltando and not _fechando and _legenda != null and _legenda.text != "":
			AccessibleAnnouncer.speak(_legenda.text)
			if AccessibleAnnouncer.is_tts_enabled():
				_espera = FALA_SEG  # as notas não tocam por cima da fala repetida

var _dados: Dictionary = {}
var _eventos: Array = []  ## um Array por quadro, com o tempo contado do começo dele
var _quadro := 0
var _t := 0.0  ## desde o começo do quadro
var _ultimo := -1.0  ## até onde os eventos do quadro já saíram
var _de: Dictionary = {}  ## a luz e o zoom com que o quadro começou
var _espera := 0.0  ## o relógio parado enquanto a legenda repetida é falada
var _fechando := false
var _apertou := false

var _arte: ColorRect
var _fechada: Texture2D
var _aberta: Texture2D
var _legenda: Label
var _continuar_btn: Button
var _pular_btn: Button
var _papel: AudioStreamPlayer

static func existe(id: String) -> bool:
	return CENAS.has(id)

## Antes de entrar na árvore.
func setup(id: String) -> void:
	_dados = CENAS[id].duplicate(true)  # a espera da fala mexe nos tempos
	_eventos = []
	var com_voz := AccessibleAnnouncer.is_tts_enabled()
	for q: Dictionary in _dados["quadros"]:
		var eventos: Array = []
		var espera := 0.0
		if q["legenda"] != "":
			var fala: String = q["legenda"]
			if com_voz:
				espera = FALA_SEG
				if _eventos.is_empty():
					fala = "%s %s" % [AVISO, fala]
					espera += AVISO_SEG
			eventos.append({"t": 0.0, "tipo": "legenda", "texto": fala})
		elif com_voz:
			# Tela escura e sem legenda: só a voz diz que a cena espera.
			eventos.append({"t": AVISO_NO_ESCURO_SEG, "tipo": "legenda", "texto": AVISO})
		if q.get("som", "") == "papel":
			eventos.append({"t": 0.0, "tipo": "papel"})
		q["dura"] += espera
		for n: Array in q["notas"]:
			n[2] += espera
			eventos.append({"t": n[2], "tipo": "nota", "nota": n[0], "oitava": n[1], "dura": n[3]})
		_eventos.append(eventos)
	_de = _dados["quadros"][0]["luz"].duplicate()
	_de["zoom"] = 1.0

func _ready() -> void:
	theme = UI_THEME
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # já na árvore: só as âncoras deixariam tamanho zero
	mouse_filter = Control.MOUSE_FILTER_STOP

	_fechada = load(_dados["imagem"]) as Texture2D
	_aberta = load(_dados["falando"]) as Texture2D

	_arte = ColorRect.new()
	_arte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material_da_arte := ShaderMaterial.new()
	material_da_arte.shader = SHADER
	_arte.material = material_da_arte
	add_child(_arte)

	var recuos := FolhaInferior.recuos(get_viewport_rect().size)  # a câmera e a barra do celular

	# Embaixo, numa coluna só: a legenda (a letra da música, para quem ouve pouco) e o "Continuar".
	var rodape := MarginContainer.new()
	rodape.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	rodape.grow_vertical = Control.GROW_DIRECTION_BEGIN
	rodape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rodape.add_theme_constant_override("margin_left", 40)
	rodape.add_theme_constant_override("margin_right", 40)
	rodape.add_theme_constant_override("margin_bottom", 40 + int(recuos.y))
	add_child(rodape)
	var coluna := VBoxContainer.new()
	coluna.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coluna.add_theme_constant_override("separation", 32)
	rodape.add_child(coluna)

	_legenda = Label.new()
	_legenda.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legenda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legenda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legenda.add_theme_font_size_override("font_size", 56)
	_legenda.add_theme_color_override("font_color", Color8(246, 239, 228))
	_legenda.add_theme_color_override("font_outline_color", Color8(16, 12, 14))
	_legenda.add_theme_constant_override("outline_size", 14)
	coluna.add_child(_legenda)

	_continuar_btn = TouchButtonScript.new()
	_continuar_btn.text = "Continuar"
	_continuar_btn.theme_type_variation = &"BotaoPrincipalNoturno"  # o claro: o fundo escurece
	_continuar_btn.custom_minimum_size = Vector2(0, 112)
	_continuar_btn.pressed.connect(continuar)
	coluna.add_child(_continuar_btn)

	var topo := MarginContainer.new()
	topo.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	topo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topo.add_theme_constant_override("margin_top", 48 + int(recuos.x))
	topo.add_theme_constant_override("margin_right", 24)
	add_child(topo)
	_pular_btn = TouchButtonScript.new()
	_pular_btn.text = "Pular"
	_pular_btn.theme_type_variation = &"BotaoNoturno"
	_pular_btn.custom_minimum_size = Vector2(176, 96)
	_pular_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_pular_btn.pressed.connect(pular)
	topo.add_child(_pular_btn)

	_continuar_btn.grab_focus()
	# Ligados depois do foco inicial, para não falar por cima da primeira legenda.
	for botao: Button in [_continuar_btn, _pular_btn]:
		var falado: String = botao.text
		botao.focus_entered.connect(func(): AccessibleAnnouncer.announce("focus", falado + ". Botão."))

	resized.connect(_aplicar)
	_aplicar()

## Recomeçar pela pausa leva a cena com o papel parado no meio: sem isto o tocador ficaria preso.
func _exit_tree() -> void:
	if paused and is_instance_valid(_papel):
		_papel.queue_free()

func _process(delta: float) -> void:
	if paused or _fechando:
		return
	if _espera > 0.0:
		_espera -= delta
		return
	avancar(delta)

func quadro() -> int:
	return _quadro

## O tempo desde o começo do quadro.
func tempo() -> float:
	return _t

## O que a cena mostra agora.
func estado() -> Dictionary:
	var q: Dictionary = _dados["quadros"][_quadro]
	var zoom := 1.0
	var quanto := 1.0
	if CueSettings.vision_effects_enabled:
		zoom = lerpf(_de["zoom"], q["zoom"], clampf(_t / q["dura"], 0.0, 1.0))
		quanto = smoothstep(0.0, TRANSICAO_SEG, _t)
	var aberta := false
	for n: Array in q["notas"]:
		if _t >= n[2] and _t < n[2] + n[3] * BOCA_ABERTA:
			aberta = true
	var saida := {"zoom": zoom, "legenda": q["legenda"], "boca_aberta": aberta}
	for chave in ["dentro", "fora", "forca", "altura"]:
		saida[chave] = lerpf(_de[chave], q["luz"][chave], quanto)
	return saida

## Anda o tempo dentro do quadro. No fim dele, para e espera o toque.
func avancar(delta: float) -> void:
	if _fechando:
		return
	_t = minf(_t + delta, _dados["quadros"][_quadro]["dura"])
	for evento: Dictionary in _eventos[_quadro]:
		if evento.t > _ultimo and evento.t <= _t:
			_soltar(evento)
	_ultimo = _t
	_aplicar()

## Passa para o próximo quadro; no último, encerra a cena.
func continuar() -> void:
	if _fechando or paused or _t < GUARDA_SEG:
		return
	if _quadro == _eventos.size() - 1:
		_fechar()
		return
	_de = estado()  # a luz segue de onde está, mesmo com o toque no meio da transição
	_quadro += 1
	_t = 0.0
	_ultimo = -1.0
	_espera = 0.0
	_apertou = false  # um dedo que ficou encostado não vale para o quadro seguinte
	avancar(0.0)

## Sai da cena inteira.
func pular() -> void:
	if not _fechando and not paused and (_quadro > 0 or _t >= GUARDA_SEG):
		_fechar()

func _soltar(evento: Dictionary) -> void:
	match evento.tipo:
		"nota":
			AudioManager.play_note(evento.nota, evento.dura, evento.oitava)
		"papel":
			_papel = AudioManager.play_paper_fold_sfx()
		"legenda":
			AccessibleAnnouncer.speak(evento.texto)

## A arte cobre a tela inteira e a boca fica no mesmo ponto relativo, em qualquer proporção de tela.
func _aplicar() -> void:
	if _arte == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var agora := estado()
	var textura := _aberta if agora.boca_aberta else _fechada
	var arte_px := textura.get_size()
	var tamanho := arte_px * maxf(size.x / arte_px.x, size.y / arte_px.y)
	var foco: Vector2 = _dados["foco"]
	var m := _arte.material as ShaderMaterial
	m.set_shader_parameter("arte", textura)
	m.set_shader_parameter("quadro", size)
	m.set_shader_parameter("arte_origem", foco * (size - tamanho))
	m.set_shader_parameter("arte_tamanho", tamanho)
	m.set_shader_parameter("foco", foco)
	for chave in ["zoom", "dentro", "fora", "forca", "altura"]:
		m.set_shader_parameter(chave, agora[chave])
	_legenda.text = agora.legenda

func _fechar() -> void:
	_fechando = true
	AccessibleAnnouncer.stop_speech()
	finished.emit()
	# Quem ouve `finished` abre a próxima tela. Esta fica por cima, sumindo, para o toque repetido não apertar um
	# botão que o jogador ainda nem viu.
	move_to_front()
	var tw := create_tween()
	if CueSettings.vision_effects_enabled:
		tw.tween_property(self, "modulate:a", 0.0, SOME_SEG)
	else:
		modulate.a = 0.0
		tw.tween_interval(SOME_SEG)
	tw.tween_interval(GUARDA_SEG - SOME_SEG)
	tw.tween_callback(queue_free)

func _input(event: InputEvent) -> void:
	if _fechando and (event.is_action("ui_accept") or event.is_action("ui_select")):
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	# Esc e P não são consumidos: sobem até o Playground, que abre a pausa.
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select"):
		get_viewport().set_input_as_handled()
		# O botão em foco age sozinho, ao soltar. Agir também aqui, no aperto, faria a tecla segurada valer duas vezes.
		if not get_viewport().gui_get_focus_owner() in [_continuar_btn, _pular_btn]:
			continuar()

## Vale ao levantar o dedo, e só o toque que começou depois da guarda.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			_apertou = _t >= GUARDA_SEG
		elif _apertou:
			_apertou = false
			# O gesto de voltar e a barra de notificações cancelam o toque: aí ninguém quis passar o quadro.
			if not event.is_canceled():
				continuar()
