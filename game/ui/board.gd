## Поле «Планировки»: план квартиры сверху, лоток комнат снизу. Всё рисуется кодом
## в стиле макета «от чертежа к уюту» (синий чертёж, комнаты тёплых цветов).
##
## Ввод (мышь; на телефоне касания приходят как мышь):
##   - потянуть комнату из лотка или с плана — перетаскивание; комната висит над
##     пальцем, под ней зелёный (встанет) или красный (не встанет) контур;
##   - отпустить над планом — комната встаёт, если помещается; комната с плана,
##     отпущенная мимо, возвращается в лоток;
##   - коснуться комнаты без перетаскивания — поворот на 90° (в лотке всегда,
##     на плане — если повёрнутая помещается на том же месте).
## Каждое изменение раскладки можно отменить (undo).
extends Control

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Dir = preload("res://addons/master_core/grid/dir.gd")

signal changed   ## раскладка изменилась (поставили, сдвинули, повернули, убрали, отменили)
signal placed(r: int)  ## комната встала на план (для звука «тук» и вибрации)
signal refused         ## комнату отпустили над планом, а она не влезает
signal picked          ## комнату взяли в руку

const BG := Color("#142A40")
const PLAN := Color("#17324D")
const GRID := Color("#2B5078")
const WALL := Color("#DDE8F3")
const DARK := Color("#0F2236")
const WINDOW := Color("#8FD3FF")
const SUN := Color("#F2B544")
const DOOR := Color("#6BD49A")
const PANEL := Color("#1C3653")
const TEXT := Color("#1B2430")
const TEXT_LIGHT := Color("#D5E2EE")
const OK := Color("#6BD49A")
const BAD := Color("#E8796B")
const ROOM_COLORS := {
	"hall": Color("#E7D3C1"), "corridor": Color("#D9C9B6"), "kitchen": Color("#F4C38E"),
	"bathroom": Color("#9ED8D3"), "living": Color("#F3E1A6"), "bedroom": Color("#C7B8EA"),
	"kids": Color("#F7B7C5"), "office": Color("#B9D7A8"), "storage": Color("#CBBBA6"),
}
const DRAG_START := 12.0  ## px: дальше — уже перетаскивание, а не касание
const POP_SEC := 0.22      ## «пружинка» поставленной комнаты
const FLASH_SEC := 0.35    ## красная вспышка «не влезает»
const ALIVE_STEP := 0.18   ## задержка между комнатами в волне «квартира ожила»
## Мебель: доли прямоугольника комнаты [x, y, w, h], цвет, круглая ли.
const FURNITURE := {
	"hall": [[0.2, 0.4, 0.6, 0.3, "#C98E6B", false], [0.1, 0.08, 0.5, 0.12, "#8A6A50", false]],
	"corridor": [[0.06, 0.3, 0.88, 0.4, "#C9A88A", false]],
	"kitchen": [[0.06, 0.06, 0.88, 0.16, "#B97A3E", false], [0.1, 0.27, 0.28, 0.22, "#5B6470", false], [0.45, 0.55, 0.36, 0.3, "#B97A3E", true]],
	"bathroom": [[0.08, 0.08, 0.4, 0.84, "#FFFFFF", false], [0.6, 0.08, 0.3, 0.22, "#FFFFFF", false]],
	"living": [[0.08, 0.62, 0.6, 0.24, "#C9A55B", false], [0.7, 0.25, 0.22, 0.3, "#B98B4E", true], [0.08, 0.08, 0.4, 0.08, "#3A3A44", false]],
	"bedroom": [[0.52, 0.08, 0.4, 0.8, "#8E7CC3", false], [0.56, 0.12, 0.32, 0.14, "#FFFFFF", false], [0.08, 0.08, 0.3, 0.2, "#7A6A9E", false]],
	"kids": [[0.06, 0.1, 0.36, 0.5, "#E58FA5", false], [0.6, 0.6, 0.16, 0.16, "#F2B544", true], [0.78, 0.38, 0.12, 0.12, "#6BD49A", true]],
	"office": [[0.1, 0.1, 0.6, 0.22, "#8A6A50", false], [0.3, 0.42, 0.18, 0.18, "#3A3A44", true], [0.76, 0.1, 0.14, 0.7, "#A0896F", false]],
	"storage": [[0.08, 0.15, 0.84, 0.22, "#A0896F", false], [0.08, 0.6, 0.84, 0.22, "#A0896F", false]],
}

