## «Клиент передумал» (P-11): данные кампании, логика, норма ходов.
extends "res://tests/test_case.gd"

const PlanLevel = preload("res://game/logic/plan_level.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const Twist = preload("res://game/logic/twist.gd")
const Stars = preload("res://game/logic/stars.gd")
const PACK := "res://levels/packs/campaign_v0.json"


static func first_twist() -> int:
	var d: Dictionary = read_pack()
	for k in d["levels"].size():
		if d["levels"][k].has("twist"):
			return k
	return -1


static func read_pack() -> Dictionary:
	return preload("res://addons/master_core/level/json_io.gd").read(PACK)


## Раскладка, которая выполняет видимые желания, но не скрытые (из перебора).
static func phase1_miss(lv) -> Array:
	var s = LayoutSolver.new()
	s.store_solutions = 400
	s.max_solutions = 400
	var f = Twist.full(lv)
	for lay in s.solve(lv)["stored"]:
		if not Conditions.evaluate(f, lay)["win"]:
			return lay
	return []


## Пак: по одному заказу с «передумал» в главах 3–20, не босс и не новое условие;
## без скрытого желания у заказа ≥ 3 решений, решение уровня выполняет все желания,
## и раскладка «решил видимое, но не скрытое» существует.
func test_pack_twists() -> bool:
	var levels: Array = load_json(PACK)["levels"]
	var per_chapter := {}
	for k in levels.size():
		var d: Dictionary = levels[k]
		if not d.has("twist"):
			continue
		var m: Dictionary = d["meta"]
		var ch := int(m["chapter"])
		per_chapter[ch] = int(per_chapter.get(ch, 0)) + 1
		check(ch >= 3, "№%d: «передумал» с 3-й главы" % (k + 1))
		check(not m["boss"] and String(m["intro"]) == "", "№%d: не босс и не новое условие" % (k + 1))
		var lv = PlanLevel.from_dict(d)
		check(not lv.conditions.is_empty() and lv.twist.size() == 1, "№%d: видимые и одно скрытое" % (k + 1))
		var s = LayoutSolver.new()
		s.max_solutions = 3
		check_eq(int(s.solve(lv)["solutions"]), 3, "№%d: видимое решается разными способами" % (k + 1))
		var f = Twist.full(lv)
		check(Conditions.evaluate(f, lv.solution)["win"], "№%d: решение выполняет все желания" % (k + 1))
		var s2 = LayoutSolver.new()
		var full_n := int(s2.solve(f)["solutions"])
		check(full_n >= 1 and full_n <= 2, "№%d: со скрытым — 1–2 решения (%d)" % [k + 1, full_n])
		check(not phase1_miss(lv).is_empty(), "№%d: можно решить видимое и не угадать скрытое" % (k + 1))
	check_eq(per_chapter.size(), 18, "главы с «передумал»")
	for ch in per_chapter:
		check_eq(per_chapter[ch], 1, "глава %d: один такой заказ" % ch)
	return ok()


func test_apply_and_roundtrip() -> bool:
	var d: Dictionary = load_json(PACK)["levels"][first_twist()]
	var lv = PlanLevel.from_dict(d)
	var n: int = lv.conditions.size()
	var t: Dictionary = lv.twist[0]
	check_eq(PlanLevel.from_dict(lv.to_dict()).twist, lv.twist, "twist переживает to_dict")
	var added := Twist.apply(lv)
	check_eq(added, [n], "номер добавленного желания")
	check_eq(lv.conditions[n], t, "добавлено скрытое желание")
	check(lv.twist.is_empty(), "скрытых больше нет")
	check(not lv.to_dict().has("twist"), "в словаре нет пустого twist")
	return ok()


## Сколько переставлять: от решения — 0; от «не угадал» — от 1 до всех комнат.
func test_rework() -> bool:
	var lv = PlanLevel.from_dict(load_json(PACK)["levels"][first_twist()])
	check_eq(Twist.rework(lv, lv.solution), 0, "из решения переставлять нечего")
	var miss := phase1_miss(lv)
	var k := Twist.rework(lv, miss)
	check(k >= 1 and k <= lv.rooms.size(), "не угадал: переставить %d" % k)
	check_eq(Twist.extra_moves(0), 0, "добавка 0")
	check_eq(Twist.extra_moves(2), 3, "две комнаты: снять одну + две поставить")
	# одинаковые комнаты, переставленные между собой, — не ошибка
	var lay: Array = lv.solution.duplicate(true)
	var refd := LayoutSolver.referenced_rooms(Twist.full(lv))
	for a in lv.rooms.size():
		for b in range(a + 1, lv.rooms.size()):
			if not refd.has(a) and not refd.has(b) and LayoutSolver.group_key(lv, a, refd) == LayoutSolver.group_key(lv, b, refd):
				var tmp = lay[a]
				lay[a] = lay[b]
				lay[b] = tmp
	check_eq(Twist.rework(lv, lay), 0, "перестановка одинаковых комнат")
	return ok()


func test_stars_extra() -> bool:
	check_eq(Stars.par(6, 3), 9, "норма с добавкой")
	check_eq(Stars.stars(9, 6, 3), 3, "в норму — три звезды")
	check_eq(Stars.stars(12, 6, 3), 2, "+3 — две")
	check_eq(Stars.stars(13, 6, 3), 1, "+4 — одна")
	check_eq(Stars.stars(6, 6), 3, "без добавки как раньше")
	return ok()
