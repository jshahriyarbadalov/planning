## Оценщик раскладки: заполнен ли план и какие условия клиента выполнены.
## docs/GAME_DESIGN.md, разделы 1–2.
##
## Условия (комнаты — индексы в lv.rooms):
##   {"type": "window",       "room": i}            — у комнаты есть окно;
##   {"type": "entrance",     "room": i}            — вход в квартиру в этой комнате;
##   {"type": "riser",        "room": i}            — комната граничит со стояком;
##   {"type": "adjacent",     "a": i, "b": j}       — у комнат общая стена;
##   {"type": "not_adjacent", "a": i, "b": j}       — общей стены нет;
##   {"type": "sun",          "room": i}            — окно комнаты на солнечной стороне;
##   {"type": "far",          "room": i, "between": n} — от комнаты со входом до этой
##                                                       минимум n комнат между ними;
##   {"type": "avoid",        "room": i, "via": x}  — от входа до комнаты можно дойти,
##                                                    не заходя в комнату x;
##   {"type": "wet",          "a": i, "b": j}       — «мокрые зоны вместе»: обе комнаты
##                                                    у стояка и с общей стеной.
## Необязательное поле "client": 0 или 1 — чьё это желание (боссы «два клиента»);
## на проверку не влияет.
## Двери не рисуются: соседние комнаты (общая стена ≥ 1 клетки) связаны.
## Условие с комнатой из лотка не выполнено.
extends RefCounted

const Dir = preload("res://addons/master_core/grid/dir.gd")
const Grid = preload("res://addons/master_core/grid/grid.gd")
const PlanLevel = preload("res://game/logic/plan_level.gd")

const ROOM_KEYS := {
	"window": ["room"], "entrance": ["room"], "riser": ["room"], "sun": ["room"],
	"adjacent": ["a", "b"], "not_adjacent": ["a", "b"],
	"far": ["room"], "avoid": ["room", "via"], "wet": ["a", "b"],
}


## Проверка формата условия. Пустая строка — условие корректно.
static func check_format(lv, c: Dictionary) -> String:
	var t := String(c.get("type", ""))
	if not ROOM_KEYS.has(t):
		return "неизвестный тип условия «%s»" % t
	for k in ROOM_KEYS[t]:
		if not c.has(k):
			return "%s: нет поля %s" % [t, k]
		var r := int(c[k])
		if r < 0 or r >= lv.rooms.size():
			return "%s: нет комнаты %d" % [t, r]
	if t == "far" and int(c.get("between", -1)) < 0:
		return "far: нужно поле between ≥ 0"
	if (t == "adjacent" or t == "not_adjacent" or t == "wet") and int(c["a"]) == int(c["b"]):
		return "%s: комната сама с собой" % t
	return ""


## Оценить раскладку layout (массив по комнатам: {"x","y","rot"} или null).
## Возвращает:
##   full        — все комнаты на плане, без наложений и выхода за план, пустот нет;
##   empty       — свободных клеток квартиры;
##   overlap     — клеток, занятых двумя комнатами и более;
##   bad_place   — комнаты, вылезающие за план или на колонну/стояк (не учитываются);
##   placed      — PackedByteArray: 1, если комната учтена на плане;
##   owner       — комната на каждой клетке (-1 — никто);
##   adj         — PackedByteArray nr×nr: adj[a * nr + b] == 1 — общая стена;
##   entrance_room — комната со входом или -1;
##   conds       — Array[bool] по lv.conditions;
##   win         — full и все условия выполнены.
static func evaluate(lv, layout: Array) -> Dictionary:
	var n: int = lv.w * lv.h
	var nr: int = lv.rooms.size()
	var owner := PackedInt32Array()
	owner.resize(n)
	owner.fill(-1)
	var placed := PackedByteArray()
	placed.resize(nr)
	var bad_place := []
	var overlap := 0
	for r in nr:
		var p = layout[r] if r < layout.size() else null
		if p == null:
			continue
		var rect: Rect2i = lv.room_rect(r, p)
		if not _fits(lv, rect):
			bad_place.append(r)
			continue
		placed[r] = 1
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var i: int = y * lv.w + x
				if owner[i] >= 0:
					overlap += 1
				else:
					owner[i] = r
	var empty := 0
	for i in n:
		if lv.cells[i] == PlanLevel.FREE and owner[i] < 0:
			empty += 1
	var all_placed := true
	for r in nr:
		if placed[r] == 0:
			all_placed = false
	var full := all_placed and overlap == 0 and empty == 0

	var adj := PackedByteArray()
	adj.resize(nr * nr)
	for i in n:
		var a := owner[i]
		if a < 0:
			continue
		for d in [Dir.E, Dir.S]:
			var j := Grid.neighbor(lv.w, lv.h, i, d)
			if j < 0:
				continue
			var b := owner[j]
			if b >= 0 and b != a:
				adj[a * nr + b] = 1
				adj[b * nr + a] = 1
	var ent: int = owner[lv.entrance] if lv.entrance >= 0 else -1

	var conds: Array[bool] = []
	var all_ok := true
	for c in lv.conditions:
		var ok := _check(lv, c, owner, placed, adj, ent)
		conds.append(ok)
		all_ok = all_ok and ok
	return {
		"full": full, "empty": empty, "overlap": overlap, "bad_place": bad_place,
		"placed": placed, "owner": owner, "adj": adj, "entrance_room": ent,
		"conds": conds, "win": full and all_ok,
	}