var lv
var tx                     ## тексты (game/ui/texts.gd)
var layout: Array = []     ## по комнате: {"x","y","rot"} или null
var tray_rot := PackedByteArray()
var locked := false        ## ввод выключен (окно победы)
var undo_stack: Array = []
var alive := false         ## победа: квартира «ожила» (мебель, свет)
var _alive_t0 := 0.0
var _alive_order := {}     ## комната → номер в волне от входа
var _pop := {}             ## комната → время постановки
var _flash := Rect2()
var _flash_t0 := -10.0
var moves := 0             ## ходов на плане: поставить, сдвинуть, повернуть, убрать
var undos := 0
var resets := 0

# геометрия (пересчитывается в _relayout)
var cell := 48.0
var origin := Vector2.ZERO
var tray_rect := Rect2()
var tray_cell := 20.0
var tray_slots := {}       ## комната → Rect2 фигуры в лотке

# перетаскивание
var _press := false
var _press_pos := Vector2.ZERO
var _drag := false
var _drag_room := -1
var _drag_from := ""       ## "plan" или "tray"
var _grab := Vector2.ZERO  ## точка хвата внутри фигуры, в масштабе плана
var _drag_pos := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_relayout)


func setup(level, texts) -> void:
	lv = level
	tx = texts
	layout = []
	layout.resize(lv.rooms.size())
	tray_rot = PackedByteArray()
	tray_rot.resize(lv.rooms.size())
	undo_stack = []
	alive = false
	_pop = {}
	_flash_t0 = -10.0
	moves = 0
	undos = 0
	resets = 0
	locked = false
	_press = false
	_drag = false
	_relayout()


# ---------- геометрия ----------

func _relayout() -> void:
	if lv == null:
		return
	var w := size.x
	var h := size.y
	var tray_h := clampf(h * 0.27, 150.0, 330.0)
	var plan_h := h - tray_h
	cell = floorf(minf((w - 110.0) / lv.w, (plan_h - 80.0) / lv.h))
	cell = clampf(cell, 16.0, 128.0)
	origin = Vector2(floorf((w - cell * lv.w) / 2.0), floorf(40.0 + (plan_h - 80.0 - cell * lv.h) / 2.0))
	tray_rect = Rect2(12.0, plan_h, w - 24.0, tray_h - 8.0)
	tray_cell = clampf(floorf(cell * 0.5), 12.0, 30.0)
	_layout_tray()
	queue_redraw()


func _layout_tray() -> void:
	tray_slots = {}
	var x := tray_rect.position.x + 16.0
	var y := tray_rect.position.y + 44.0
	var row_h := 0.0
	for r in lv.rooms.size():
		if layout[r] != null:
			continue
		var s := _room_size(r, tray_rot[r]) * tray_cell
		var slot_w := maxf(s.x, 70.0)
		if x + slot_w > tray_rect.end.x - 12.0 and x > tray_rect.position.x + 16.0:
			x = tray_rect.position.x + 16.0
			y += row_h + 34.0
			row_h = 0.0
		tray_slots[r] = Rect2(Vector2(x + (slot_w - s.x) / 2.0, y), s)
		x += slot_w + 22.0
		row_h = maxf(row_h, s.y)


func _room_size(r: int, rot: int) -> Vector2:
	var room: Dictionary = lv.rooms[r]
	return Vector2(room["h"], room["w"]) if rot & 1 else Vector2(room["w"], room["h"])


func plan_rect() -> Rect2:
	return Rect2(origin, Vector2(lv.w, lv.h) * cell)


func cell_rect(x: int, y: int) -> Rect2:
	return Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell))


