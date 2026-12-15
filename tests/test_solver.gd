extends "res://tests/test_case.gd"

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")
const RandomPlans = preload("res://tools/random_plans.gd")
const FIX := "res://tests/fixtures/plans.json"


func test_fixtures_solved() -> bool:
	var d = load_json(FIX)
	for e in d["examples"]:
		var lv = PlanLevel.from_dict(e["level"])
		var s = LayoutSolver.new()
		var res: Dictionary = s.solve(lv)
		check(res["solutions"] >= 1, "%s: решений нет" % e["name"])
		check(not res["aborted"], "%s: не досчитан" % e["name"])
		for lay in res["stored"]:
			check(Conditions.evaluate(lv, lay)["win"], "%s: сохранённое решение не выигрывает" % e["name"])
	return ok()


## Пример 1 (4×3: комнаты 1×3, 3×2, 3×1, повороты разрешены), посчитано вручную.
## Одна из узких комнат (1×3 или 3×1) стоит столбиком у левого или правого края
## (4 семейства), остальные две заполняют квадрат 3×3 четырьмя способами: 16.
## Раскладки «обе узкие комнаты столбиками у краёв» попали в два семейства: 16 − 2 = 14.
## С условиями прихожая обязана стоять в левом столбце (вход), кухня накрывает
## окно (2,0): кухня сверху, кухня вертикально в x1..2, кухня вертикально в x2..3 = 3.
func test_known_tiling_count() -> bool:
	var d = load_json(FIX)
	var lv = PlanLevel.from_dict(d["examples"][0]["level"])
	var s = LayoutSolver.new()
	s.use_conditions = false
	check_eq(s.solve(lv)["solutions"], 14, "раскладок без условий")
	s = LayoutSolver.new()
	check_eq(s.solve(lv)["solutions"], 3, "решений с условиями")
	return ok()


## Одинаковые комнаты не размножают решения перестановками.
func test_identical_rooms_counted_once() -> bool:
	var lv = PlanLevel.from_dict({
		"plan": ["..", ".."], "entrance": {"x": 0, "y": 0, "side": "W"}, "windows": [],
		"rooms": [{"type": "storage", "w": 1, "h": 2}, {"type": "storage", "w": 1, "h": 2}],
	})
	var s = LayoutSolver.new()
	s.use_conditions = false
	# два столбика или две строки; перестановка одинаковых не считается
	check_eq(s.solve(lv)["solutions"], 2, "две одинаковые 1×2 в 2×2")
	# если на одну из них ссылается условие — комнаты различимы, раскладок вдвое больше
	lv.conditions = [{"type": "window", "room": 0}]
	lv.windows.append({"cell": 0, "side": 0})
	s = LayoutSolver.new()
	s.use_conditions = true
	check_eq(s.solve(lv)["solutions"], 2, "с условием «окно у комнаты 0»: комната 0 в левом столбце или в верхней строке")
	return ok()


func test_limits() -> bool:
	var lv = RandomPlans.make(7, 6, 6, 9, 0, false, false)
	var s = LayoutSolver.new()
	s.use_conditions = false
	s.node_limit = 50
	var res: Dictionary = s.solve(lv)
	check(res["aborted"], "предел узлов")
	s = LayoutSolver.new()
	s.use_conditions = false
	s.max_solutions = 1
	res = s.solve(lv)
	check_eq(res["solutions"], 1, "остановка после 1 решения")
	check(res["stopped"], "флаг stopped")
	return ok()


## Решатель совпадает с полным перебором на 100 случайных маленьких планах.
func test_matches_brute_force() -> bool:
	var checked := 0
	for k in 100:
		var w := 3 + k % 2
		var h := 3 + (k / 2) % 2
		var nr := 3 + k % 3
		var lv = RandomPlans.make(1000 + k, w, h, nr, k % 5, k % 3 == 0, k % 2 == 0)
		var bf := _brute(lv)
		var s1 = LayoutSolver.new()
		s1.use_conditions = false
		var tilings: int = s1.solve(lv)["solutions"]
		var s2 = LayoutSolver.new()
		var wins: int = s2.solve(lv)["solutions"]
		check_eq(tilings, bf["tilings"], "план %d (%d×%d, %d комнат): раскладок" % [k, w, h, nr])
		check_eq(wins, bf["wins"], "план %d: решений с условиями %s" % [k, str(lv.conditions)])
		check(wins >= 1 or k % 2 == 1, "план %d: условия верны для известного решения, а решений нет" % k)
		checked += 1
	check_eq(checked, 100, "проверено планов")
	return ok()


