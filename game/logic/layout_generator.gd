## Генератор уровней «Планировки»: построить → перебрать → подобрать условия →
## отфильтровать → оценить. docs/GAME_DESIGN.md, раздел 3. Детерминирован от seed.
##
## 1. Контур (прямоугольник или Г), стояк — клетка внутри квартиры.
## 2. Задуманная планировка: гильотинный разрез на прямоугольники; кусок со стояком
##    дорезается вокруг стояка.
## 3. Вход, типы комнат, окна, солнечная сторона. Комнаты различимы: нет двух с
##    одним типом и размером (иначе перестановка одинаковых путает подсчёт).
## 4. Все раскладки без условий перебираются ОДИН раз (docs/reports/solver_bench.md).
## 5. Условия-кандидаты — все, что верны для задуманной планировки. Жадно берём то,
##    что оставляет меньше всего раскладок, пока их не станет ≤ k_max.
## 6. Лишние условия (без них число решений не меняется) убираются.
## 7. Отбраковка: жадный бот выигрывает; условий меньше conds_min; раскладок слишком много.
extends RefCounted

const Dir = preload("res://addons/master_core/grid/dir.gd")
const Grid = preload("res://addons/master_core/grid/grid.gd")
const SeededRng = preload("res://addons/master_core/rng/seeded_rng.gd")
const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")
const GreedyBot = preload("res://game/logic/greedy_bot.gd")
const Difficulty = preload("res://game/logic/difficulty.gd")

const DEFAULTS := {
	"w": 6, "h": 6,
	"rooms_min": 5, "rooms_max": 6,
	"shape": "rect",          ## "rect" или "L"
	"k_max": 2,               ## решений после условий не больше
	"conds_min": 2,
	"conds_max": 5,
	"tilings_limit": 60000,   ## больше раскладок — уровень отбрасывается
	"time_limit_ms": 30000,   ## предел перебора раскладок
	"attempts": 80,
	"greedy_filter": true,    ## отбрасывать уровни, которые выигрывает жадный бот
	"two_clients": false,     ## босс: условия делятся между двумя клиентами
	"allowed_types": [],      ## типы условий, которые можно брать; пусто — все
	"require_type": "",       ## этот тип обязан попасть в уровень (первое появление в кампании)
}
const WINDOW_TYPES := ["living", "bedroom", "kids", "office", "kitchen"]
const PAIR_TYPES := ["kitchen", "bathroom", "living", "bedroom", "kids", "office", "hall"]

var params := {}
var stats := {"attempts": 0, "rejected": {}}


func _init(p: Dictionary = {}) -> void:
	params = DEFAULTS.duplicate()
	for k in p:
		params[k] = p[k]


func generate(seed_value: int):
	var rng = SeededRng.new(seed_value)
	for a in int(params["attempts"]):
		stats["attempts"] += 1
		var t0 := Time.get_ticks_msec()
		var lv = _try(rng)
		if lv != null:
			lv.seed_value = seed_value
			lv.meta["gen_ms"] = Time.get_ticks_msec() - t0
			lv.meta["attempts"] = a + 1
			return lv
	return null


func _reject(reason: String):
	stats["rejected"][reason] = int(stats["rejected"].get(reason, 0)) + 1
	return null


