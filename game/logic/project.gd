## «Свой проект» (P-13): макет квартиры, который игрок рисует сам. Без узлов.
## Поле SIZE×SIZE клеток: клетка квартиры (FREE) или снаружи (OUT). Комнаты —
## прямоугольники любого размера {"type","x","y","w","h"}, не пересекаются и лежат
## только на клетках квартиры. Окна и вход — на наружных краях клеток квартиры.
## Непокрытые клетки разрешены (план в работе). to_level() — уровень и раскладка
## для 3D (game/ui/house3d.gd), обрезанные по контуру.
extends RefCounted

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Dir = preload("res://addons/master_core/grid/dir.gd")
const Grid = preload("res://addons/master_core/grid/grid.gd")

const SIZE := 12
const FREE := 0
const OUT := 1

var cells := PackedByteArray()
var rooms: Array = []          ## {"type", "x", "y", "w", "h"}
var windows: Array = []        ## {"cell", "side"}
var entrance := {}             ## {"cell", "side"} или {}


func _init() -> void:
	cells.resize(SIZE * SIZE)
	cells.fill(OUT)


## Новый проект: прямоугольник 8×6 посередине, без комнат.
static func starter():
	var p = load("res://game/logic/project.gd").new()
	for y in range(3, 9):
		for x in range(2, 10):
			p.cells[y * SIZE + x] = FREE
	return p


