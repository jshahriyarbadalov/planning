extends "res://tests/test_case.gd"

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const Hints = preload("res://game/logic/hints.gd")


func _campaign(k: int):
	return PlanLevel.from_dict(load_json("res://levels/packs/campaign_v0.json")["levels"][k])


func _empty(lv) -> Array:
	var a := []
	a.resize(lv.rooms.size())
	return a


func test_tip_on_empty_points_to_first_room() -> bool:
	var lv = _campaign(5)
	var t := Hints.tip(lv, _empty(lv))
	check(t["kind"] == "cond" or t["kind"] == "start", "на пустом плане — с чего начать")
	check_eq(t["room"], Hints.order(lv)[0], "начинать от входа")
	if t["kind"] == "cond":
		var c: Dictionary = lv.conditions[t["cond"]]
		check(c.values().has(t["room"]), "желание про эту комнату")
	return ok()


func test_tip_finds_wrong_room() -> bool:
	var lv = _campaign(5)
	var lay := _empty(lv)
	# поставить первую комнату волны правильно, вторую — куда-нибудь не туда
	var o := Hints.order(lv)
	lay[o[0]] = lv.solution[o[0]]
	var r: int = o[1]
	var placed_wrong := false
	for y in lv.h:
		for x in lv.w:
			var p := {"x": x, "y": y, "rot": 0}
			var rect := Rect2i(lv.room_rect(r, p))
			if rect.end.x > lv.w or rect.end.y > lv.h:
				continue
			if rect == Rect2i(lv.room_rect(r, lv.solution[r])):
				continue
			if not rect.intersects(Rect2i(lv.room_rect(o[0], lay[o[0]]))):
				lay[r] = p
				placed_wrong = true
				break
		if placed_wrong:
			break
	check(placed_wrong, "нашли неверное место")
	var t := Hints.tip(lv, lay)
	check_eq(t["kind"], "wrong", "совет — комната не на месте")
	check_eq(t["room"], r, "именно эта комната")
	return ok()


## Ходы мастера по очереди решают любой заказ с нуля.
func test_master_moves_solve() -> bool:
	for k in [0, 57, 120, 199]:
		var lv = _campaign(k)
		var lay := _empty(lv)
		for step in lv.rooms.size() + 2:
			var mv := Hints.master_move(lv, lay)
			if mv["room"] < 0:
				break
			for x in mv["remove"]:
				lay[x] = null
			lay[mv["room"]] = lv.solution[mv["room"]]
		check(Conditions.evaluate(lv, lay)["win"], "заказ %d решён ходами мастера" % (k + 1))
		check_eq(Hints.tip(lv, lay)["kind"], "none", "после решения советовать нечего")
	return ok()


func test_master_move_clears_blocking_room() -> bool:
	var lv = _campaign(57)
	var lay := _empty(lv)
	var o := Hints.order(lv)
	var a: int = o[0]
	# поставить другую комнату на место первой (если влезает) — ход мастера должен её убрать
	for r in o.slice(1):
		var p: Dictionary = lv.solution[a].duplicate()
		var rect := Rect2i(lv.room_rect(r, p))
		if rect.end.x <= lv.w and rect.end.y <= lv.h:
			lay[r] = p
			var mv := Hints.master_move(lv, lay)
			check_eq(mv["room"], a, "ставим первую комнату волны")
			check(mv["remove"].has(r), "мешающая комната убирается")
			return ok()
	return ok()
