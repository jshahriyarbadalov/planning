## Точный решатель «Планировки»: перебирает все раскладки комнат без пустот
## (точное покрытие) и считает те, что выполняют условия клиента.
## docs/GAME_DESIGN.md, раздел 3.
##
## Перебор: берём первую пустую клетку в порядке чтения — она обязана быть левым
## верхним углом той комнаты, что её накроет. Пробуем каждую оставшуюся комнату в
## каждой ориентации (квадрат — одна ориентация).
##
## Одинаковые комнаты: комнаты с одним типом и размером, на которые не ссылается
## ни одно условие, взаимозаменяемы — перестановка таких комнат НЕ считается новой
## раскладкой. Комната, упомянутая в условии, всегда отдельная.
##
## Отсечения (use_conditions = true):
##   - окно, солнце, вход, стояк — сразу при постановке комнаты;
##   - чужая комната на клетке входа, когда вход обещан другой комнате;
##   - соседство / не соседство / мокрые зоны — когда обе комнаты стоят;
##   - дальность и «не через» — в конце, полной проверкой Conditions.evaluate.
## Без условий (use_conditions = false) считаются все раскладки без пустот.
extends RefCounted

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")

# --- настройки ---
var use_conditions := true
var node_limit := 2000000    ## предел узлов перебора
var time_limit_ms := 0       ## предел времени, 0 — без предела
var max_solutions := 1000000 ## остановиться после стольких решений
var store_solutions := 4     ## сколько решений сохранить

# --- результат ---
var solutions := 0
var nodes := 0
var pruned := 0
var aborted := false         ## упёрлись в предел узлов или времени — счёт неполный
var stopped := false         ## остановились на max_solutions
var stored: Array = []       ## раскладки (массив по комнатам {"x","y","rot"})
var time_ms := 0

# --- состояние ---
var lv
var _w := 0
var _h := 0
var _n := 0
var _owner := PackedInt32Array()  ## -1 — пустая клетка квартиры, -2 — не занимается
var _groups: Array = []           ## {"rooms": PackedInt32Array, "left": int, "orients": Array}
var _place: Array = []
var _local: Array = []            ## по комнате: локальные условия
var _pairs: Array = []            ## по комнате: [другая комната, условие]
var _ent_room := -1               ## комната, которой обещан вход, или -1
var _t0 := 0


func solve(level) -> Dictionary:
	lv = level
	_w = lv.w
	_h = lv.h
	_n = _w * _h
	solutions = 0
	nodes = 0
	pruned = 0
	aborted = false
	stopped = false
	stored = []
	_t0 = Time.get_ticks_msec()
	_owner.resize(_n)
	for i in _n:
		_owner[i] = -1 if lv.cells[i] == PlanLevel.FREE else -2
	var nr: int = lv.rooms.size()
	_place = []
	_place.resize(nr)
	_build_groups()
	_build_conditions()
	if lv.room_area_sum() == lv.free_count():
		_dfs(0)
	time_ms = Time.get_ticks_msec() - _t0
	return result()


func result() -> Dictionary:
	return {
		"solutions": solutions, "nodes": nodes, "pruned": pruned,
		"aborted": aborted, "stopped": stopped, "time_ms": time_ms, "stored": stored,
	}


## Ключ группы комнаты: одинаковые неупомянутые комнаты делят ключ.
static func group_key(level, r: int, referenced: Dictionary) -> String:
	if referenced.has(r):
		return "#%d" % r
	var room: Dictionary = level.rooms[r]
	return "%s|%d|%d" % [room["type"], room["w"], room["h"]]


static func referenced_rooms(level) -> Dictionary:
	var out := {}
	for c in level.conditions:
		for k in ["room", "a", "b", "via"]:
			if c.has(k):
				out[int(c[k])] = true
	return out


func _build_groups() -> void:
	var refd := referenced_rooms(lv) if use_conditions else {}
	var by_key := {}
	_groups = []
	for r in lv.rooms.size():
		var key := group_key(lv, r, refd)
		if not by_key.has(key):
			var room: Dictionary = lv.rooms[r]
			var rw: int = room["w"]
			var rh: int = room["h"]
			var orients := [[rw, rh, 0]]
			if rw != rh:
				orients.append([rh, rw, 1])
			by_key[key] = {"rooms": PackedInt32Array(), "left": 0, "orients": orients, "area": rw * rh}
			_groups.append(by_key[key])
		var g: Dictionary = by_key[key]
		g["rooms"].append(r)
		g["left"] += 1
	# крупные комнаты раньше — раньше упираемся в тупик
	_groups.sort_custom(func(a, b): return a["area"] > b["area"])