func _try(rng):
	var w: int = params["w"]
	var h: int = params["h"]
	# --- 1. контур и стояк ---
	var cells := PackedByteArray()
	cells.resize(w * h)
	var rects := [Rect2i(0, 0, w, h)]
	if params["shape"] == "L":
		var cw: int = rng.rand_int(2, w / 2)
		var ch: int = rng.rand_int(2, h / 2)
		var right: bool = rng.chance(0.5)
		var cx0 := w - cw if right else 0
		for y in ch:
			for x in range(cx0, cx0 + cw):
				cells[y * w + x] = PlanLevel.OUT
		if right:
			rects = [Rect2i(0, 0, w - cw, ch), Rect2i(0, ch, w, h - ch)]
		else:
			rects = [Rect2i(cw, 0, w - cw, ch), Rect2i(0, ch, w, h - ch)]
	var free := []
	for i in w * h:
		if cells[i] == PlanLevel.FREE:
			var x := i % w
			var y := i / w
			if x > 0 and y > 0 and x < w - 1 and y < h - 1:
				free.append(i)
	var riser: int = free[rng.rand_int(0, free.size() - 1)]
	cells[riser] = PlanLevel.RISER
	# --- 2. разрез ---
	rects = _isolate(rects, Vector2i(riser % w, riser / w))
	var n_rooms: int = rng.rand_int(params["rooms_min"], params["rooms_max"])
	var guard := 0
	while rects.size() < n_rooms and guard < 200:
		guard += 1
		var k := _pick_weighted(rng, rects)
		var r: Rect2i = rects[k]
		var can_v := r.size.x >= 2 and r.size.x * r.size.y >= 4
		var can_h := r.size.y >= 2 and r.size.x * r.size.y >= 4
		if not can_v and not can_h:
			continue
		var vertical: bool = can_v and (not can_h or rng.chance(float(r.size.x) / float(r.size.x + r.size.y)))
		var span := r.size.x if vertical else r.size.y
		var cut: int = rng.rand_int(1, span - 1)
		if vertical:
			rects[k] = Rect2i(r.position, Vector2i(cut, r.size.y))
			rects.append(Rect2i(r.position.x + cut, r.position.y, r.size.x - cut, r.size.y))
		else:
			rects[k] = Rect2i(r.position, Vector2i(r.size.x, cut))
			rects.append(Rect2i(r.position.x, r.position.y + cut, r.size.x, r.size.y - cut))
	if rects.size() < int(params["rooms_min"]) or rects.size() > int(params["rooms_max"]):
		return _reject("число комнат")
	for r in rects:
		if r.size.x * r.size.y < 2:
			return _reject("комната 1×1")
	# --- 3. уровень: вход, типы, окна ---
	var lv = PlanLevel.new()
	lv.w = w
	lv.h = h
	lv.cells = cells
	var owner := PackedInt32Array()
	owner.resize(w * h)
	owner.fill(-1)
	for k in rects.size():
		var r: Rect2i = rects[k]
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				owner[y * w + x] = k
	var edges := []
	for i in w * h:
		if cells[i] != PlanLevel.FREE:
			continue
		for d in 4:
			if lv.faces_outside(i, d):
				edges.append([i, d])
	rng.shuffle(edges)
	var ent_edge = null
	for e in edges:
		var r: Rect2i = rects[owner[e[0]]]
		if r.size.x * r.size.y <= 6:
			ent_edge = e
			break
	if ent_edge == null:
		return _reject("нет места для прихожей")
	lv.entrance = ent_edge[0]
	lv.entrance_side = ent_edge[1]
	var types := _assign_types(rng, lv, rects, owner, riser)
	if types.is_empty():
		return _reject("типы комнат")
	var used_sides := {}
	for k in rects.size():
		if not WINDOW_TYPES.has(types[k]):
			continue
		if types[k] != "kitchen" and types[k] != "living" and rng.chance(0.2):
			continue
		var opts := []
		for e in edges:
			if owner[e[0]] == k and not (e[0] == lv.entrance and e[1] == lv.entrance_side):
				opts.append(e)
		if opts.is_empty():
			continue
		var e = opts[rng.rand_int(0, opts.size() - 1)]
		lv.windows.append({"cell": e[0], "side": e[1]})
		used_sides[e[1]] = true
	if lv.windows.is_empty():
		return _reject("нет окон")
	var sides := used_sides.keys()
	sides.sort()
	lv.sun = sides[rng.rand_int(0, sides.size() - 1)]
	for k in rects.size():
		var r: Rect2i = rects[k]
		var rot := 1 if r.size.x != r.size.y and rng.chance(0.5) else 0
		var rw := r.size.y if rot == 1 else r.size.x
		var rh := r.size.x if rot == 1 else r.size.y
		lv.rooms.append({"type": types[k], "w": rw, "h": rh})
		lv.solution.append({"x": r.position.x, "y": r.position.y, "rot": rot})
	if not lv.validate().is_empty():
		return _reject("некорректный уровень")
	# --- 4. все раскладки без условий ---
	var s = LayoutSolver.new()
	s.use_conditions = false
	s.node_limit = 1 << 40
	s.time_limit_ms = params["time_limit_ms"]
	s.max_solutions = int(params["tilings_limit"]) + 1
	s.store_solutions = int(params["tilings_limit"]) + 1
	var res: Dictionary = s.solve(lv)
	if res["aborted"] or res["solutions"] > int(params["tilings_limit"]):
		return _reject("слишком много раскладок")
	var tilings: Array = res["stored"]
	# --- 5. кандидаты и жадный подбор ---
	var cands := _candidates(lv, types)
	var allowed: Array = params["allowed_types"]
	if not allowed.is_empty():
		cands = cands.filter(func(c): return allowed.has(String(c["type"])))
	lv.conditions = cands
	var sat := []  # по кандидату: PackedByteArray по раскладкам
	for c in cands.size():
		var b := PackedByteArray()
		b.resize(tilings.size())
		sat.append(b)
	for t in tilings.size():
		var ev := Conditions.evaluate(lv, tilings[t])
		for c in cands.size():
			if ev["conds"][c]:
				sat[c][t] = 1
	var alive := range(tilings.size())
	var chosen := []
	var used_types := {}
	var req: String = params["require_type"]
	if req != "":
		# сначала — сильнейшее условие нужного типа
		var best := -1
		var best_n := alive.size()
		for c in cands.size():
			if String(cands[c]["type"]) != req:
				continue
			var n := 0
			for t in alive:
				n += sat[c][t]
			if n < best_n:
				best_n = n
				best = c
		if best < 0:
			return _reject("нет нужного условия")
		chosen.append(best)
		used_types[req] = true
		alive = alive.filter(func(t): return sat[best][t] == 1)
	while alive.size() > int(params["k_max"]) and chosen.size() < int(params["conds_max"]):
		var best := -1
		var best_score := 1e18
		for c in cands.size():
			if chosen.has(c):
				continue
			var n := 0
			for t in alive:
				n += sat[c][t]
			if n >= alive.size():
				continue
			# разнообразие: повтор типа условия чуть хуже; немного случайности
			var score: float = float(n) * (1.5 if used_types.has(cands[c]["type"]) else 1.0) + rng.rand_int(0, 99) * 0.001
			if score < best_score:
				best_score = score
				best = c
		if best < 0:
			break
		chosen.append(best)
		used_types[cands[best]["type"]] = true
		var nxt := []
		for t in alive:
			if sat[best][t] == 1:
				nxt.append(t)
		alive = nxt
	if alive.size() > int(params["k_max"]):
		return _reject("условия не сужают до k")
	# --- 6. лишние условия ---
	var ci := chosen.size() - 1
	while ci >= 0:
		var rest := chosen.duplicate()
		rest.remove_at(ci)
		if _count(sat, rest, tilings.size()) == alive.size():
			chosen = rest
		ci -= 1
	if chosen.size() < int(params["conds_min"]):
		return _reject("мало условий")
	if req != "" and not chosen.any(func(c): return String(cands[c]["type"]) == req):
		return _reject("нужное условие оказалось лишним")
	var final_conds := []
	for c in chosen:
		var cond: Dictionary = cands[c].duplicate()
		final_conds.append(cond)
	final_conds.sort_custom(func(a, b): return _order(a) < _order(b))
	if params["two_clients"]:
		for i in final_conds.size():
			final_conds[i]["client"] = i % 2
	lv.conditions = final_conds
	# --- 7. жадный бот ---
	if params["greedy_filter"] and GreedyBot.play(lv)["win"]:
		return _reject("жадный бот выигрывает")
	var f := Difficulty.features(lv, tilings.size(), alive.size())
	lv.meta = {"tilings": tilings.size(), "solutions": alive.size(), "features": f, "difficulty_raw": Difficulty.raw(f)}
	return lv


