extends SceneTree
## Toca as cenas animadas na ordem da história, passando os quadros sozinho, para o Godot gravar em vídeo.
## Uso: godot --path godot --resolution 1920x1080 --fixed-fps 30 --write-movie C:/caminho/cenas.avi
##        -s tools/gravar_cenas.gd [-- id id]
## Sem ids, grava todas. Quem chama converte o AVI (ffmpeg). A voz do narrador é do sistema e não entra na gravação.

const LEITURA_SEG := 1.4  ## quanto o quadro fica parado, pronto, antes de passar
const TITULO_SEG := 1.6

func _initialize() -> void:
	await process_frame  # os autoloads só existem depois do primeiro quadro
	# Direto nas variáveis: os "set_" gravariam no save de quem joga.
	root.get_node("AccessibleAnnouncer").tts_enabled = false
	root.get_node("CueSettings").vision_effects_enabled = true
	var Cena: GDScript = load("res://scripts/Cena.gd")
	var so := OS.get_cmdline_user_args()

	var fundo := ColorRect.new()
	fundo.color = Color.BLACK
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(fundo)
	var titulo := Label.new()
	titulo.set_anchors_preset(Control.PRESET_FULL_RECT)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	titulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titulo.add_theme_font_size_override("font_size", 64)
	titulo.add_theme_color_override("font_color", Color8(246, 239, 228))
	root.add_child(titulo)

	for fase: Dictionary in load("res://scripts/NovaHistoria.gd").CENAS:
		# A cena do meio de uma aula vem depois da de abertura e antes da de vitória.
		var ids: Array = [fase.get("cena_antes", "")]
		ids.append_array(fase.get("aula", []).map(func(p): return p.get("cena", "")))
		ids.append(fase.get("cena", ""))
		for id: String in ids:
			if id == "" or (not so.is_empty() and not id in so):
				continue
			titulo.text = "%s\n%s" % [fase.titulo, fase.fase]
			await _esperar(TITULO_SEG)
			titulo.text = ""
			await _tocar(Cena, id)
			print("gravada %s" % id)
	quit()

func _tocar(Cena: GDScript, id: String) -> void:
	var cena: Control = Cena.new()
	cena.setup(id)
	root.add_child(cena)
	cena._pular_btn.visible = false
	cena._continuar_btn.visible = false
	var fim := [false]
	cena.finished.connect(func(): fim[0] = true)
	var parado := 0.0
	while not fim[0]:
		await process_frame
		if cena.tempo() < cena._dados["quadros"][cena.quadro()]["dura"]:
			parado = 0.0
			continue
		parado += root.get_process_delta_time()
		if parado >= LEITURA_SEG:
			parado = 0.0
			cena.continuar()
	await _esperar(1.0)  # a cena some sozinha

func _esperar(segundos: float) -> void:
	var falta := segundos
	while falta > 0.0:
		await process_frame
		falta -= root.get_process_delta_time()