func cell_at(p: Vector2) -> Vector2i:
	var c := ((p - origin) / cell).floor()
	if c.x < 0 or c.y < 0 or c.x >= lv.w or c.y >= lv.h:
		return Vector2i(-1, -1)
	return Vector2i(c)


## Прямоугольник комнаты на экране: на плане или в лотке.
func room_rect(r: int) -> Rect2:
	if layout[r] != null:
		var p: Dictionary = layout[r]
		return Rect2(origin + Vector2(p["x"], p["y"]) * cell, _room_size(r, p["rot"]) * cell)
	return tray_slots.get(r, Rect2())


func entrance_rect() -> Rect2:
	return _edge_rect(lv.entrance, lv.entrance_side, 1.0).grow(10.0)


func riser_rect() -> Rect2:
	for i in lv.w * lv.h:
		if lv.cells[i] == PlanLevel.RISER:
			return cell_rect(i % lv.w, i / lv.w)
	return Rect2()


func window_rect(k: int) -> Rect2:
	if k < 0 or k >= lv.windows.size():
		return Rect2()
	return _edge_rect(lv.windows[k]["cell"], lv.windows[k]["side"], 0.7).grow(10.0)


func _edge_rect(i: int, side: int, frac: float) -> Rect2:
	var r := cell_rect(i % lv.w, i / lv.w)
	var t := 7.0
	var inset := cell * (1.0 - frac) / 2.0
	match side:
		Dir.N:
			return Rect2(r.position.x + inset, r.position.y - t / 2.0, cell - 2.0 * inset, t)
		Dir.S:
			return Rect2(r.position.x + inset, r.end.y - t / 2.0, cell - 2.0 * inset, t)
		Dir.W:
			return Rect2(r.position.x - t / 2.0, r.position.y + inset, t, cell - 2.0 * inset)
	return Rect2(r.end.x - t / 2.0, r.position.y + inset, t, cell - 2.0 * inset)


# ---------- действия (их же вызывают тесты) ----------

## Помещается ли комната r в положении (x, y, rot); ignore — какую комнату не считать.
func fits(r: int, x: int, y: int, rot: int, ignore: int = -1) -> bool:
	var s := Vector2i(_room_size(r, rot))
	if x < 0 or y < 0 or x + s.x > lv.w or y + s.y > lv.h:
		return false
	var rect := Rect2i(x, y, s.x, s.y)
	for yy in range(y, y + s.y):
		for xx in range(x, x + s.x):
			if lv.cells[yy * lv.w + xx] != PlanLevel.FREE:
				return false
	for k in layout.size():
		if k == r or k == ignore or layout[k] == null:
			continue
		var p: Dictionary = layout[k]
		var o := Rect2i(Vector2i(p["x"], p["y"]), Vector2i(_room_size(k, p["rot"])))
		if rect.intersects(o):
			return false
	return true


func place(r: int, x: int, y: int, rot: int) -> bool:
	if not fits(r, x, y, rot, r):
		return false
	_push_undo()
	moves += 1
	layout[r] = {"x": x, "y": y, "rot": rot & 1}
	_pop[r] = _now()
	placed.emit(r)
	_after_change()
	return true


func remove(r: int) -> void:
	if layout[r] == null:
		return
	_push_undo()
	moves += 1
	tray_rot[r] = layout[r]["rot"]
	layout[r] = null
	_after_change()


## Повернуть комнату: в лотке — всегда, на плане — если помещается на том же месте.
func rotate_room(r: int) -> bool:
	var room: Dictionary = lv.rooms[r]
	if room["w"] == room["h"]:
		return false
	if layout[r] == null:
		tray_rot[r] ^= 1
		_layout_tray()
		queue_redraw()
		return true
	var p: Dictionary = layout[r]
	var nr: int = p["rot"] ^ 1
	if not fits(r, p["x"], p["y"], nr, r):
		return false
	_push_undo()
	moves += 1
	layout[r] = {"x": p["x"], "y": p["y"], "rot": nr}
	_after_change()
	return true


func undo() -> bool:
	if undo_stack.is_empty():
		return false
	undos += 1
	var s: Array = undo_stack.pop_back()
	layout = s[0]
	tray_rot = s[1]
	_after_change()
	return true


