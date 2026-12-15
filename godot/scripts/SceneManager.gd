extends CanvasLayer
## Autoload singleton — Gerenciador de transições de telas e cenas.
## Cria um overlay com fade suave de vídeo e áudio entre menus e gameplay.

signal transition_started(target_scene: String)
signal transition_finished(target_scene: String)

const MAIN_MENU_SCENE := "res://scenes/MainMenu.tscn"
const LEVEL_SELECT_SCENE := "res://scenes/LevelSelectScreen.tscn"
const GAMEPLAY_SCENE := "res://scenes/Playground.tscn"
## Telas que respondem ao gesto de voltar do Android, com handle_go_back().
const BACK_GROUP := "go_back"
## Segurar o botão de voltar repete a tecla, e a engine repete o pedido junto.
const BACK_REPEAT_GUARD_MS := 100

var _overlay: ColorRect
var _is_transitioning: bool = false
var _back_repeat_ms: int = -BACK_REPEAT_GUARD_MS
## De que tela a cena em curso foi aberta (a Capa ou o Diário): é para lá que o Bilhete volta.
var level_origin := LEVEL_SELECT_SCENE
## A lembrança de que se saiu da partida para o Diário, para ele reabrir no lugar dela. O
## Diário a apaga ao ler.
var level_left := ""
## Sai do app. Variável para o teste não encerrar a suíte.
var quit_app: Callable

func _ready() -> void:
	# Quem decide o que o gesto de voltar faz é a tela de cima, não a engine.
	get_tree().quit_on_go_back = false
	quit_app = get_tree().quit
	layer = 100 # Camada superior a todas as cenas
	_overlay = ColorRect.new()
	_overlay.color = Color(0.08, 0.08, 0.1, 1.0)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.modulate.a = 0.0
	add_child(_overlay)
	get_tree().root.window_input.connect(_on_window_input)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_BACK and event.echo:
		_back_repeat_ms = Time.get_ticks_msec()

## O gesto de voltar pela borda começa como um toque que o sistema depois cancela, e a engine
## entrega o cancelamento a botões e listas como se o dedo tivesse levantado. Aqui o evento
## ainda não chegou a eles.
func _on_window_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.is_canceled()):
		return
	# É o aviso com que a rolagem desfaz um aperto: nenhum botão dispara.
	get_tree().root.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
	# As listas não o ouvem e escolhem o item sob o dedo: o cancelamento segue para fora delas.
	event.position = Vector2(-10000, -10000)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()

## Um gesto, um efeito: fecha a lista aberta ou entrega à tela de cima, e só a ela.
## Durante a troca de cena não há tela para responder.
func _go_back() -> void:
	if _is_transitioning or Time.get_ticks_msec() - _back_repeat_ms < BACK_REPEAT_GUARD_MS:
		return
	# Listas de opções são subjanelas: o pedido de voltar não chega até elas.
	for window in get_tree().root.get_embedded_subwindows():
		if window is Popup:
			window.hide()
			return
	# A ordem do grupo é a da árvore: a última visível é a que está por cima.
	var screens := get_tree().get_nodes_in_group(BACK_GROUP)
	screens.reverse()
	for screen: CanvasItem in screens:
		if screen.is_visible_in_tree() and not screen.is_queued_for_deletion():
			screen.handle_go_back()
			return

func change_scene(scene_path: String, fade_duration: float = 0.25) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	transition_started.emit(scene_path)
	
	if not is_inside_tree() or get_tree() == null:
		_is_transitioning = false
		return

	var leaving: Node = get_tree().current_scene
	if scene_path == LEVEL_SELECT_SCENE and leaving != null \
			and leaving.scene_file_path == GAMEPLAY_SCENE and not LevelManager.is_sandbox:
		level_left = LevelManager.get_current_level().id

	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_overlay, "modulate:a", 1.0, fade_duration)
	tw.tween_callback(func():
		var err := get_tree().change_scene_to_file(scene_path)
		if err != OK:
			push_error("SceneManager: Erro ao carregar cena: %s" % scene_path)
	)
	tw.tween_interval(0.05)
	tw.tween_property(_overlay, "modulate:a", 0.0, fade_duration)
	tw.tween_callback(func():
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_is_transitioning = false
		transition_finished.emit(scene_path)
	)

func go_to_main_menu() -> void:
	change_scene(MAIN_MENU_SCENE)

func go_to_level_select() -> void:
	change_scene(LEVEL_SELECT_SCENE)

func start_level(level_id: String) -> void:
	# Da própria partida (a próxima cena, depois da vitória) a origem não muda.
	var current: Node = get_tree().current_scene if is_inside_tree() else null
	var from := current.scene_file_path if current != null else ""
	if from != GAMEPLAY_SCENE:
		level_origin = MAIN_MENU_SCENE if from == MAIN_MENU_SCENE else LEVEL_SELECT_SCENE
	LevelManager.is_sandbox = false
	if LevelManager.select_level(level_id):
		change_scene(GAMEPLAY_SCENE)
	else:
		push_error("SceneManager: Nível não encontrado: %s" % level_id)

func start_sandbox() -> void:
	LevelManager.is_sandbox = true
	change_scene(GAMEPLAY_SCENE)

func reload_current_scene() -> void:
	if get_tree() != null and get_tree().current_scene != null:
		change_scene(get_tree().current_scene.scene_file_path)
