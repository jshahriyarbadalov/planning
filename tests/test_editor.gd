## «Свой проект» (P-13): редактор — касания, история, проекты, 3D, вход из «Дома».
extends "res://tests/test_case.gd"

const ProjectEditor = preload("res://game/ui/editor.gd")
const Texts = preload("res://game/ui/texts.gd")
const PATH := "user://test_projects.json"
const C := 56.0


func _make(fresh: bool = true):
	if fresh and FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var e = ProjectEditor.new()
	e.setup(Texts.new("ru"), PATH)
	tree.root.add_child(e)
	if e.canvas == null:
		e._ready()
	e.canvas.size = Vector2(C * 12, C * 12)
	return e


static func pt(x: int, y: int) -> Vector2:
	return Vector2(x * C + C / 2.0, y * C + C / 2.0)


func _swipe(e, a: Vector2, b: Vector2) -> void:
	e.canvas.press(a)
	e.canvas.drag((a + b) / 2.0)
	e.canvas.drag(b)
	e.canvas.release(b)


func test_draw_move_resize_room() -> bool:
	var e = _make()
	check_eq(e.tool, "rooms", "начинаем с комнат")
	check_eq(e.title.text, "Свой проект", "заголовок")
	check(e.btn_3d.disabled, "без комнат 3D недоступно")
	_swipe(e, pt(2, 3), pt(4, 5))
	check_eq(e.project.rooms.size(), 1, "комната нарисована")
	check_eq(e.project.rect_of(0), Rect2i(2, 3, 3, 3), "по проведённому")
	check_eq(e.project.rooms[0]["type"], "living", "тип по умолчанию")
	check_eq(e.selected, 0, "новая выбрана")
	check(not e.btn_3d.disabled and not e.btn_delete.disabled, "3D и удаление доступны")
	_swipe(e, pt(3, 4), pt(5, 4))
	check_eq(e.project.rect_of(0), Rect2i(4, 3, 3, 3), "сдвинута")
	_swipe(e, pt(6, 5), pt(7, 7))
	check_eq(e.project.rect_of(0), Rect2i(4, 3, 4, 5), "растянута за уголок")
	_swipe(e, pt(2, 3), pt(5, 3))
	check_eq(e.project.rooms.size(), 1, "на чужую комнату — нет")
	check_eq(e.refused, 1, "отказ показан")
	check_eq(e.selected, -1, "после отказа ничего не выбрано")
	e.canvas.press(pt(5, 5))
	e.canvas.release(pt(5, 5))
	check_eq(e.selected, 0, "касание выбирает комнату")
	e.pick_type("kitchen")
	check_eq(e.project.rooms[0]["type"], "kitchen", "тип выбранной сменился")
	check_eq(e.history.size(), 4, "четыре изменения в истории")
	e.undo()
	check_eq(e.project.rooms[0]["type"], "living", "отменили смену типа")
	e.selected = 0
	e.delete_selected()
	check(e.project.rooms.is_empty(), "удалена")
	e.free()
	return ok()


func test_walls_windows_entrance() -> bool:
	var e = _make()
	e.set_tool("walls")
	check(not e.palette.visible, "палитра только для комнат")
	check_eq(e.hint.text.left(15), "Проведи пальцем", "подсказка инструмента")
	e.canvas.press(pt(9, 8))
	e.canvas.drag(pt(9, 3))  # быстрый свайп: одно событие движения
	e.canvas.release(pt(9, 3))
	check_eq(e.project.free_count(), 42, "убрали столбец")
	_swipe(e, pt(10, 3), pt(10, 4))
	check_eq(e.project.free_count(), 44, "добавили две клетки")
	e.set_tool("windows")
	e.canvas.press(Vector2(2 * C + 4, 4 * C + C / 2.0))
	e.canvas.release(Vector2(2 * C + 4, 4 * C + C / 2.0))
	check_eq(e.project.windows, [{"cell": 4 * 12 + 2, "side": 3}], "окно на левой стене")
	e.canvas.press(Vector2(4 * C + 4, 4 * C + C / 2.0))
	e.canvas.release(Vector2(4 * C + 4, 4 * C + C / 2.0))
	check_eq(e.refused, 1, "внутри — не окно")
	e.set_tool("entrance")
	e.canvas.press(Vector2(3 * C + C / 2.0, 3 * C + 3))
	e.canvas.release(Vector2(3 * C + C / 2.0, 3 * C + 3))
	check_eq(e.project.entrance, {"cell": 3 * 12 + 3, "side": 0}, "вход наверху")
	e.undo()
	check(e.project.entrance.is_empty(), "отмена убрала вход")
	e.free()
	return ok()


## Три проекта, каждый сохраняется; после перезапуска — те же.
func test_slots_saved() -> bool:
	var e = _make()
	_swipe(e, pt(2, 3), pt(3, 4))
	e._on_slot(1)
	check(e.project.rooms.is_empty(), "второй проект пустой")
	check(e.history.is_empty(), "своя история")
	e.set_tool("rooms")
	_swipe(e, pt(5, 5), pt(5, 5))
	e._on_slot(0)
	check_eq(e.project.rooms.size(), 1, "первый проект на месте")
	e.free()
	var e2 = _make(false)
	check_eq(e2.slot, 0, "открыт последний проект")
	check_eq(e2.project.rect_of(0), Rect2i(2, 3, 2, 2), "комната сохранилась")
	e2._on_slot(1)
	check_eq(e2.project.rect_of(0), Rect2i(5, 5, 1, 1), "второй проект сохранился")
	e2.free()
	return ok()


## Из «Дома» — «Свой проект»; 3D поверх редактора; «Закрыть» — обратно в игру.
func test_from_house_and_3d() -> bool:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var g: Control = load("res://game/ui/game.tscn").instantiate()
	g.save_path = "user://test_editor_progress.json"
	g.project_path = PATH
	g.sound = false
	tree.root.add_child(g)
	if g.board == null:
		g._ready()
	g.set_lang("ru")
	g.order = 10  # «Свой проект» открывается после 1-го этажа
	g.chapters_btn.pressed.emit()
	check_eq(g.picker_project.text, "Свой проект", "кнопка в доме")
	g.picker_project.pressed.emit()
	check(g.editor != null and not g.picker_layer.visible, "редактор открыт")
	var e = g.editor
	if e.canvas == null:
		e._ready()
	e.canvas.size = Vector2(C * 12, C * 12)
	_swipe(e, pt(2, 3), pt(4, 5))
	e.btn_3d.pressed.emit()
	check(g.house3d != null, "3D открыт")
	check(g.house3d.z_index > e.z_index, "3D поверх редактора")
	check_eq(g.house3d.lv.rooms.size(), 1, "в 3D — комната проекта")
	if g.house3d.world == null:
		g.house3d._ready()
	var tg: Vector3 = g.house3d._target
	check(tg.x < 0.0 and tg.z < 0.0, "камера крутится вокруг комнаты в левом верхнем углу плана, а не центра пустого плана: %s" % tg)
	g.house3d.close()
	e.btn_close.pressed.emit()
	check(g.editor == null, "редактор закрыт")
	g.free()
	return ok()
