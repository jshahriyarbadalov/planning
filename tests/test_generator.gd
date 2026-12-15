extends "res://tests/test_case.gd"

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")
const LayoutGenerator = preload("res://game/logic/layout_generator.gd")
const GreedyBot = preload("res://game/logic/greedy_bot.gd")
const FIX := "res://tests/fixtures/plans.json"

const CONFIGS := [
	{"w": 5, "h": 5, "rooms_min": 4, "rooms_max": 5},
	{"w": 6, "h": 6, "rooms_min": 5, "rooms_max": 6},
	{"w": 6, "h": 6, "rooms_min": 5, "rooms_max": 6, "shape": "L"},
	{"w": 6, "h": 7, "rooms_min": 6, "rooms_max": 7, "two_clients": true},
]


func _levels() -> Array:
	var out := []
	for ci in CONFIGS.size():
		for k in 3:
			var g = LayoutGenerator.new(CONFIGS[ci])
			var lv = g.generate(4000 + ci * 10 + k)
			check(lv != null, "конфиг %d, seed %d: уровня нет (%s)" % [ci, k, str(g.stats)])
			if lv != null:
				out.append(lv)
	return out


func _solve(lv) -> int:
	var s = LayoutSolver.new()
	s.store_solutions = 0
	return s.solve(lv)["solutions"]


## Каждый уровень: корректен, задуманное решение выигрывает, решатель независимо
## насчитывает столько же решений (≤ k), лишних условий нет, жадный бот проигрывает.
func test_generated_levels() -> bool:
	var levels := _levels()
	check_eq(levels.size(), 12, "уровней")
	for lv in levels:
		var tag := "seed %d (%d×%d)" % [lv.seed_value, lv.w, lv.h]
		check_eq(lv.validate().size(), 0, "%s: ошибки %s" % [tag, str(lv.validate())])
		check(Conditions.evaluate(lv, lv.solution)["win"], "%s: задуманное решение не выигрывает" % tag)
		var n := _solve(lv)
		check_eq(n, lv.meta["solutions"], "%s: решений по решателю" % tag)
		check(n >= 1 and n <= 2, "%s: решений %d, нужно 1..2" % [tag, n])
		check(lv.conditions.size() >= 2, "%s: условий меньше 2" % tag)
		for i in lv.conditions.size():
			check_eq(Conditions.check_format(lv, lv.conditions[i]), "", "%s: формат условия" % tag)
			var lv2 = PlanLevel.from_dict(lv.to_dict())
			lv2.conditions.remove_at(i)
			check(_solve(lv2) > n, "%s: условие %s лишнее" % [tag, str(lv.conditions[i])])
		check(not GreedyBot.play(lv)["win"], "%s: жадный бот выигрывает" % tag)
		var seen := {}
		for r in lv.rooms:
			var key := "%s|%d|%d" % [r["type"], mini(r["w"], r["h"]), maxi(r["w"], r["h"])]
			check(not seen.has(key), "%s: одинаковые комнаты %s" % [tag, key])
			seen[key] = true
	return ok()


func test_two_clients_marked() -> bool:
	var g = LayoutGenerator.new(CONFIGS[3])
	var lv = g.generate(4030)
	check(lv != null, "уровень есть")
	if lv != null:
		for i in lv.conditions.size():
			check_eq(lv.conditions[i].get("client", -1), i % 2, "клиент условия %d" % i)
	var plain = LayoutGenerator.new(CONFIGS[1]).generate(4031)
	check(plain != null, "обычный уровень есть")
	if plain != null:
		for c in plain.conditions:
			check(not c.has("client"), "у обычного уровня нет второго клиента")
	return ok()


func test_deterministic() -> bool:
	var a = LayoutGenerator.new(CONFIGS[1]).generate(777)
	var b = LayoutGenerator.new(CONFIGS[1]).generate(777)
	check(a != null and b != null, "уровни есть")
	if a != null and b != null:
		var da: Dictionary = a.to_dict()
		var db: Dictionary = b.to_dict()
		da.erase("meta")
		db.erase("meta")
		check_eq(JSON.stringify(da, "", true), JSON.stringify(db, "", true), "один seed — один уровень")
	return ok()


## Пример 1 решается «в лоб»: жадный бот его выигрывает.
func test_greedy_bot_wins_easy() -> bool:
	var d = load_json(FIX)
	var lv = PlanLevel.from_dict(d["examples"][0]["level"])
	var res: Dictionary = GreedyBot.play(lv)
	check(res["win"], "бот выигрывает пример 1")
	check_eq(res["placed"], 3, "поставлено комнат")
	return ok()
