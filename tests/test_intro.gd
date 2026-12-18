extends "res://tests/test_case.gd"

## Заставка «Active Dream Studio» при запуске (перенесена из «Давления»).

const StudioIntro = preload("res://game/ui/studio_intro.gd")


func _make() -> Control:
	var g: Control = load("res://game/ui/game.tscn").instantiate()
	g.save_path = "user://test_progress_intro.json"
	g.sound = false
	tree.root.add_child(g)
	if g.board == null:
		g._ready()
	return g


func _intros(scene: Node) -> Array:
	var res := []
	for ch in scene.get_children():
		if ch.get_script() == StudioIntro:
			res.append(ch)
	return res


func test_duration_in_range() -> bool:
	var t := StudioIntro.total_time()
	check(t >= 1.5 and t <= 2.5, "заставка 1,5–2,5 с, сейчас %.1f" % t)
	return ok()


func test_not_shown_in_tests_and_screenshots() -> bool:
	var g := _make()
	check(_intros(g).is_empty(), "без настоящего запуска заставки нет — тесты и скриншоты её не ждут")
	g.free()
	return ok()


func test_on_top_and_blocks_taps() -> bool:
	var g := _make()
	g.set_anchors_preset(Control.PRESET_TOP_LEFT)
	g.size = Vector2(720, 1280)
	var intro: Control = g.show_intro()
	check_eq(g.get_child(g.get_child_count() - 1), intro, "заставка поверх наставника и окна победы")
	check_eq(intro.mouse_filter, Control.MOUSE_FILTER_STOP, "касание не проходит к полю")
	check_eq(intro.size, g.size, "заставка на весь экран")
	check(intro.z_index > g.face.z_index, "заставка выше лица клиента")
	g.free()
	return ok()


func test_tap_skips() -> bool:
	var g := _make()
	var intro: Control = g.show_intro()
	var got := [false]
	intro.finished.connect(func() -> void: got[0] = true)
	intro.skip(0.0)
	check(got[0], "после пропуска сигнал finished")
	check(intro.is_queued_for_deletion(), "заставка убирается")
	intro.skip(0.0)  # второй пропуск ничего не ломает
	g.free()
	return ok()


## Загрузочный экран без логотипа Godot, фон как у заставки — переход не мигает.
func test_boot_splash_matches() -> bool:
	check_eq(ProjectSettings.get_setting("application/boot_splash/show_image", true), false, "без картинки Godot")
	var bg: Color = ProjectSettings.get_setting("application/boot_splash/bg_color", Color.BLACK)
	check(bg.is_equal_approx(StudioIntro.COLORS["bg"]) or bg.to_html(false) == StudioIntro.COLORS["bg"].to_html(false), "фон загрузки = фон заставки (%s)" % bg.to_html(false))
	return ok()
