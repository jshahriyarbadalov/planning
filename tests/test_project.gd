## «Свой проект» (P-13): модель макета без узлов.
extends "res://tests/test_case.gd"

const Project = preload("res://game/logic/project.gd")
const HouseModel = preload("res://game/logic/house_model.gd")
const Dir = preload("res://addons/master_core/grid/dir.gd")
const N := 12


func test_starter_and_rooms() -> bool:
	var p = Project.starter()
	check_eq(p.free_count(), 48, "стартовый план 8×6")
	check_eq(p.bbox(), Rect2i(2, 3, 8, 6), "по центру")
	check_eq(p.add_room("living", Rect2i(2, 3, 3, 3)), 0, "комната встала")
	check_eq(p.add_room("kitchen", Rect2i(4, 3, 2, 2)), -1, "пересечение — нельзя")
	check_eq(p.add_room("kitchen", Rect2i(9, 3, 2, 2)), -1, "за контуром — нельзя")
	check_eq(p.add_room("garage", Rect2i(5, 3, 1, 1)), -1, "неизвестный тип — нельзя")
	check_eq(p.add_room("kitchen", Rect2i(5, 3, 2, 2)), 1, "рядом — можно")
	check(p.set_rect(0, Rect2i(2, 6, 3, 3)), "сдвинули")
	check(not p.set_rect(0, Rect2i(4, 4, 3, 3)), "на кухню — нельзя")
	check(p.set_rect(0, Rect2i(2, 6, 3, 2)), "уменьшили")
	check(p.set_rect(1, Rect2i(5, 3, 5, 3)), "растянули до стены")
	check_eq(p.room_at(9, 5), 1, "клетка кухни")
	check_eq(p.room_at(2, 3), -1, "пустая клетка")
	return ok()


## Контур: клетка снаружи убирает комнату на ней и окна/вход не на наружном краю.
func test_paint_cleans_up() -> bool:
	var p = Project.starter()
	p.add_room("bedroom", Rect2i(7, 3, 3, 2))
	var i := 4 * N + 2
	check(p.toggle_window(i, Dir.W), "окно на левой стене")
	check(not p.toggle_window(4 * N + 3, Dir.W), "внутренний край — не окно")
	check(p.paint(1, 4, true), "добавили клетку слева")
	check(p.windows.is_empty(), "окно больше не на наружной стене — убрано")
	check(p.paint(9, 3, false), "убрали угол")
	check(p.rooms.is_empty(), "комната на убранной клетке исчезла")
	check(not p.paint(9, 3, false), "повторно — ничего")
	check(not p.paint(12, 0, true), "за полем — ничего")
	return ok()


func test_windows_and_entrance() -> bool:
	var p = Project.starter()
	var i := 3 * N + 4  # верхний ряд
	check(p.toggle_window(i, Dir.N), "окно")
	check(p.set_entrance(i, Dir.N), "вход на месте окна")
	check(p.windows.is_empty(), "окно заменено входом")
	check(p.is_entrance(i, Dir.N), "вход стоит")
	check(p.set_entrance(3 * N + 6, Dir.N), "вход переставили")
	check(not p.is_entrance(i, Dir.N), "вход один")
	check(p.toggle_window(3 * N + 6, Dir.N), "окно на месте входа")
	check(p.entrance.is_empty(), "вход заменён окном")
	check(not p.set_entrance(5 * N + 5, Dir.N), "внутри квартиры — нельзя")
	return ok()


## В 3D: план по контуру, раскладка и края пересчитаны; модель дома строится.
func test_to_level_for_3d() -> bool:
	var p = Project.starter()
	p.add_room("hall", Rect2i(2, 3, 2, 2))
	p.add_room("living", Rect2i(4, 3, 4, 3))
	p.set_entrance(4 * N + 2, Dir.W)
	p.toggle_window(3 * N + 5, Dir.N)
	var r: Dictionary = p.to_level()
	var lv = r["lv"]
	check_eq(Vector2i(lv.w, lv.h), Vector2i(8, 6), "обрезано по контуру")
	check_eq(r["layout"], [{"x": 0, "y": 0, "rot": 0}, {"x": 2, "y": 0, "rot": 0}], "раскладка")
	check_eq(lv.rooms[1], {"type": "living", "w": 4, "h": 3}, "комната")
	check_eq([lv.entrance, lv.entrance_side], [1 * 8 + 0, Dir.W], "вход")
	check_eq(lv.windows, [{"cell": 3, "side": Dir.N}], "окно")
	var m := HouseModel.build(lv, r["layout"])
	check_eq(m["floors"].size(), 2, "два пола")
	check_eq(m["entrance"].size(), 1, "вход в модели")
	check_eq(m["windows"].size(), 1, "окно в модели")
	check_eq(m["doors"].size(), 1, "дверь между прихожей и гостиной")
	return ok()


func test_roundtrip() -> bool:
	var p = Project.starter()
	p.paint(1, 3, true)
	p.add_room("kids", Rect2i(1, 3, 2, 3))
	p.toggle_window(3 * N + 1, Dir.W)
	p.set_entrance(8 * N + 5, Dir.S)
	var d: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	var q = Project.from_dict(preload("res://addons/master_core/level/json_io.gd").ints(d))
	check_eq(q.to_dict(), p.to_dict(), "через JSON без потерь")
	return ok()