## Разрезать кусок со стояком так, чтобы стояк стал отдельной клеткой (и выкинуть его).
static func _isolate(rects: Array, p: Vector2i) -> Array:
	var out := []
	for r in rects:
		if not r.has_point(p):
			out.append(r)
			continue
		if p.x > r.position.x:
			out.append(Rect2i(r.position.x, r.position.y, p.x - r.position.x, r.size.y))
		if p.x < r.end.x - 1:
			out.append(Rect2i(p.x + 1, r.position.y, r.end.x - p.x - 1, r.size.y))
		if p.y > r.position.y:
			out.append(Rect2i(p.x, r.position.y, 1, p.y - r.position.y))
		if p.y < r.end.y - 1:
			out.append(Rect2i(p.x, p.y + 1, 1, r.end.y - p.y - 1))
	return out


static func _pick_weighted(rng, rects: Array) -> int:
	var total := 0
	for r in rects:
		total += r.size.x * r.size.y
	var v: int = rng.rand_int(0, total - 1)
	for k in rects.size():
		v -= rects[k].size.x * rects[k].size.y
		if v < 0:
			return k
	return rects.size() - 1


func _assign_types(rng, lv, rects: Array, owner: PackedInt32Array, riser: int) -> Array:
	var n := rects.size()
	var types := []
	types.resize(n)
	types.fill("")
	var area := func(k): return rects[k].size.x * rects[k].size.y
	var hall: int = owner[lv.entrance]
	types[hall] = "hall"
	var near := []
	for d in 4:
		var j := Grid.neighbor(lv.w, lv.h, riser, d)
		if j >= 0 and owner[j] >= 0 and not near.has(owner[j]):
			near.append(owner[j])
	rng.shuffle(near)
	near.sort_custom(func(a, b): return area.call(a) < area.call(b))
	for k in near:
		if types[k] == "" and area.call(k) <= 6:
			types[k] = "bathroom"
			break
	for k in near:
		if types[k] == "" and area.call(k) >= 3:
			types[k] = "kitchen"
			break
	var order := range(n)
	order.sort_custom(func(a, b): return area.call(a) > area.call(b))
	var big := ["living", "bedroom", "kids", "office"]
	for k in order:
		if types[k] != "":
			continue
		var r: Rect2i = rects[k]
		if area.call(k) <= 2:
			types[k] = "storage"
		elif mini(r.size.x, r.size.y) == 1 and maxi(r.size.x, r.size.y) >= 3:
			types[k] = "corridor"
		elif not big.is_empty():
			types[k] = big.pop_front()
		elif not types.has("kitchen"):
			types[k] = "kitchen"
		elif not types.has("bathroom"):
			types[k] = "bathroom"
		else:
			types[k] = "storage"
	# различимость: тип + размер не повторяются
	var seen := {}
	for k in n:
		var r: Rect2i = rects[k]
		var key := "%s|%d" % [types[k], mini(r.size.x, r.size.y) * 100 + maxi(r.size.x, r.size.y)]
		if seen.has(key):
			return []
		seen[key] = true
	return types