## Проверить одно условие на уже оценённой раскладке (для тестов и подсказок).
static func check_one(lv, c: Dictionary, ev: Dictionary) -> bool:
	return _check(lv, c, ev["owner"], ev["placed"], ev["adj"], ev["entrance_room"])


static func _fits(lv, rect: Rect2i) -> bool:
	if rect.position.x < 0 or rect.position.y < 0 or rect.end.x > lv.w or rect.end.y > lv.h:
		return false
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if lv.cells[y * lv.w + x] != PlanLevel.FREE:
				return false
	return true


static func _check(lv, c: Dictionary, owner: PackedInt32Array, placed: PackedByteArray, adj: PackedByteArray, ent: int) -> bool:
	var t := String(c.get("type", ""))
	match t:
		"window":
			var r := int(c["room"])
			for wd in lv.windows:
				if owner[wd["cell"]] == r:
					return true
			return false
		"sun":
			var r := int(c["room"])
			if lv.sun < 0:
				return false
			for wd in lv.windows:
				if int(wd["side"]) == lv.sun and owner[wd["cell"]] == r:
					return true
			return false
		"entrance":
			return ent >= 0 and ent == int(c["room"])
		"riser":
			return _touches_riser(lv, owner, int(c["room"]))
		"wet":
			var a := int(c["a"])
			var b := int(c["b"])
			if placed[a] == 0 or placed[b] == 0:
				return false
			return adj[a * placed.size() + b] == 1 and _touches_riser(lv, owner, a) and _touches_riser(lv, owner, b)
		"adjacent", "not_adjacent":
			var a := int(c["a"])
			var b := int(c["b"])
			if placed[a] == 0 or placed[b] == 0:
				return false
			var touch := adj[a * placed.size() + b] == 1
			return touch if t == "adjacent" else not touch
		"far":
			var r := int(c["room"])
			if placed[r] == 0 or ent < 0:
				return false
			var dist := _bfs(adj, ent, -1)
			return dist[r] >= 0 and dist[r] - 1 >= int(c["between"])
		"avoid":
			var r := int(c["room"])
			var x := int(c["via"])
			if placed[r] == 0 or ent < 0 or x == ent or x == r:
				return false
			var dist := _bfs(adj, ent, x)
			return dist[r] >= 0
	return false


static func _touches_riser(lv, owner: PackedInt32Array, r: int) -> bool:
	for i in lv.cells.size():
		if lv.cells[i] != PlanLevel.RISER:
			continue
		for d in 4:
			var j := Grid.neighbor(lv.w, lv.h, i, d)
			if j >= 0 and owner[j] == r:
				return true
	return false


## Расстояния в переходах по графу комнат от start; комната banned не посещается.
static func _bfs(adj: PackedByteArray, start: int, banned: int) -> PackedInt32Array:
	var nr := int(sqrt(float(adj.size())) + 0.5)
	var dist := PackedInt32Array()
	dist.resize(nr)
	dist.fill(-1)
	dist[start] = 0
	var queue := [start]
	var head := 0
	while head < queue.size():
		var a: int = queue[head]
		head += 1
		for b in nr:
			if adj[a * nr + b] == 1 and dist[b] < 0 and b != banned:
				dist[b] = dist[a] + 1
				queue.append(b)
	return dist