func reset_all() -> void:
	if layout.all(func(p): return p == null):
		return
	_push_undo()
	resets += 1
	for r in layout.size():
		layout[r] = null
	_after_change()


func rooms_left() -> int:
	return layout.filter(func(p): return p == null).size()


func _push_undo() -> void:
	undo_stack.append([layout.duplicate(true), tray_rot.duplicate()])
	if undo_stack.size() > 200:
		undo_stack.pop_front()


func _after_change() -> void:
	_layout_tray()
	queue_redraw()
	changed.emit()


# ---------- ввод ----------

func _gui_input(e: InputEvent) -> void:
	if lv == null or locked:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_on_press(e.position)
		else:
			_on_release(e.position)
		accept_event()
	elif e is InputEventMouseMotion and _press:
		_on_move(e.position)
		accept_event()


func _on_press(p: Vector2) -> void:
	_press = false
	_drag = false
	for r in layout.size():
		var rr := room_rect(r)
		if rr.size != Vector2.ZERO and rr.has_point(p):
			_press = true
			_press_pos = p
			_drag_room = r
			_drag_from = "plan" if layout[r] != null else "tray"
			var k := 1.0 if _drag_from == "plan" else cell / tray_cell
			_grab = (p - rr.position) * k
			return


func _on_move(p: Vector2) -> void:
	if not _drag and p.distance_to(_press_pos) > DRAG_START:
		_drag = true
		picked.emit()
	if _drag:
		_drag_pos = p
		queue_redraw()


func _on_release(p: Vector2) -> void:
	if not _press:
		return
	var r := _drag_room
	_press = false
	if not _drag:
		rotate_room(r)
		return
	_drag = false
	var target := _drop_target(r, p)
	var s := _room_size(r, _drag_rot(r)) * cell
	var over_plan := plan_rect().has_point(_drag_top_left(p) + s / 2.0)
	if target.x >= 0:
		place(r, target.x, target.y, _drag_rot(r))
	else:
		if over_plan:
			var tl := _drag_top_left(p)
			var snap := Vector2i(roundi((tl.x - origin.x) / cell), roundi((tl.y - origin.y) / cell))
			_flash = Rect2(origin + Vector2(snap) * cell, s)
			_flash_t0 = _now()
			refused.emit()
		if _drag_from == "plan":
			remove(r)
		else:
			queue_redraw()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Победа: мебель волной от прихожей, свет в окнах.
func start_alive() -> void:
	alive = true
	_alive_t0 = _now()
	_alive_order = {}
	# порядок волны — по расстоянию от комнаты со входом (по клеткам до центра)
	var ent := Vector2(lv.entrance % lv.w, lv.entrance / lv.w)
	var rooms := range(layout.size()).filter(func(k): return layout[k] != null)
	rooms.sort_custom(func(a, b): return _room_center_cells(a).distance_to(ent) < _room_center_cells(b).distance_to(ent))
	for k in rooms.size():
		_alive_order[rooms[k]] = k
	queue_redraw()


func _room_center_cells(r: int) -> Vector2:
	var p: Dictionary = layout[r]
	return Vector2(p["x"], p["y"]) + _room_size(r, p["rot"]) / 2.0


func _process(_delta: float) -> void:
	var t := _now()
	var busy := t - _flash_t0 < FLASH_SEC
	for r in _pop:
		if t - float(_pop[r]) < POP_SEC:
			busy = true
	if alive and t - _alive_t0 < ALIVE_STEP * (layout.size() + 4):
		busy = true
	if busy:
		queue_redraw()


func _drag_rot(r: int) -> int:
	return layout[r]["rot"] if layout[r] != null else tray_rot[r]


## Фигура висит над пальцем: подъём на полклетки, чтобы палец её не закрывал.
func _drag_top_left(p: Vector2) -> Vector2:
	return p - _grab - Vector2(0.0, cell * 0.5)


## Клетка, куда встанет комната, или (-1, -1).
func _drop_target(r: int, p: Vector2) -> Vector2i:
	var tl := (_drag_top_left(p) - origin) / cell
	var c := Vector2i(roundi(tl.x), roundi(tl.y))
	if fits(r, c.x, c.y, _drag_rot(r), r):
		return c
	return Vector2i(-1, -1)


