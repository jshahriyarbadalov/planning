extends "res://tests/test_case.gd"

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const FIX := "res://tests/fixtures/plans.json"


func _examples() -> Array:
	var d = load_json(FIX)
	return d["examples"] if d is Dictionary else []


func _layout(e: Dictionary, lv, name: String) -> Array:
	if name == "solution":
		return lv.solution
	return e["traps"][name]


func test_solutions_win() -> bool:
	for e in _examples():
		var lv = PlanLevel.from_dict(e["level"])
		var ev := Conditions.evaluate(lv, lv.solution)
		check(ev["full"], "%s: план не заполнен (пустых %d, наложений %d)" % [e["name"], ev["empty"], ev["overlap"]])
		check(ev["win"], "%s: решение не выигрывает, условия %s" % [e["name"], str(ev["conds"])])
	return ok()


func test_traps_match_expectations() -> bool:
	for e in _examples():
		var lv = PlanLevel.from_dict(e["level"])
		var want_all: Dictionary = e["trap_expect"]
		for trap in want_all:
			var ev := Conditions.evaluate(lv, e["traps"][trap])
			var want: Dictionary = want_all[trap]
			for key in want:
				var got = ev[key]
				var exp = want[key]
				if exp is Array:
					got = Array(got)
					exp = (exp as Array).map(func(v): return int(v) if v is float else v)
				check_eq(got, exp, "%s / %s: %s" % [e["name"], trap, key])
	return ok()


func test_checks() -> bool:
	for e in _examples():
		var lv = PlanLevel.from_dict(e["level"])
		for k in e["checks"].size():
			var ch: Dictionary = e["checks"][k]
			var c: Dictionary = ch["cond"]
			check_eq(Conditions.check_format(lv, c), "", "формат %s" % str(c))
			var ev := Conditions.evaluate(lv, _layout(e, lv, ch["layout"]))
			check_eq(Conditions.check_one(lv, c, ev), ch["expect"], "%s / %s: %s" % [e["name"], ch["layout"], str(c)])
	return ok()


## Каждое из 8 условий встречается и выполненным, и нарушенным.
func test_every_condition_both_ways() -> bool:
	var seen := {}
	for e in _examples():
		var lv = PlanLevel.from_dict(e["level"])
		var ev := Conditions.evaluate(lv, lv.solution)
		for k in lv.conditions.size():
			seen[_key(lv.conditions[k]["type"], ev["conds"][k])] = true
		for trap in e["traps"]:
			var evt := Conditions.evaluate(lv, e["traps"][trap])
			for k in lv.conditions.size():
				seen[_key(lv.conditions[k]["type"], evt["conds"][k])] = true
		for ch in e["checks"]:
			seen[_key(ch["cond"]["type"], ch["expect"])] = true
	for t in Conditions.ROOM_KEYS:
		check(seen.has(_key(t, true)), "%s: нет случая «выполнено»" % t)
		check(seen.has(_key(t, false)), "%s: нет случая «нарушено»" % t)
	return ok()


func test_check_format_errors() -> bool:
	var lv = PlanLevel.from_dict(_examples()[0]["level"])
	check(Conditions.check_format(lv, {"type": "pool", "room": 0}) != "", "неизвестный тип")
	check(Conditions.check_format(lv, {"type": "window"}) != "", "нет поля room")
	check(Conditions.check_format(lv, {"type": "window", "room": 9}) != "", "нет такой комнаты")
	check(Conditions.check_format(lv, {"type": "adjacent", "a": 1, "b": 1}) != "", "комната сама с собой")
	check(Conditions.check_format(lv, {"type": "far", "room": 1}) != "", "far без between")
	return ok()


func test_empty_layout() -> bool:
	var lv = PlanLevel.from_dict(_examples()[0]["level"])
	var ev := Conditions.evaluate(lv, [])
	check_eq(ev["empty"], lv.free_count(), "все клетки пусты")
	check(not ev["full"], "не заполнен")
	check(not ev["win"], "не выигрыш")
	check_eq(ev["entrance_room"], -1, "комнаты со входом нет")
	return ok()


func _key(t: String, v: bool) -> String:
	return "%s:%s" % [t, "1" if v else "0"]