## Все условия, верные для задуманной планировки.
func _candidates(lv, types: Array) -> Array:
	var ev := Conditions.evaluate(lv, lv.solution)
	var out := []
	var nr: int = lv.rooms.size()
	var push := func(c):
		if Conditions.check_one(lv, c, ev):
			out.append(c)
	for r in nr:
		if types[r] == "hall":
			push.call({"type": "entrance", "room": r})
		if types[r] != "storage" and types[r] != "corridor":
			push.call({"type": "window", "room": r})
			push.call({"type": "sun", "room": r})
		if types[r] == "kitchen" or types[r] == "bathroom":
			push.call({"type": "riser", "room": r})
		if types[r] != "hall":
			for nb in [3, 2, 1]:
				var c := {"type": "far", "room": r, "between": nb}
				if Conditions.check_one(lv, c, ev):
					out.append(c)
					break
	for a in nr:
		for b in range(a + 1, nr):
			if not PAIR_TYPES.has(types[a]) or not PAIR_TYPES.has(types[b]):
				continue
			push.call({"type": "adjacent", "a": a, "b": b})
			push.call({"type": "not_adjacent", "a": a, "b": b})
	var kit := types.find("kitchen")
	var bath := types.find("bathroom")
	if kit >= 0 and bath >= 0:
		push.call({"type": "wet", "a": kit, "b": bath})
	var ent: int = ev["entrance_room"]
	for r in nr:
		if types[r] == "storage" or types[r] == "corridor" or r == ent:
			continue
		for x in nr:
			if x == r or x == ent:
				continue
			push.call({"type": "avoid", "room": r, "via": x})
	return out


static func _count(sat: Array, chosen: Array, n: int) -> int:
	var cnt := 0
	for t in n:
		var ok := true
		for c in chosen:
			if sat[c][t] == 0:
				ok = false
				break
		if ok:
			cnt += 1
	return cnt


## Порядок показа: простые условия раньше (как в таблице GAME_DESIGN, раздел 2).
static func _order(c: Dictionary) -> int:
	return ["entrance", "window", "riser", "adjacent", "not_adjacent", "sun", "far", "avoid", "wet"].find(String(c["type"]))