## Для тестов: жест «нажать → провести → отпустить» обычными событиями ввода.
func gesture(from: Vector2, to: Vector2, steps: int = 4) -> void:
	_send_button(from, true)
	for k in range(1, steps + 1):
		var m := InputEventMouseMotion.new()
		m.position = from.lerp(to, float(k) / steps)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		_gui_input(m)
	_send_button(to, false)


func tap(p: Vector2) -> void:
	_send_button(p, true)
	_send_button(p, false)


func _send_button(p: Vector2, down: bool) -> void:
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = down
	b.position = p
	_gui_input(b)


# ---------- рисование ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if lv == null:
		return
	_draw_plan()
	_draw_rooms()
	_draw_tray()
	if _drag and _drag_room >= 0:
		_draw_drag()


func _draw_plan() -> void:
	for i in lv.w * lv.h:
		var c: int = lv.cells[i]
		if c == PlanLevel.OUT:
			continue
		var r := cell_rect(i % lv.w, i / lv.w)
		if c == PlanLevel.FREE:
			draw_rect(r, PLAN)
			draw_rect(r, GRID, false, 1.0)
		else:
			draw_rect(r, DARK)
			if c == PlanLevel.RISER:
				var ctr := r.get_center()
				draw_circle(ctr, cell * 0.22, WINDOW)
				draw_circle(ctr + Vector2(0, -cell * 0.08), cell * 0.1, DARK)
			else:
				draw_line(r.position, r.end, GRID, 2.0)
				draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), GRID, 2.0)
	# стены: края клеток квартиры, за которыми — снаружи
	for i in lv.w * lv.h:
		if lv.cells[i] == PlanLevel.OUT:
			continue
		for d in 4:
			if lv.faces_outside(i, d):
				draw_rect(_edge_rect(i, d, 1.0).grow(1.5), WALL)
	for k in lv.windows.size():
		var wd: Dictionary = lv.windows[k]
		var col := SUN if int(wd["side"]) == lv.sun else WINDOW
		var er := _edge_rect(wd["cell"], wd["side"], 0.7)
		if alive:
			col = Color("#FFE3A3")
			draw_rect(er.grow(6.0), Color(1.0, 0.83, 0.48, 0.35))
		draw_rect(er, col)
	if lv.entrance >= 0:
		draw_rect(_edge_rect(lv.entrance, lv.entrance_side, 0.8), DOOR)
	if lv.sun >= 0:
		_draw_sun()


func _draw_sun() -> void:
	var pr := plan_rect()
	var c := pr.get_center()
	match lv.sun:
		Dir.N:
			c = Vector2(pr.get_center().x, pr.position.y - 22.0)
		Dir.S:
			c = Vector2(pr.get_center().x, pr.end.y + 22.0)
		Dir.W:
			c = Vector2(pr.position.x - 24.0, pr.get_center().y)
		Dir.E:
			c = Vector2(pr.end.x + 24.0, pr.get_center().y)
	draw_circle(c, 8.0, SUN)
	for k in 8:
		var a := TAU * k / 8.0
		draw_line(c + Vector2.from_angle(a) * 11.0, c + Vector2.from_angle(a) * 16.0, SUN, 2.0)


func _draw_rooms() -> void:
	var t := _now()
	for r in layout.size():
		if layout[r] == null or (_drag and r == _drag_room):
			continue
		var rect := room_rect(r)
		if _pop.has(r):
			var k := (t - float(_pop[r])) / POP_SEC
			if k >= 0.0 and k < 1.0:
				rect = rect.grow(sin(k * PI) * cell * 0.08)
		_draw_room(r, rect, 1.0)
		if alive:
			_draw_furniture(r, room_rect(r), t)
	if t - _flash_t0 < FLASH_SEC:
		var a := 1.0 - (t - _flash_t0) / FLASH_SEC
		draw_rect(_flash, Color(BAD, 0.45 * a))
		draw_rect(_flash, Color(BAD, a), false, 4.0)


