extends Control
## Cena animada entre fases: uma ilustração, a luz que fecha e a melodia, passo a passo. O plano de cada uma está em
## docs/campanha/backlog-assets.md; aqui ela é dado, em CENAS.
##
## Toca-se em qualquer lugar (ou em "Pular") para pular. Com os efeitos visuais desligados (Ajustes) não há zoom nem
## transição: a luz muda de uma vez a cada passo. Esc e voltar sobem até o Playground, que pausa.

signal finished  ## o tempo acabou, ou o jogador pulou

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const SHADER := preload("res://shaders/cena.gdshader")
const TouchButtonScript := preload("res://scripts/TouchButton.gd")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")

## Em tempo de cena: o toque da última nota da fase não pode levar a cena.
const GUARDA_SEG := 0.6
const TRANSICAO_SEG := 0.7  ## a luz de um passo para o outro
const SOME_SEG := 0.22
const BOCA_ABERTA := 0.7  ## fração de cada nota em que a boca fica aberta
## Com a voz do narrador, as notas esperam a fala: a descida de oitavas é o que diz que a luz desce.
const FALA_SEG := 1.1
const AVISO_SEG := 1.6  ## o tempo a mais do aviso, antes da primeira legenda
const AVISO := "Toque na tela para pular."

## Cada passo: quanto dura, a legenda, a luz e o zoom em que termina e as notas [nota, oitava, começo, duração].
## Na luz, "dentro" e "fora" são raios em volta da boca em fração da largura da tela (até "dentro" fica aceso,
## de "fora" em diante é o máximo), "altura" achata a elipse e "forca" é o quanto escurece.
const CENAS := {
	"luz_desce": {
		"imagem": "res://assets/sprites/pipeline/scene/luz_desce_180x320.png",
		"falando": "res://assets/sprites/pipeline/scene/luz_desce_falando_180x320.png",
		"foco": Vector2(0.464, 0.421),  # a boca, em fração da arte
		"passos": [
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

var _dados: Dictionary = {}
var _eventos: Array = []
var _t := 0.0
var _ultimo := -1.0  ## até onde os eventos já saíram
var _fechando := false
var _apertou := false

var _arte: ColorRect
var _fechada: Texture2D
var _aberta: Texture2D
var _legenda: Label
var _pular_btn: Button
var _papel: AudioStreamPlayer

static func existe(id: String) -> bool:
	return CENAS.has(id)

## Antes de entrar na árvore.
func setup(id: String) -> void:
	_dados = CENAS[id].duplicate(true)  # a espera da fala mexe nos tempos
	_eventos = []
	var com_voz := AccessibleAnnouncer.is_tts_enabled()
	var inicio := 0.0
	for passo: Dictionary in _dados["passos"]:
		if passo["legenda"] != "":
			var fala: String = passo["legenda"]
			if com_voz:
				var espera := FALA_SEG
				if inicio == 0.0:
					fala = "%s %s" % [AVISO, fala]
					espera += AVISO_SEG
				passo["dura"] += espera
				for n: Array in passo["notas"]:
					n[2] += espera
			_eventos.append({"t": inicio, "tipo": "legenda", "texto": fala})
		if passo.get("som", "") == "papel":
			_eventos.append({"t": inicio, "tipo": "papel"})
		for n: Array in passo["notas"]:
			_eventos.append({"t": inicio + n[2], "tipo": "nota", "nota": n[0], "oitava": n[1], "dura": n[3]})
		inicio += passo["dura"]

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

	# A legenda é a letra da música, para quem ouve pouco.
	_legenda = Label.new()
	_legenda.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legenda.anchor_left = 0.0
	_legenda.anchor_right = 1.0
	_legenda.anchor_top = 0.82
	_legenda.anchor_bottom = 0.82
	_legenda.offset_left = 40.0
	_legenda.offset_right = -40.0
	_legenda.grow_vertical = Control.GROW_DIRECTION_BOTH
	_legenda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legenda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legenda.add_theme_font_size_override("font_size", 56)
	_legenda.add_theme_color_override("font_color", Color8(246, 239, 228))
	_legenda.add_theme_color_override("font_outline_color", Color8(16, 12, 14))
	_legenda.add_theme_constant_override("outline_size", 14)
	add_child(_legenda)

	var topo := MarginContainer.new()
	topo.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	topo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var recorte := FolhaInferior.recuos(get_viewport_rect().size).x  # a câmera do celular
	topo.add_theme_constant_override("margin_top", 48 + int(recorte))
	topo.add_theme_constant_override("margin_right", 24)
	add_child(topo)
	_pular_btn = TouchButtonScript.new()
	_pular_btn.text = "Pular"
	_pular_btn.custom_minimum_size = Vector2(176, 96)
	_pular_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_pular_btn.pressed.connect(pular)
	topo.add_child(_pular_btn)
	_pular_btn.grab_focus()
	# Ligado depois do foco inicial, para não falar por cima da primeira legenda.
	_pular_btn.focus_entered.connect(func(): AccessibleAnnouncer.announce("focus", "Pular. Botão."))

	resized.connect(_aplicar)
	_aplicar()

## Recomeçar pela pausa leva a cena com o papel parado no meio: sem isto o tocador ficaria preso.
func _exit_tree() -> void:
	if paused and is_instance_valid(_papel):
		_papel.queue_free()

func _process(delta: float) -> void:
	if not paused and not _fechando:
		avancar(delta)

func tempo() -> float:
	return _t

func duracao() -> float:
	var total := 0.0
	for passo: Dictionary in _dados["passos"]:
		total += passo["dura"]
	return total

## O que a cena mostra no instante `t`.
func estado(t: float) -> Dictionary:
	var passos: Array = _dados["passos"]
	var i := 0
	var inicio := 0.0
	while i < passos.size() - 1 and t >= inicio + passos[i]["dura"]:
		inicio += passos[i]["dura"]
		i += 1
	var passo: Dictionary = passos[i]
	var local: float = t - inicio
	var luz: Dictionary = passo["luz"]
	var antes: Dictionary = passos[maxi(i - 1, 0)]["luz"]
	var zoom := 1.0
	var quanto := 1.0
	if CueSettings.vision_effects_enabled:
		var zoom_antes: float = passos[i - 1]["zoom"] if i > 0 else 1.0
		zoom = lerpf(zoom_antes, passo["zoom"], clampf(local / passo["dura"], 0.0, 1.0))
		quanto = smoothstep(0.0, TRANSICAO_SEG, local)
	var aberta := false
	for n: Array in passo["notas"]:
		if local >= n[2] and local < n[2] + n[3] * BOCA_ABERTA:
			aberta = true
	var saida := {"passo": i, "zoom": zoom, "legenda": passo["legenda"], "boca_aberta": aberta}
	for chave in ["dentro", "fora", "forca", "altura"]:
		saida[chave] = lerpf(antes[chave], luz[chave], quanto)
	return saida

## Os sons e as legendas que começam depois de `de` e até `ate`.
func eventos_entre(de: float, ate: float) -> Array:
	return _eventos.filter(func(e): return e.t > de and e.t <= ate)

func avancar(delta: float) -> void:
	if _fechando:
		return
	_t = minf(_t + delta, duracao())
	for evento: Dictionary in eventos_entre(_ultimo, _t):
		_soltar(evento)
	_ultimo = _t
	_aplicar()
	if _t >= duracao():
		_fechar()

func pular() -> void:
	if not _fechando and not paused and _t >= GUARDA_SEG:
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
	var agora := estado(_t)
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
		pular()

## Vale ao levantar o dedo, e só o toque que começou depois da guarda.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			_apertou = _t >= GUARDA_SEG
		elif _apertou:
			_apertou = false
			# O gesto de voltar e a barra de notificações cancelam o toque: aí ninguém quis pular.
			if not event.is_canceled():
				pular()
