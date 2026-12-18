## Уровень «Планировки»: план квартиры, набор комнат, условия клиента.
##
## Клетки плана (в JSON — строки, по строке на ряд):
##   '.' — клетка квартиры, её должна занять комната;
##   '-' — вне квартиры (для контуров Г и П);
##   '#' — колонна или шахта внутри квартиры, не занимается;
##   'R' — стояк (вода), не занимается; к нему тянутся мокрые комнаты.
## Вход и окна стоят на краю клетки квартиры, их сторона смотрит наружу.
## Комната — прямоугольник: тип + размер w×h в клетках.
## Раскладка — массив по комнатам: {"x","y","rot"} (левый верхний угол; rot 1 —
## повёрнута на 90°, ширина и высота меняются местами) или null (комната в лотке).
extends RefCounted

const Dir = preload("res://addons/master_core/grid/dir.gd")
const Grid = preload("res://addons/master_core/grid/grid.gd")
const JsonIo = preload("res://addons/master_core/level/json_io.gd")

const FREE := 0
const OUT := 1
const COLUMN := 2
const RISER := 3
const CHARS := ".-#R"

const ROOM_TYPES: Array[String] = [
	"hall", "corridor", "kitchen", "bathroom", "living",
	"bedroom", "kids", "office", "storage",
]

var w := 0
var h := 0
var cells := PackedByteArray()
var entrance := -1        ## клетка входа
var entrance_side := -1   ## сторона входа (Dir)
var windows: Array[Dictionary] = []  ## {"cell": int, "side": int}
var sun := -1             ## солнечная сторона (Dir) или -1
var rooms: Array[Dictionary] = []    ## {"type": String, "w": int, "h": int}
var conditions: Array = []           ## формат — game/logic/conditions.gd
var solution: Array = []             ## раскладка-решение; пусто, если не задано
var twist: Array = []                ## «клиент передумал»: желания, которые клиент добавит,
                                     ## когда выполнены все видимые (решение учитывает и их)
var seed_value := 0
var meta := {}


static func from_dict(src: Dictionary):
	var d: Dictionary = JsonIo.ints(src)
	var lv = load("res://game/logic/plan_level.gd").new()
	var rows: Array = d.get("plan", [])
	lv.h = rows.size()
	lv.w = String(rows[0]).length() if lv.h > 0 else 0
	lv.cells.resize(lv.w * lv.h)
	for y in lv.h:
		var row := String(rows[y])
		for x in lv.w:
			var c := row[x] if x < row.length() else "-"
			var k := CHARS.find(c)
			lv.cells[y * lv.w + x] = k if k >= 0 else OUT
	if d.has("entrance"):
		var e: Dictionary = d["entrance"]
		lv.entrance = int(e["y"]) * lv.w + int(e["x"])
		lv.entrance_side = Dir.NAMES.find(String(e["side"]))
	for wd in d.get("windows", []):
		lv.windows.append({"cell": int(wd["y"]) * lv.w + int(wd["x"]), "side": Dir.NAMES.find(String(wd["side"]))})
	lv.sun = Dir.NAMES.find(String(d.get("sun", "")))
	for r in d.get("rooms", []):
		lv.rooms.append({"type": String(r["type"]), "w": int(r["w"]), "h": int(r["h"])})
	lv.conditions = (d.get("conditions", []) as Array).duplicate(true)
	lv.twist = (d.get("twist", []) as Array).duplicate(true)
	for p in d.get("solution", []):
		lv.solution.append(null if p == null else {"x": int(p["x"]), "y": int(p["y"]), "rot": int(p.get("rot", 0))})
	lv.seed_value = int(d.get("seed", 0))
	lv.meta = (d.get("meta", {}) as Dictionary).duplicate(true)
	return lv


func to_dict() -> Dictionary:
	var rows := []
	for y in h:
		var row := ""
		for x in w:
			row += CHARS[cells[y * w + x]]
		rows.append(row)
	var d := {"plan": rows}
	if entrance >= 0:
		d["entrance"] = {"x": entrance % w, "y": entrance / w, "side": Dir.NAMES[entrance_side]}
	var wins := []
	for wd in windows:
		wins.append({"x": wd["cell"] % w, "y": wd["cell"] / w, "side": Dir.NAMES[wd["side"]]})
	d["windows"] = wins
	if sun >= 0:
		d["sun"] = Dir.NAMES[sun]
	var rs := []
	for r in rooms:
		rs.append({"type": r["type"], "w": r["w"], "h": r["h"]})
	d["rooms"] = rs
	d["conditions"] = conditions.duplicate(true)
	if not twist.is_empty():
		d["twist"] = twist.duplicate(true)
	if not solution.is_empty():
		var sol := []
		for p in solution:
			sol.append(null if p == null else {"x": p["x"], "y": p["y"], "rot": p["rot"]})
		d["solution"] = sol
	d["seed"] = seed_value
	if not meta.is_empty():
		d["meta"] = meta.duplicate(true)
	return d


## Прямоугольник комнаты r в положении p (с учётом поворота).
func room_rect(r: int, p: Dictionary) -> Rect2i:
	var rw: int = rooms[r]["w"]
	var rh: int = rooms[r]["h"]
	if int(p.get("rot", 0)) & 1:
		var t := rw
		rw = rh
		rh = t
	return Rect2i(int(p["x"]), int(p["y"]), rw, rh)


## Смотрит ли сторона d клетки i наружу квартиры (за край поля или в '-').
func faces_outside(i: int, d: int) -> bool:
	var n := Grid.neighbor(w, h, i, d)
	return n < 0 or cells[n] == OUT


func free_count() -> int:
	var n := 0
	for c in cells:
		if c == FREE:
			n += 1
	return n


func room_area_sum() -> int:
	var n := 0
	for r in rooms:
		n += int(r["w"]) * int(r["h"])
	return n


## Проверка уровня на корректность. Пустой список — уровень корректен.
func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if w <= 0 or h <= 0:
		errs.append("пустой план")
		return errs
	if entrance < 0 or entrance >= w * h or cells[entrance] != FREE:
		errs.append("вход не на клетке квартиры")
	elif entrance_side < 0 or not faces_outside(entrance, entrance_side):
		errs.append("вход не смотрит наружу")
	for k in windows.size():
		var wd: Dictionary = windows[k]
		var c: int = wd["cell"]
		if c < 0 or c >= w * h or cells[c] != FREE:
			errs.append("окно %d не на клетке квартиры" % k)
		elif int(wd["side"]) < 0 or not faces_outside(c, wd["side"]):
			errs.append("окно %d не смотрит наружу" % k)
	for k in rooms.size():
		var r: Dictionary = rooms[k]
		if not ROOM_TYPES.has(r["type"]):
			errs.append("комната %d: неизвестный тип %s" % [k, r["type"]])
		if int(r["w"]) < 1 or int(r["h"]) < 1:
			errs.append("комната %d: размер меньше 1" % k)
	if room_area_sum() != free_count():
		errs.append("площадь комнат %d ≠ клеток квартиры %d" % [room_area_sum(), free_count()])
	return errs
