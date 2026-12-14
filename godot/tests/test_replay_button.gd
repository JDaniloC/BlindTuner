extends GutTest
## "Ouvir de novo", fora da pílula. O toque real na cena está em test_act_hud.gd.

const ReplayScript := preload("res://scripts/ReplayButton.gd")

func _button() -> Button:
	var b: Button = ReplayScript.new()
	add_child_autofree(b)
	return b

func test_the_button_says_what_it_does_without_emoji():
	assert_eq(_button().text, "Ouvir de novo")

func test_reaching_listen_by_keyboard_still_says_what_it_does():
	var b := _button()
	AccessibleAnnouncer._last_announced_text = ""
	b.grab_focus()
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Ouvir a nota novamente")

func test_it_darkens_with_the_hud():
	var b := _button()
	b.set_night(true)
	assert_lt((b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color.get_luminance(), 0.2)
	b.set_night(false)
	assert_gt((b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color.get_luminance(), 0.8)
