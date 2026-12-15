extends "res://tests/test_case.gd"

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const FIX := "res://tests/fixtures/plans.json"


func _examples() -> Array:
	var d = load_json(FIX)
	return d["examples"] if d is Dictionary else []


func test_fixtures_valid() -> bool:
	var ex := _examples()
	check_eq(ex.size(), 3, "примеров")
	for e in ex:
		var lv = PlanLevel.from_dict(e["level"])
		check_eq(lv.validate().size(), 0, "%s: ошибки %s" % [e["name"], str(lv.validate())])
		for c in lv.conditions:
			check_eq(Conditions.check_format(lv, c), "", "%s: формат условия %s" % [e["name"], str(c)])
	return ok()


func test_json_roundtrip() -> bool:
	for e in _examples():
		var lv1 = PlanLevel.from_dict(e["level"])
		var d1: Dictionary = lv1.to_dict()
		var text := JSON.stringify(d1, "", true)
		var lv2 = PlanLevel.from_dict(JSON.parse_string(text))
		var d2: Dictionary = lv2.to_dict()
		check_eq(JSON.stringify(d2, "", true), JSON.stringify(d1, "", true), "%s: загрузить → сохранить → загрузить" % e["name"])
		check_eq(lv2.w, lv1.w, "ширина")
		check_eq(lv2.h, lv1.h, "высота")
		check_eq(lv2.cells, lv1.cells, "клетки")
		check_eq(lv2.entrance, lv1.entrance, "вход")
		check_eq(lv2.sun, lv1.sun, "солнце")
	return ok()


func test_parsed_fields() -> bool:
	var lv = PlanLevel.from_dict(_examples()[1]["level"])
	check_eq(lv.w, 5, "w")
	check_eq(lv.h, 4, "h")
	check_eq(lv.cells[3], PlanLevel.OUT, "клетка (3,0) вне квартиры")
	check_eq(lv.cells[2 * 5 + 1], PlanLevel.RISER, "стояк (1,2)")
	check_eq(lv.free_count(), 17, "клеток квартиры")
	check_eq(lv.room_area_sum(), 17, "площадь комнат")
	check_eq(lv.entrance, 1 * 5 + 4, "клетка входа")
	check_eq(lv.windows.size(), 2, "окон")
	return ok()


func test_room_rect_rotation() -> bool:
	var lv = PlanLevel.from_dict(_examples()[2]["level"])
	check_eq(lv.room_rect(1, {"x": 1, "y": 0, "rot": 0}), Rect2i(1, 0, 2, 3), "без поворота")
	check_eq(lv.room_rect(1, {"x": 1, "y": 0, "rot": 1}), Rect2i(1, 0, 3, 2), "поворот 90°")
	check_eq(lv.room_rect(1, {"x": 1, "y": 0, "rot": 2}), Rect2i(1, 0, 2, 3), "поворот 180° = без поворота")
	return ok()


func test_validate_catches_errors() -> bool:
	var base: Dictionary = _examples()[0]["level"]
	var d := base.duplicate(true)
	d["entrance"] = {"x": 1, "y": 1, "side": "W"}
	check(_has(PlanLevel.from_dict(d).validate(), "вход не смотрит наружу"), "вход внутрь квартиры")
	d = base.duplicate(true)
	d["windows"][0]["side"] = "S"
	check(_has(PlanLevel.from_dict(d).validate(), "окно 0 не смотрит наружу"), "окно внутрь квартиры")
	d = base.duplicate(true)
	d["rooms"][2]["w"] = 2
	check(_has(PlanLevel.from_dict(d).validate(), "площадь комнат"), "площадь не совпадает")
	d = base.duplicate(true)
	d["rooms"][0]["type"] = "garage"
	check(_has(PlanLevel.from_dict(d).validate(), "неизвестный тип"), "неизвестный тип комнаты")
	return ok()


func _has(errs: PackedStringArray, part: String) -> bool:
	for e in errs:
		if e.contains(part):
			return true
	return false