## Полный перебор: каждая комната в каждой позиции и ориентации, только без наложений.
## Одинаковые раскладки (перестановки взаимозаменяемых комнат) склеиваются по ключу.
func _brute(lv) -> Dictionary:
	var refd: Dictionary = LayoutSolver.referenced_rooms(lv)
	var refd_none := {}
	var owner := PackedInt32Array()
	owner.resize(lv.w * lv.h)
	owner.fill(-1)
	var place := []
	place.resize(lv.rooms.size())
	var seen_t := {}
	var seen_w := {}
	_brute_rec(lv, 0, owner, place, refd, refd_none, seen_t, seen_w)
	return {"tilings": seen_t.size(), "wins": seen_w.size()}


func _brute_rec(lv, r: int, owner: PackedInt32Array, place: Array, refd: Dictionary, refd_none: Dictionary, seen_t: Dictionary, seen_w: Dictionary) -> void:
	if r == lv.rooms.size():
		var ev := Conditions.evaluate(lv, place)
		if not ev["full"]:
			return
		seen_t[_key(lv, place, refd_none)] = true
		if ev["win"]:
			seen_w[_key(lv, place, refd)] = true
		return
	var room: Dictionary = lv.rooms[r]
	var rots := [0] if room["w"] == room["h"] else [0, 1]
	for rot in rots:
		for y in lv.h:
			for x in lv.w:
				var p := {"x": x, "y": y, "rot": rot}
				var rect: Rect2i = lv.room_rect(r, p)
				if rect.end.x > lv.w or rect.end.y > lv.h:
					continue
				var ok := true
				for yy in range(rect.position.y, rect.end.y):
					for xx in range(rect.position.x, rect.end.x):
						var i: int = yy * lv.w + xx
						if owner[i] != -1 or lv.cells[i] != PlanLevel.FREE:
							ok = false
				if not ok:
					continue
				for yy in range(rect.position.y, rect.end.y):
					for xx in range(rect.position.x, rect.end.x):
						owner[yy * lv.w + xx] = r
				place[r] = p
				_brute_rec(lv, r + 1, owner, place, refd, refd_none, seen_t, seen_w)
				place[r] = null
				for yy in range(rect.position.y, rect.end.y):
					for xx in range(rect.position.x, rect.end.x):
						owner[yy * lv.w + xx] = -1


func _key(lv, place: Array, refd: Dictionary) -> String:
	var groups := {}
	for r in place.size():
		var g := LayoutSolver.group_key(lv, r, refd)
		if not groups.has(g):
			groups[g] = []
		var p: Dictionary = place[r]
		groups[g].append("%d,%d,%d" % [p["x"], p["y"], p["rot"]])
	var keys := groups.keys()
	keys.sort()
	var parts := []
	for g in keys:
		var arr: Array = groups[g]
		arr.sort()
		parts.append(g + ":" + ",".join(arr))
	return ";".join(parts)


## Общая стена — да; касание углом или зазор — нет.
func test_touch() -> bool:
	var a := Rect2i(0, 0, 2, 2)
	check(LayoutSolver._touch(a, Rect2i(2, 0, 1, 1)), "справа, общая стена")
	check(LayoutSolver._touch(a, Rect2i(1, 2, 3, 1)), "снизу, частичная стена")
	check(LayoutSolver._touch(Rect2i(2, 1, 1, 1), a), "слева (порядок аргументов)")
	check(not LayoutSolver._touch(a, Rect2i(2, 2, 1, 1)), "угол к углу")
	check(not LayoutSolver._touch(a, Rect2i(2, 3, 1, 1)), "справа, но ниже")
	check(not LayoutSolver._touch(a, Rect2i(3, 0, 1, 2)), "зазор в клетку")
	return ok()


## Стояк — сосед по стене, не по диагонали.
func test_touches_riser() -> bool:
	var lv = PlanLevel.from_dict({
		"plan": ["...", ".R.", "..."], "entrance": {"x": 0, "y": 0, "side": "W"}, "windows": [],
		"rooms": [{"type": "storage", "w": 8, "h": 1}],
	})
	var s = LayoutSolver.new()
	s.solve(lv)
	check(s._touches_riser(Rect2i(0, 1, 1, 1)), "слева от стояка")
	check(s._touches_riser(Rect2i(0, 2, 3, 1)), "под стояком")
	check(not s._touches_riser(Rect2i(0, 0, 1, 1)), "по диагонали")
	check(not s._touches_riser(Rect2i(2, 2, 1, 1)), "по диагонали снизу справа")
	return ok()
