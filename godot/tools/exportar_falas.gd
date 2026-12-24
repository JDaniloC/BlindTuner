extends SceneTree
## Lista as falas do jogo para gravar a dublagem. Cada entrada diz o arquivo que o jogo vai tocar.
## Uso: godot --headless --path godot -s tools/exportar_falas.gd -- saida.json

func _initialize() -> void:
	await process_frame  # os autoloads só existem depois do primeiro quadro
	var saida := OS.get_cmdline_user_args()[0]
	var falas: Array = load("res://scripts/Fala.gd").todas()
	var file := FileAccess.open(saida, FileAccess.WRITE)
	file.store_string(JSON.stringify(falas, "\t"))
	print("%d falas em %s" % [falas.size(), saida])
	quit()
