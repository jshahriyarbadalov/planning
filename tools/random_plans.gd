## Случайные планы для тестов и замеров (не генератор уровней игры — он в P-04).
## План — прямоугольник, разрезанный на комнаты (решение известно); вход, окна,
## солнце и условия — случайные. Всё детерминировано от seed.
extends RefCounted

const Dir = preload("res://addons/master_core/grid/dir.gd")
const SeededRng = preload("res://addons/master_core/rng/seeded_rng.gd")
const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")

const COND_TYPES := ["window", "entrance", "riser", "adjacent", "not_adjacent", "sun", "far", "avoid", "wet"]


## w×h квартира, n_rooms комнат, n_conds условий.
## riser — добавить сверху ряд снаружи со стояком над квартирой.
## true_only — брать только условия, верные для известного решения.
## min_side — минимальная сторона комнаты при разрезе (1 — бывают узкие 1×k).
static func make(seed_value: int, w: int, h: int, n_rooms: int, n_conds: int, riser: bool, true_only: bool, min_side: int = 1):
	var rng = SeededRng.new(seed_value)
	var rects := _split(rng, w, h, n_rooms, min_side)
	var top := 1 if riser else 0
	var rows := []
	if riser:
		var rx: int = rng.rand_int(0, w - 1)
		var row := ""
		for x in w:
			row += "R" if x == rx else "-"
		rows.append(row)
	for y in h:
		rows.append(".".repeat(w))
	var d := {"plan": rows, "rooms": [], "solution": [], "conditions": [], "seed": seed_value}
	var types := PlanLevel.ROOM_TYPES
	for k in rects.size():
		var rc: Rect2i = rects[k]
		var t: String = types[rng.rand_int(0, types.size() - 1)]
		# иногда повторяем тип и размер предыдущей комнаты — проверка одинаковых комнат
		var rot := 0
		var rw := rc.size.x
		var rh := rc.size.y
		if rng.chance(0.5) and rw != rh:
			rot = 1
			var tt := rw
			rw = rh
			rh = tt
		d["rooms"].append({"type": t, "w": rw, "h": rh})
		d["solution"].append({"x": rc.position.x, "y": rc.position.y + top, "rot": rot})
	# одинаковые комнаты: копируем тип у комнат того же размера
	for a in d["rooms"].size():
		for b in range(a + 1, d["rooms"].size()):
			var ra: Dictionary = d["rooms"][a]
			var rb: Dictionary = d["rooms"][b]
			if ra["w"] * ra["h"] == rb["w"] * rb["h"] and rng.chance(0.6):
				rb["type"] = ra["type"]
	var lv = PlanLevel.from_dict(d)
	var edges := []  # [клетка, сторона] наружу
	for i in lv.w * lv.h:
		if lv.cells[i] != PlanLevel.FREE:
			continue
		for s in 4:
			if lv.faces_outside(i, s):
				edges.append([i, s])
	rng.shuffle(edges)
	lv.entrance = edges[0][0]
	lv.entrance_side = edges[0][1]
	var nwin: int = rng.rand_int(1, 3)
	for k in nwin:
		lv.windows.append({"cell": edges[1 + k][0], "side": edges[1 + k][1]})
	lv.sun = rng.rand_int(0, 3)
	var ev := Conditions.evaluate(lv, lv.solution)
	var tries := 0
	while lv.conditions.size() < n_conds and tries < 200:
		tries += 1
		var c := _random_cond(rng, lv.rooms.size())
		if c.is_empty():
			continue
		if true_only and not Conditions.check_one(lv, c, ev):
			continue
		lv.conditions.append(c)
	return lv


static func _random_cond(rng, nr: int) -> Dictionary:
	var t: String = COND_TYPES[rng.rand_int(0, COND_TYPES.size() - 1)]
	var a: int = rng.rand_int(0, nr - 1)
	var b: int = rng.rand_int(0, nr - 1)
	match t:
		"adjacent", "not_adjacent", "wet":
			if a == b:
				return {}
			return {"type": t, "a": a, "b": b}
		"far":
			return {"type": t, "room": a, "between": rng.rand_int(0, 2)}
		"avoid":
			if a == b:
				return {}
			return {"type": t, "room": a, "via": b}
	return {"type": t, "room": a}


## Гильотинный разрез прямоугольника на n частей со сторонами ≥ m.
static func _split(rng, w: int, h: int, n: int, m: int = 1) -> Array:
	var rects := [Rect2i(0, 0, w, h)]
	var guard := 0
	while rects.size() < n and guard < 1000:
		guard += 1
		var k: int = rng.rand_int(0, rects.size() - 1)
		var r: Rect2i = rects[k]
		var vertical: bool = rng.chance(0.5)
		if r.size.x < 2 * m and r.size.y < 2 * m:
			continue
		if r.size.x < 2 * m:
			vertical = false
		elif r.size.y < 2 * m:
			vertical = true
		if vertical:
			var cut: int = rng.rand_int(m, r.size.x - m)
			rects[k] = Rect2i(r.position.x, r.position.y, cut, r.size.y)
			rects.append(Rect2i(r.position.x + cut, r.position.y, r.size.x - cut, r.size.y))
		else:
			var cut: int = rng.rand_int(m, r.size.y - m)
			rects[k] = Rect2i(r.position.x, r.position.y, r.size.x, cut)
			rects.append(Rect2i(r.position.x, r.position.y + cut, r.size.x, r.size.y - cut))
	return rects
