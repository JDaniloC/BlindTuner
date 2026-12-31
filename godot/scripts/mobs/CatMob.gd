extends "res://scripts/mobs/BaseMob.gd"
class_name CatMob
## Mimi o Gato — Companheiro felino do protagonista.
## Ronrona quando Arthur chega perto, servindo de âncora acústica no ambiente.
## Quando o jogador tateia de propósito por perto, solta um miado manhoso.

const CAT_TEXTURE_PATH := "res://assets/sprites/pipeline/character/mimi_idle_64x320.png"

func _ready() -> void:
	mob_name = "Mimi"
	idle_sound_id = "cat_purr"
	alert_sound_id = "cat_meow"
	is_passable = true
	super._ready()
	if _sprite != null:
		set_sheet(CAT_TEXTURE_PATH)
		_sprite.scale = base_scale
		set_shadow_size(10.0, 5.0)
		_start_breathing_animation(1.2, 0.05)

func _on_cane_heard(dist: float, is_rhythmic: bool, _note_key: String) -> void:
	super._on_cane_heard(dist, is_rhythmic, _note_key)
	if dist <= 140.0 and is_rhythmic:
		_animate_tail_swish()

func _animate_tail_swish() -> void:
	if _sprite == null:
		return
	var tw := create_tween()
	tw.tween_property(_sprite, "scale:x", base_scale.x * 1.15, 0.14).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_sprite, "scale:x", base_scale.x * 0.95, 0.14).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_sprite, "scale:x", base_scale.x, 0.12).set_trans(Tween.TRANS_SINE)