## Мебель появляется с «пружинкой» по очереди волны; в комнате загорается тёплый свет.
func _draw_furniture(r: int, rect: Rect2, t: float) -> void:
	var k := (t - _alive_t0 - ALIVE_STEP * float(_alive_order.get(r, 0))) / 0.3
	if k <= 0.0:
		return
	var grow := 1.0 + 0.25 * sin(clampf(k, 0.0, 1.0) * PI)
	draw_rect(rect.grow(-3.0), Color(1.0, 0.85, 0.55, 0.18 * clampf(k, 0.0, 1.0)))
	for it in FURNITURE.get(String(lv.rooms[r]["type"]), []):
		var sz := Vector2(it[2] * rect.size.x, it[3] * rect.size.y) * minf(grow, k * 3.0)
		var ctr := rect.position + Vector2((it[0] + it[2] / 2.0) * rect.size.x, (it[1] + it[3] / 2.0) * rect.size.y)
		var col := Color(String(it[4]))
		if it[5]:
			draw_circle(ctr, minf(sz.x, sz.y) / 2.0, col)
		else:
			draw_rect(Rect2(ctr - sz / 2.0, sz), col)
			draw_rect(Rect2(ctr - sz / 2.0, sz), Color(0, 0, 0, 0.18), false, 1.5)


func _draw_room(r: int, rect: Rect2, alpha: float) -> void:
	var col: Color = ROOM_COLORS.get(lv.rooms[r]["type"], Color.WHITE)
	col.a = alpha
	draw_rect(rect.grow(-1.0), col)
	draw_rect(rect.grow(-1.0), DARK, false, 2.0)
	if alive:
		return  # ожившая квартира — без подписей, говорит мебель
	var label: String = tx.room_name(lv, r) if tx != null else String(lv.rooms[r]["type"])
	_draw_label(label, rect, TEXT)


func _draw_label(s: String, rect: Rect2, col: Color) -> void:
	var font := get_theme_default_font()
	var fs := clampi(int(cell * 0.3), 12, 26)
	while fs > 10 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rect.size.x - 6.0:
		fs -= 1
	var ts := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	if ts.x > rect.size.x - 4.0 or ts.y > rect.size.y:
		return
	var pos := Vector2(rect.get_center().x - ts.x / 2.0, rect.get_center().y + fs * 0.35)
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_tray() -> void:
	draw_style_box(_panel_box(), tray_rect)
	var font := get_theme_default_font()
	var head: String = tx.t("ui_rooms_left", {"n": rooms_left()}) if tx != null else ""
	draw_string(font, tray_rect.position + Vector2(16, 30), head.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#9FB6CC"))
	for r in tray_slots:
		if _drag and r == _drag_room:
			draw_rect(tray_slots[r], GRID, false, 2.0)
			continue
		var rect: Rect2 = tray_slots[r]
		var col: Color = ROOM_COLORS.get(lv.rooms[r]["type"], Color.WHITE)
		draw_rect(rect, col)
		draw_rect(rect, DARK, false, 2.0)
		var label: String = tx.room_name(lv, r) if tx != null else ""
		var fs := 16
		var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2(rect.get_center().x - ts.x / 2.0, rect.end.y + 22.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT_LIGHT)


func _panel_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.set_corner_radius_all(16)
	return sb


func _draw_drag() -> void:
	var r := _drag_room
	var s := _room_size(r, _drag_rot(r)) * cell
	var tl := _drag_top_left(_drag_pos)
	var target := _drop_target(r, _drag_pos)
	if plan_rect().grow(cell).has_point(tl + s / 2.0):
		var snap := Vector2i(roundi((tl.x - origin.x) / cell), roundi((tl.y - origin.y) / cell))
		var col := OK if target.x >= 0 else BAD
		draw_rect(Rect2(origin + Vector2(snap) * cell, s), col, false, 4.0)
	draw_rect(Rect2(tl + Vector2(6, 10), s), Color(0, 0, 0, 0.35))
	_draw_room(r, Rect2(tl, s), 0.92)
