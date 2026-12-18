## Модель дома для 3D-показа (docs/TASKS.md, P-08) — чистая логика, без узлов.
## Из уровня и раскладки: полы комнат, стены по краям клеток, окна, дверные проёмы
## между соседними комнатами (один на пару — посередине общей стены), входная
## дверь, стояк и колонны. Координаты — в клетках, край клетки задаётся отрезком
## {"a": Vector2, "b": Vector2}. Каждый край на границе комнаты попадает ровно в
## одну группу: wall, window, door или entrance.
extends RefCounted

const Dir = preload("res://addons/master_core/grid/dir.gd")
const Grid = preload("res://addons/master_core/grid/grid.gd")
const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")


## Возвращает {"floors", "walls", "windows", "doors", "entrance", "posts", "pairs"}.
##   floors  — [{"room", "type", "rect": Rect2i}]
##   walls / windows / doors — [{"a", "b", "inner": bool}] (inner — между комнатами)
##   entrance — [{"a", "b"}]; posts — [{"cell": Vector2i, "kind": "riser" | "column"}]
##   pairs   — число пар соседних комнат (= число дверей между комнатами)
static func build(lv, layout: Array) -> Dictionary:
	var ev := Conditions.evaluate(lv, layout)
	var owner: PackedInt32Array = ev["owner"]
	var w: int = lv.w
	var h: int = lv.h
	var floors := []
	for r in layout.size():
		if layout[r] != null:
			floors.append({"room": r, "type": String(lv.rooms[r]["type"]), "rect": Rect2i(lv.room_rect(r, layout[r]))})
	var posts := []
	for i in w * h:
		if lv.cells[i] == PlanLevel.RISER:
			posts.append({"cell": Vector2i(i % w, i / w), "kind": "riser"})
		elif lv.cells[i] == PlanLevel.COLUMN:
			posts.append({"cell": Vector2i(i % w, i / w), "kind": "column"})
	# края между двумя разными комнатами: собрать по парам, дверь — в середине
	var shared := {}  # "a|b" → [края]
	var walls := []
	var windows := []
	var entrance := []
	var win_edges := {}
	for wd in lv.windows:
		win_edges[_key(wd["cell"], wd["side"])] = true
	for i in w * h:
		var a := owner[i]
		if a < 0:
			continue
		for d in 4:
			var j := Grid.neighbor(w, h, i, d)
			var b := owner[j] if j >= 0 else -1
			var seg := _edge(i % w, i / w, d)
			if b >= 0:
				if b == a or b < a:
					continue  # своя клетка или пара уже учтена с другой стороны
				var k := "%d|%d" % [a, b]
				if not shared.has(k):
					shared[k] = []
				shared[k].append(seg)
			elif i == lv.entrance and d == lv.entrance_side:
				entrance.append(seg)
			elif win_edges.has(_key(i, d)):
				windows.append(seg)
			else:
				seg["inner"] = false
				walls.append(seg)
	var doors := []
	var keys := shared.keys()
	keys.sort()
	for k in keys:
		var segs: Array = shared[k]
		segs.sort_custom(func(p, q): return p["a"] < q["a"])
		var mid := segs.size() / 2
		for n in segs.size():
			var s: Dictionary = segs[n]
			s["inner"] = true
			if n == mid:
				doors.append(s)
			else:
				walls.append(s)
	return {
		"floors": floors, "walls": walls, "windows": windows, "doors": doors,
		"entrance": entrance, "posts": posts, "pairs": keys.size(),
	}


## Порядок волны мебели: комнаты по расстоянию центра от входа (как в 2D).
static func wave_order(lv, layout: Array) -> Array:
	var ent := Vector2(lv.entrance % lv.w, lv.entrance / lv.w)
	var rooms := range(layout.size()).filter(func(k): return layout[k] != null)
	rooms.sort_custom(func(a, b): return _center(lv, layout, a).distance_to(ent) < _center(lv, layout, b).distance_to(ent))
	return rooms


static func _center(lv, layout: Array, r: int) -> Vector2:
	return Rect2(lv.room_rect(r, layout[r])).get_center()


static func _key(i: int, d: int) -> String:
	return "%d:%d" % [i, d]


## Край клетки (x, y) со стороны d — отрезок в координатах клеток.
static func _edge(x: int, y: int, d: int) -> Dictionary:
	match d:
		Dir.N:
			return {"a": Vector2(x, y), "b": Vector2(x + 1, y)}
		Dir.S:
			return {"a": Vector2(x, y + 1), "b": Vector2(x + 1, y + 1)}
		Dir.W:
			return {"a": Vector2(x, y), "b": Vector2(x, y + 1)}
	return {"a": Vector2(x + 1, y), "b": Vector2(x + 1, y + 1)}
