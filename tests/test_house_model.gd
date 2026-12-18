extends "res://tests/test_case.gd"

## Модель дома для 3D-показа: стены, окна, двери совпадают с планом.

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const HouseModel = preload("res://game/logic/house_model.gd")
const FIX := "res://tests/fixtures/plans.json"


func _levels() -> Array:
	var out := []
	for e in load_json(FIX)["examples"]:
		out.append(PlanLevel.from_dict(e["level"]))
	var camp = load_json("res://levels/packs/campaign_v0.json")
	for k in [0, 57, 199]:
		out.append(PlanLevel.from_dict(camp["levels"][k]))
	return out


func test_counts_match_plan() -> bool:
	for lv in _levels():
		var tag := "seed %d (%d×%d)" % [lv.seed_value, lv.w, lv.h]
		var m := HouseModel.build(lv, lv.solution)
		var ev := Conditions.evaluate(lv, lv.solution)
		check_eq(m["floors"].size(), lv.rooms.size(), "%s: полов" % tag)
		check_eq(m["windows"].size(), lv.windows.size(), "%s: окон" % tag)
		check_eq(m["entrance"].size(), 1, "%s: одна входная дверь" % tag)
		# пар соседних комнат столько же, сколько рёбер в графе соседства
		var nr: int = lv.rooms.size()
		var pairs := 0
		for a in nr:
			for b in range(a + 1, nr):
				pairs += ev["adj"][a * nr + b]
		check_eq(m["pairs"], pairs, "%s: пар соседей" % tag)
		check_eq(m["doors"].size(), pairs, "%s: по двери на пару соседей" % tag)
		# каждый край на границе комнат — ровно в одной группе
		var expected := 0
		var owner: PackedInt32Array = ev["owner"]
		for i in lv.w * lv.h:
			if owner[i] < 0:
				continue
			for d in 4:
				var j: int = preload("res://addons/master_core/grid/grid.gd").neighbor(lv.w, lv.h, i, d)
				var b: int = owner[j] if j >= 0 else -1
				if b < 0 or b > owner[i]:
					expected += 1
		var got: int = m["walls"].size() + m["windows"].size() + m["doors"].size() + m["entrance"].size()
		check_eq(got, expected, "%s: краёв учтено" % tag)
		var risers: int = m["posts"].filter(func(p): return p["kind"] == "riser").size()
		var want_r := 0
		for c in lv.cells:
			if c == PlanLevel.RISER:
				want_r += 1
		check_eq(risers, want_r, "%s: стояков" % tag)
	return ok()


func test_wave_starts_at_entrance() -> bool:
	for lv in _levels():
		var order := HouseModel.wave_order(lv, lv.solution)
		check_eq(order.size(), lv.rooms.size(), "все комнаты в волне")
		var ev := Conditions.evaluate(lv, lv.solution)
		var first: int = order[0]
		var ent_room: int = ev["entrance_room"]
		# первой идёт прихожая или комната не дальше неё от входа
		check(first == ent_room or HouseModel._center(lv, lv.solution, first).distance_to(Vector2(lv.entrance % lv.w, lv.entrance / lv.w)) <= HouseModel._center(lv, lv.solution, ent_room).distance_to(Vector2(lv.entrance % lv.w, lv.entrance / lv.w)), "волна от входа")
	return ok()
