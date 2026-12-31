extends "res://scripts/mobs/BaseMob.gd"
class_name CanaryMob
## Canário da Varanda — Pássaro cantor na gaiola aberta perto da samambaia.
## Canta quando Arthur chega perto, servindo de âncora musical.

func _ready() -> void:
	mob_name = "Canário da Varanda"
	idle_sound_id = "canary_sing"
	alert_sound_id = "canary_flap"
	is_passable = true
	super._ready()
	if _sprite != null:
		set_prop("gaiola_canario")
		_sprite.scale = base_scale
		set_shadow_size(10.0, 5.0)

func _on_cane_heard(dist: float, is_rhythmic: bool, _note_key: String) -> void:
	super._on_cane_heard(dist, is_rhythmic, _note_key)
	if dist <= 160.0:
		_animate_hop()

## A gaiola fica no pé: o canário só a faz balançar um pouco.
func _animate_hop() -> void:
	if _sprite == null:
		return
	var tw := create_tween()
	tw.tween_property(_sprite, "rotation", 0.06, 0.10).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_sprite, "rotation", -0.05, 0.14).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_sprite, "rotation", 0.0, 0.10).set_trans(Tween.TRANS_SINE)
