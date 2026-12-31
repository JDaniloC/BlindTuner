extends "res://scripts/mobs/BaseMob.gd"
class_name DogMob
## Thor o Cão Guardião — Cão leal do portão/vizinhança.
## Arfa quando Arthur chega perto e late quando ele tateia de propósito.

const DOG_TEXTURE_PATH := "res://assets/sprites/pipeline/character/thor_idle_64x320.png"

func _ready() -> void:
	mob_name = "Thor"
	idle_sound_id = "dog_pant"
	alert_sound_id = "dog_bark"
	is_passable = true
	super._ready()
	if _sprite != null:
		set_sheet(DOG_TEXTURE_PATH)
		_sprite.scale = base_scale
		set_shadow_size(13.0, 6.0)
		_start_breathing_animation(0.9, 0.05)

func _on_cane_heard(dist: float, is_rhythmic: bool, _note_key: String) -> void:
	super._on_cane_heard(dist, is_rhythmic, _note_key)
	if dist <= 150.0 and is_rhythmic:
		_animate_tail_wag()

func _animate_tail_wag() -> void:
	if _sprite == null:
		return
	var tw := create_tween()
	tw.tween_property(_sprite, "rotation", 0.08, 0.07).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_sprite, "rotation", -0.08, 0.07).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_sprite, "rotation", 0.06, 0.07).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_sprite, "rotation", 0.0, 0.07).set_trans(Tween.TRANS_SINE)