func _build_conditions() -> void:
	var nr: int = lv.rooms.size()
	_local = []
	_pairs = []
	for r in nr:
		_local.append([])
		_pairs.append([])
	_ent_room = -1
	if not use_conditions:
		return
	for c in lv.conditions:
		match String(c["type"]):
			"window", "sun", "riser":
				_local[int(c["room"])].append(c)
			"entrance":
				_local[int(c["room"])].append(c)
				_ent_room = int(c["room"])
			"adjacent", "not_adjacent", "wet":
				var a := int(c["a"])
				var b := int(c["b"])
				_pairs[a].append([b, c])
				_pairs[b].append([a, c])
				if String(c["type"]) == "wet":
					_local[a].append({"type": "riser", "room": a})
					_local[b].append({"type": "riser", "room": b})


func _dfs(start: int) -> void:
	var c := start
	while c < _n and _owner[c] != -1:
		c += 1
	if c >= _n:
		_leaf()
		return
	var cx := c % _w
	var cy := c / _w
	for g in _groups:
		var left: int = g["left"]
		if left == 0:
			continue
		var r: int = g["rooms"][g["rooms"].size() - left]
		for o in g["orients"]:
			nodes += 1
			if nodes > node_limit or (time_limit_ms > 0 and (nodes & 1023) == 0 and Time.get_ticks_msec() - _t0 > time_limit_ms):
				aborted = true
				return
			var rw: int = o[0]
			var rh: int = o[1]
			if not _fits(cx, cy, rw, rh):
				continue
			var rect := Rect2i(cx, cy, rw, rh)
			if use_conditions and not _local_ok(r, rect):
				pruned += 1
				continue
			_stamp(rect, r)
			_place[r] = {"x": cx, "y": cy, "rot": o[2]}
			g["left"] = left - 1
			if not use_conditions or _pairs_ok(r):
				_dfs(c + rw)
			else:
				pruned += 1
			g["left"] = left
			_place[r] = null
			_stamp(rect, -1)
			if aborted or stopped:
				return


func _leaf() -> void:
	for g in _groups:
		if g["left"] != 0:
			return
	if use_conditions:
		var ev := Conditions.evaluate(lv, _place)
		if not ev["win"]:
			pruned += 1
			return
	solutions += 1
	if stored.size() < store_solutions:
		stored.append(_place.duplicate(true))
	if solutions >= max_solutions:
		stopped = true


func _fits(x0: int, y0: int, rw: int, rh: int) -> bool:
	if x0 + rw > _w or y0 + rh > _h:
		return false
	for y in range(y0, y0 + rh):
		var row := y * _w
		for x in range(x0, x0 + rw):
			if _owner[row + x] != -1:
				return false
	return true


func _stamp(rect: Rect2i, v: int) -> void:
	for y in range(rect.position.y, rect.end.y):
		var row := y * _w
		for x in range(rect.position.x, rect.end.x):
			_owner[row + x] = v


func _contains(rect: Rect2i, cell: int) -> bool:
	return rect.has_point(Vector2i(cell % _w, cell / _w))


func _local_ok(r: int, rect: Rect2i) -> bool:
	if _ent_room >= 0 and _ent_room != r and _contains(rect, lv.entrance):
		return false
	for c in _local[r]:
		match String(c["type"]):
			"window":
				if not _has_window(rect, -1):
					return false
			"sun":
				if lv.sun < 0 or not _has_window(rect, lv.sun):
					return false
			"entrance":
				if not _contains(rect, lv.entrance):
					return false
			"riser":
				if not _touches_riser(rect):
					return false
	return true


func _has_window(rect: Rect2i, side: int) -> bool:
	for wd in lv.windows:
		if (side < 0 or int(wd["side"]) == side) and _contains(rect, wd["cell"]):
			return true
	return false


func _touches_riser(rect: Rect2i) -> bool:
	var grown := rect.grow(1)
	for i in _n:
		if lv.cells[i] != PlanLevel.RISER:
			continue
		var p := Vector2i(i % _w, i / _w)
		if not grown.has_point(p):
			continue
		# угол расширенного прямоугольника — не сосед по стене
		var in_x := p.x >= rect.position.x and p.x < rect.end.x
		var in_y := p.y >= rect.position.y and p.y < rect.end.y
		if in_x or in_y:
			return true
	return false


func _pairs_ok(r: int) -> bool:
	for pc in _pairs[r]:
		var other: int = pc[0]
		if _place[other] == null:
			continue
		var touch := _touch(lv.room_rect(r, _place[r]), lv.room_rect(other, _place[other]))
		var want := String(pc[1]["type"]) != "not_adjacent"
		if touch != want:
			return false
	return true


## Общая стена хотя бы в одну клетку.
static func _touch(a: Rect2i, b: Rect2i) -> bool:
	if a.end.x == b.position.x or b.end.x == a.position.x:
		return mini(a.end.y, b.end.y) > maxi(a.position.y, b.position.y)
	if a.end.y == b.position.y or b.end.y == a.position.y:
		return mini(a.end.x, b.end.x) > maxi(a.position.x, b.position.x)
	return false
