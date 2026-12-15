extends Node
## Teclado e controle numa tela por cima de outra: o foco anda em laço pelos controles da
## tela e não alcança o que ficou atrás. Pai: a tela. Com uma folha ou uma subtela aberta
## (`livre` devolve false), quem cuida do foco é ela. Sem class_name (usar por preload).

const FolhaInferior := preload("res://scripts/FolhaInferior.gd")

var livre := func() -> bool: return true

func _input(event: InputEvent) -> void:
	var tela := get_parent() as Control
	if not tela.is_visible_in_tree() or not livre.call() or not FolhaInferior.NAVEGACAO.any(
			func(action: StringName): return event.is_action_pressed(action, true)):
		return
	var alvos := tela.find_children("*", "Control", true, false).filter(func(c: Control):
		return c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() \
			and not c.is_queued_for_deletion())
	if alvos.is_empty():
		return
	FolhaInferior.ligar_em_laco(alvos)
	var focado := get_viewport().gui_get_focus_owner()
	if focado == null or not tela.is_ancestor_of(focado):
		alvos[0].grab_focus()
		get_viewport().set_input_as_handled()
