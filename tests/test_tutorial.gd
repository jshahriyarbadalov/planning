extends "res://tests/test_case.gd"

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")
const LESSONS := "res://levels/tutorial/lessons.json"
const LANGS := ["ru", "en", "az"]
const BASE_TYPES := ["window", "entrance", "riser"]


func _texts(lang: String) -> Dictionary:
	var d = load_json("res://data/texts/tutorial_%s.json" % lang)
	return d["texts"] if d is Dictionary else {}


func test_lessons_solvable() -> bool:
	var d = load_json(LESSONS)
	check_eq(d["lessons"].size(), 5, "уроков")
	for les in d["lessons"]:
		var lv = PlanLevel.from_dict(les["level"])
		check_eq(lv.validate().size(), 0, "%s: ошибки %s" % [les["id"], str(lv.validate())])
		check(Conditions.evaluate(lv, lv.solution)["win"], "%s: решение не выигрывает" % les["id"])
		var s = LayoutSolver.new()
		check(s.solve(lv)["solutions"] >= 1, "%s: решатель не нашёл решения" % les["id"])
		for c in lv.conditions:
			check(BASE_TYPES.has(c["type"]), "%s: в обучении только окно, вход, стояк" % les["id"])
	return ok()


## Урок «поворот»: комнату нельзя поставить, не повернув.
func test_rotate_lesson_needs_rotation() -> bool:
	var d = load_json(LESSONS)
	var les: Dictionary = d["lessons"][1]
	var lv = PlanLevel.from_dict(les["level"])
	var rect: Rect2i = lv.room_rect(1, {"x": 1, "y": 0, "rot": 0})
	check(rect.end.y > lv.h, "без поворота коридор не помещается")
	return ok()


## Все ключи текстов есть на трёх языках, наборы ключей совпадают, пустых нет.
func test_texts_three_languages() -> bool:
	var ru := _texts("ru")
	check(ru.size() > 0, "русские тексты")
	for lang in LANGS:
		var t := _texts(lang)
		check_eq(t.size(), ru.size(), "%s: число ключей" % lang)
		for k in ru:
			check(t.has(k) and String(t[k]).strip_edges() != "", "%s: нет текста %s" % [lang, k])
	var d = load_json(LESSONS)
	for les in d["lessons"]:
		for st in les["steps"]:
			check(ru.has(st["text"]), "%s: ключ %s не найден" % [les["id"], st["text"]])
	for t in Conditions.ROOM_KEYS:
		if not BASE_TYPES.has(t):
			check(ru.has("intro_" + t), "нет карточки intro_%s" % t)
	return ok()