func is_free(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < SIZE and y < SIZE and cells[y * SIZE + x] == FREE


## Край клетки i в сторону d смотрит наружу: клетка квартиры, сосед — нет.
func is_outer(i: int, d: int) -> bool:
	if cells[i] != FREE:
		return false
	var j := Grid.neighbor(SIZE, SIZE, i, d)
	return j < 0 or cells[j] != FREE


func free_count() -> int:
	return cells.count(FREE)


## Закрасить клетку: free — часть квартиры, иначе — снаружи. Убирает то, что стало
## невозможным: комнаты на внешних клетках, окна и вход не на наружных краях.
func paint(x: int, y: int, free: bool) -> bool:
	if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
		return false
	var v := FREE if free else OUT
	if cells[y * SIZE + x] == v:
		return false
	cells[y * SIZE + x] = v
	cleanup()
	return true


func cleanup() -> void:
	for r in range(rooms.size() - 1, -1, -1):
		if not _rect_on_plan(rect_of(r)):
			rooms.remove_at(r)
	for k in range(windows.size() - 1, -1, -1):
		if not is_outer(windows[k]["cell"], windows[k]["side"]):
			windows.remove_at(k)
	if not entrance.is_empty() and not is_outer(entrance["cell"], entrance["side"]):
		entrance = {}


func rect_of(r: int) -> Rect2i:
	var m: Dictionary = rooms[r]
	return Rect2i(int(m["x"]), int(m["y"]), int(m["w"]), int(m["h"]))


func _rect_on_plan(rc: Rect2i) -> bool:
	if rc.size.x < 1 or rc.size.y < 1:
		return false
	for y in range(rc.position.y, rc.end.y):
		for x in range(rc.position.x, rc.end.x):
			if not is_free(x, y):
				return false
	return true


## Прямоугольник можно занять: на клетках квартиры и без чужих комнат (ignore — своя).
func can_place(rc: Rect2i, ignore: int = -1) -> bool:
	if not _rect_on_plan(rc):
		return false
	for r in rooms.size():
		if r != ignore and rect_of(r).intersects(rc):
			return false
	return true


func room_at(x: int, y: int) -> int:
	for r in rooms.size():
		if rect_of(r).has_point(Vector2i(x, y)):
			return r
	return -1


func add_room(type: String, rc: Rect2i) -> int:
	if not PlanLevel.ROOM_TYPES.has(type) or not can_place(rc):
		return -1
	rooms.append({"type": type, "x": rc.position.x, "y": rc.position.y, "w": rc.size.x, "h": rc.size.y})
	return rooms.size() - 1


## Переместить или растянуть комнату r.
func set_rect(r: int, rc: Rect2i) -> bool:
	if not can_place(rc, r):
		return false
	rooms[r]["x"] = rc.position.x
	rooms[r]["y"] = rc.position.y
	rooms[r]["w"] = rc.size.x
	rooms[r]["h"] = rc.size.y
	return true


func set_type(r: int, type: String) -> void:
	if PlanLevel.ROOM_TYPES.has(type):
		rooms[r]["type"] = type


func remove_room(r: int) -> void:
	rooms.remove_at(r)


func window_index(i: int, d: int) -> int:
	for k in windows.size():
		if int(windows[k]["cell"]) == i and int(windows[k]["side"]) == d:
			return k
	return -1


## Поставить или убрать окно на наружном краю. Вход на этом краю — заменяется окном.
func toggle_window(i: int, d: int) -> bool:
	if not is_outer(i, d):
		return false
	var k := window_index(i, d)
	if k >= 0:
		windows.remove_at(k)
	else:
		if is_entrance(i, d):
			entrance = {}
		windows.append({"cell": i, "side": d})
	return true


func is_entrance(i: int, d: int) -> bool:
	return not entrance.is_empty() and int(entrance["cell"]) == i and int(entrance["side"]) == d


## Вход — один на квартиру; окно на этом краю убирается.
func set_entrance(i: int, d: int) -> bool:
	if not is_outer(i, d):
		return false
	var k := window_index(i, d)
	if k >= 0:
		windows.remove_at(k)
	entrance = {"cell": i, "side": d}
	return true


func bbox() -> Rect2i:
	var rc := Rect2i()
	var first := true
	for i in SIZE * SIZE:
		if cells[i] == FREE:
			var c := Rect2i(i % SIZE, i / SIZE, 1, 1)
			rc = c if first else rc.merge(c)
			first = false
	return rc


## Уровень и раскладка для 3D: план по контуру, комнаты как есть (rot 0).
func to_level() -> Dictionary:
	var b := bbox()
	var lv = PlanLevel.new()
	lv.w = maxi(1, b.size.x)
	lv.h = maxi(1, b.size.y)
	lv.cells.resize(lv.w * lv.h)
	for y in lv.h:
		for x in lv.w:
			lv.cells[y * lv.w + x] = PlanLevel.FREE if is_free(b.position.x + x, b.position.y + y) else PlanLevel.OUT
	var conv := func(i: int) -> int:
		return (i / SIZE - b.position.y) * lv.w + (i % SIZE - b.position.x)
	if not entrance.is_empty():
		lv.entrance = conv.call(int(entrance["cell"]))
		lv.entrance_side = int(entrance["side"])
	for wd in windows:
		lv.windows.append({"cell": conv.call(int(wd["cell"])), "side": int(wd["side"])})
	var layout := []
	for m in rooms:
		lv.rooms.append({"type": String(m["type"]), "w": int(m["w"]), "h": int(m["h"])})
		layout.append({"x": int(m["x"]) - b.position.x, "y": int(m["y"]) - b.position.y, "rot": 0})
	return {"lv": lv, "layout": layout}


func to_dict() -> Dictionary:
	var rows := []
	for y in SIZE:
		var s := ""
		for x in SIZE:
			s += "." if cells[y * SIZE + x] == FREE else "-"
		rows.append(s)
	return {"plan": rows, "rooms": rooms.duplicate(true), "windows": windows.duplicate(true), "entrance": entrance.duplicate()}


static func from_dict(d: Dictionary):
	var p = load("res://game/logic/project.gd").new()
	var rows: Array = d.get("plan", [])
	for y in mini(SIZE, rows.size()):
		var row := String(rows[y])
		for x in mini(SIZE, row.length()):
			p.cells[y * SIZE + x] = FREE if row[x] == "." else OUT
	for m in d.get("rooms", []):
		p.rooms.append({"type": String(m["type"]), "x": int(m["x"]), "y": int(m["y"]), "w": int(m["w"]), "h": int(m["h"])})
	for wd in d.get("windows", []):
		p.windows.append({"cell": int(wd["cell"]), "side": int(wd["side"])})
	var e: Dictionary = d.get("entrance", {})
	if not e.is_empty():
		p.entrance = {"cell": int(e["cell"]), "side": int(e["side"])}
	p.cleanup()
	return p
