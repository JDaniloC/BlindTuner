extends SceneTree
## Ferramenta de teste: abre o jogo direto num nível, sem depender do progresso.
##   godot --path godot -s tools/jogar_nivel.gd -- ch3_saguao_embarque

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	root.get_node("SceneManager").start_level(args[0] if not args.is_empty() else "ch1_tempo_partitura")
