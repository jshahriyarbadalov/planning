## «Свой проект» (P-13): редактор макета квартиры поверх игры.
## Инструменты: «Контур» — провести пальцем по клеткам, добавить или убрать часть
## квартиры (первая клетка решает, что делаем); «Комнаты» — выбрать тип и провести по
## плану — появится комната; тянуть комнату — двигается, за уголок выбранной —
## растягивается; тип выбранной меняется кнопкой палитры; «Окна» и «Вход» — нажать
## у наружной стены. Три проекта, сохраняются после каждого изменения.
## Модель — game/logic/project.gd; 3D — тот же game/ui/house3d.gd (сигнал show_3d).
extends Control

signal closed
signal show_3d(lv, layout: Array)

const Project = preload("res://game/logic/project.gd")
const PlanLevel = preload("res://game/logic/plan_level.gd")
const Board = preload("res://game/ui/board.gd")
const JsonIo = preload("res://addons/master_core/level/json_io.gd")

const SLOTS := 3
const GOLD := Color("#F2B544")
const MUTED := Color("#9FB6CC")
const TOOLS: Array[String] = ["walls", "rooms", "windows", "entrance"]

var tx
var save_path := "user://projects.json"
var project
var slot := 0
var tool := "rooms"
var room_type := "living"
var selected := -1
var history: Array = []     ## снимки to_dict() для «Отменить»
var refused := 0            ## отказов (комната не влезла, не наружная стена) — для тестов

var canvas: Control
var title: Label
var hint: Label
var palette: GridContainer
var tool_btns := {}
var slot_btns: Array = []
var btn_undo: Button
var btn_delete: Button
var btn_clear: Button
var btn_3d: Button
var btn_close: Button


func setup(texts, path: String = "user://projects.json") -> void:
	tx = texts
	save_path = path


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Board.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 16)
	add_child(m)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	m.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	title = _label(34, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	for s in SLOTS:
		var b := _btn(top, _on_slot.bind(s), 22)
		b.custom_minimum_size = Vector2(64, 60)
		b.size_flags_horizontal = 0
		b.text = str(s + 1)
		slot_btns.append(b)
	btn_close = _btn(top, close, 22)
	btn_close.custom_minimum_size = Vector2(130, 60)
	btn_close.size_flags_horizontal = 0
	var tools := HBoxContainer.new()
	box.add_child(tools)
	for t in TOOLS:
		var b := _btn(tools, set_tool.bind(t), 22)
		b.toggle_mode = true
		tool_btns[t] = b
	hint = _label(19, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(0, 52)
	box.add_child(hint)
	palette = GridContainer.new()
	palette.columns = 5
	palette.add_theme_constant_override("h_separation", 6)
	palette.add_theme_constant_override("v_separation", 6)
	box.add_child(palette)
	for t in PlanLevel.ROOM_TYPES:
		var b := Button.new()
		b.custom_minimum_size = Vector2(130, 50)
		b.add_theme_font_size_override("font_size", 18)
		b.toggle_mode = true
		var sb := StyleBoxFlat.new()
		sb.bg_color = Board.ROOM_COLORS[t]
		sb.set_corner_radius_all(10)
		var sp := sb.duplicate()
		sp.border_color = GOLD
		sp.set_border_width_all(4)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sp)
		b.add_theme_stylebox_override("hover_pressed", sp)
		for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, Board.TEXT)
		b.pressed.connect(pick_type.bind(t))
		b.set_meta("type", t)
		palette.add_child(b)
	canvas = Canvas.new()
	canvas.ed = self
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(canvas)
	var bottom := HBoxContainer.new()
	box.add_child(bottom)
	btn_undo = _btn(bottom, undo, 22)
	btn_delete = _btn(bottom, delete_selected, 22)
	btn_clear = _btn(bottom, clear, 22)
	btn_3d = _btn(bottom, func(): show_3d.emit(to_level()["lv"], to_level()["layout"]), 22)
	load_projects()
	set_tool("rooms")
	refresh_texts()


func _label(fs: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l


func _btn(parent: Control, cb: Callable, fs: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 64)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", fs)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func refresh_texts() -> void:
	title.text = tx.t("ui_project")
	btn_close.text = tx.t("ui_close")
	for t in TOOLS:
		tool_btns[t].text = tx.t("ed_tool_" + t)
	hint.text = tx.t("ed_hint_" + tool)
	for b in palette.get_children():
		b.text = tx.t("room_" + String(b.get_meta("type")))
	btn_undo.text = tx.t("ui_undo")
	btn_delete.text = tx.t("ed_delete")
	btn_clear.text = tx.t("ed_clear")
	btn_3d.text = tx.t("ui_3d")
	_update_buttons()


func _update_buttons() -> void:
	for t in TOOLS:
		tool_btns[t].set_pressed_no_signal(t == tool)
	for b in palette.get_children():
		b.set_pressed_no_signal(String(b.get_meta("type")) == room_type)
	for s in SLOTS:
		slot_btns[s].modulate = GOLD if s == slot else Color.WHITE
	palette.visible = tool == "rooms"
	btn_undo.disabled = history.is_empty()
	btn_delete.disabled = selected < 0
	btn_3d.disabled = project.rooms.is_empty()
	if canvas:
		canvas.queue_redraw()


func set_tool(t: String) -> void:
	tool = t
	if t != "rooms":
		selected = -1
	if hint and tx:
		hint.text = tx.t("ed_hint_" + t)
	_update_buttons()


## Тип для новых комнат; у выбранной комнаты тип меняется.
func pick_type(t: String) -> void:
	room_type = t
	if selected >= 0 and project.rooms[selected]["type"] != t:
		var before: Dictionary = project.to_dict()
		project.set_type(selected, t)
		commit(before)
	_update_buttons()


## Зафиксировать изменение: снимок «до» — в историю, сохранить.
func commit(before: Dictionary) -> void:
	if before == project.to_dict():
		return
	history.append(before)
	if history.size() > 100:
		history.pop_front()
	save_projects()
	_update_buttons()


func undo() -> void:
	if history.is_empty():
		return
	project = Project.from_dict(history.pop_back())
	selected = -1
	save_projects()
	_update_buttons()


func delete_selected() -> void:
	if selected < 0:
		return
	var before: Dictionary = project.to_dict()
	project.remove_room(selected)
	selected = -1
	commit(before)


func clear() -> void:
	var before: Dictionary = project.to_dict()
	project = Project.starter()
	selected = -1
	commit(before)


func to_level() -> Dictionary:
	return project.to_level()


func refuse() -> void:
	refused += 1
	canvas.flash_until = Time.get_ticks_msec() / 1000.0 + 0.35


func close() -> void:
	save_projects()
	closed.emit()
	queue_free()


# --- проекты и файл ---

var _all: Array = []


func load_projects() -> void:
	_all = []
	slot = 0
	if FileAccess.file_exists(save_path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if d is Dictionary:
			_all = (d.get("projects", []) as Array)
			slot = clampi(int(d.get("slot", 0)), 0, SLOTS - 1)
	_all.resize(SLOTS)
	_open_slot(slot)


func _open_slot(s: int) -> void:
	slot = s
	var d = _all[s]
	project = Project.from_dict(JsonIo.ints(d)) if d is Dictionary else Project.starter()
	history = []
	selected = -1


func _on_slot(s: int) -> void:
	if s == slot:
		return
	save_projects()
	_open_slot(s)
	save_projects()
	_update_buttons()


func save_projects() -> void:
	if project == null:
		return
	_all[slot] = project.to_dict()
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"slot": slot, "projects": _all}))


## Поле макета: рисование и касания. press/drag/release — и для тестов.
class Canvas extends Control:
	var ed
	var flash_until := 0.0
	var _mode := ""          ## paint / move / resize / create / ""
	var _paint_free := true
	var _start := Vector2i.ZERO
	var _offset := Vector2i.ZERO
	var _last := Vector2i(-1, -1)  ## последняя закрашенная клетка: быстрый свайп — без пропусков
	var _before := {}
	var preview := Rect2i()
	var preview_ok := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(0, 560)

	func cell() -> float:
		return floorf(minf(size.x, size.y) / Project.SIZE)

	func origin() -> Vector2:
		var c: float = cell() * Project.SIZE
		return Vector2((size.x - c) / 2.0, (size.y - c) / 2.0).floor()

	func cell_rect(x: int, y: int) -> Rect2:
		return Rect2(origin() + Vector2(x, y) * cell(), Vector2(cell(), cell()))

	## Клетка под точкой или (-1, -1).
	func cell_at(p: Vector2) -> Vector2i:
		var q := (p - origin()) / cell()
		var c := Vector2i(floori(q.x), floori(q.y))
		var n: int = Project.SIZE
		return c if c.x >= 0 and c.y >= 0 and c.x < n and c.y < n else Vector2i(-1, -1)

	## Ближайший к точке край клетки: сторона (Dir).
	func side_at(p: Vector2, c: Vector2i) -> int:
		var r := cell_rect(c.x, c.y)
		var l := (p - r.position) / cell()
		var d := [l.y, 1.0 - l.x, 1.0 - l.y, l.x]  # N, E, S, W
		var best := 0
		for k in 4:
			if d[k] < d[best]:
				best = k
		return best

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if e.pressed:
				press(e.position)
			else:
				release(e.position)
		elif e is InputEventMouseMotion and _mode != "":
			accept_event()
			drag(e.position)

	func press(p: Vector2) -> void:
		var c := cell_at(p)
		_mode = ""
		if c.x < 0:
			return
		var pr = ed.project
		_before = pr.to_dict()
		var i: int = c.y * pr.SIZE + c.x
		match ed.tool:
			"walls":
				_paint_free = not pr.is_free(c.x, c.y)
				_mode = "paint"
				_last = c
				pr.paint(c.x, c.y, _paint_free)
			"rooms":
				var r: int = pr.room_at(c.x, c.y)
				if r >= 0:
					var rc: Rect2i = pr.rect_of(r)
					_mode = "resize" if r == ed.selected and c == rc.end - Vector2i.ONE and rc.size != Vector2i.ONE else "move"
					if r == ed.selected and rc.size == Vector2i.ONE:
						_mode = "resize"
					_offset = c - rc.position
					ed.selected = r
					ed.room_type = String(pr.rooms[r]["type"])
				elif pr.is_free(c.x, c.y):
					_mode = "create"
					_start = c
					ed.selected = -1
					_update_preview(c)
				else:
					ed.selected = -1
			"windows":
				if not pr.toggle_window(i, side_at(p, c)):
					ed.refuse()
				ed.commit(_before)
			"entrance":
				if not pr.set_entrance(i, side_at(p, c)):
					ed.refuse()
				ed.commit(_before)
		ed._update_buttons()

	func drag(p: Vector2) -> void:
		var c := cell_at(p)
		if c.x < 0:
			return
		var pr = ed.project
		match _mode:
			"paint":
				for q in _line(_last, c):
					pr.paint(q.x, q.y, _paint_free)
				_last = c
				ed.selected = -1
			"move":
				var rc: Rect2i = pr.rect_of(ed.selected)
				pr.set_rect(ed.selected, Rect2i(c - _offset, rc.size))
			"resize":
				var rc: Rect2i = pr.rect_of(ed.selected)
				var sz := Vector2i(maxi(1, c.x - rc.position.x + 1), maxi(1, c.y - rc.position.y + 1))
				pr.set_rect(ed.selected, Rect2i(rc.position, sz))
			"create":
				_update_preview(c)
		queue_redraw()

	func release(p: Vector2) -> void:
		if _mode == "create":
			var c := cell_at(p)
			if c.x >= 0:
				_update_preview(c)
			if preview_ok:
				ed.selected = ed.project.add_room(ed.room_type, preview)
			else:
				ed.refuse()
		if _mode != "":
			ed.commit(_before)
		_mode = ""
		ed._update_buttons()

	## Клетки по прямой от a до b (включая оба конца).
	static func _line(a: Vector2i, b: Vector2i) -> Array:
		var out := []
		var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
		for k in n + 1:
			var t := 0.0 if n == 0 else float(k) / n
			out.append(Vector2i(roundi(lerpf(a.x, b.x, t)), roundi(lerpf(a.y, b.y, t))))
		return out

	func _update_preview(c: Vector2i) -> void:
		var a := Vector2i(mini(_start.x, c.x), mini(_start.y, c.y))
		var b := Vector2i(maxi(_start.x, c.x), maxi(_start.y, c.y))
		preview = Rect2i(a, b - a + Vector2i.ONE)
		preview_ok = ed.project.can_place(preview)

	func _process(_d: float) -> void:
		if flash_until > 0.0:
			queue_redraw()

	func _draw() -> void:
		var pr = ed.project
		var n: int = pr.SIZE
		var cs := cell()
		var font := get_theme_default_font()
		for y in n:
			for x in n:
				var r := cell_rect(x, y)
				if pr.is_free(x, y):
					draw_rect(r, Board.PLAN)
					draw_rect(r, Color("#2A4A6A"), false, 1.0)
				else:
					draw_circle(r.get_center(), 2.0, Color(1, 1, 1, 0.14))
		# комнаты
		for k in pr.rooms.size():
			var rc: Rect2i = pr.rect_of(k)
			var rr := Rect2(origin() + Vector2(rc.position) * cs, Vector2(rc.size) * cs).grow(-2.0)
			var t := String(pr.rooms[k]["type"])
			draw_rect(rr, Board.ROOM_COLORS[t])
			draw_rect(rr, Board.TEXT, false, 2.0)
			var name: String = ed.tx.t("room_" + t)
			# шрифт подбираем под ширину; узкой комнате — сокращение
			var fs := 24
			while fs > 11 and font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rr.size.x - 6:
				fs -= 1
			if font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rr.size.x - 6:
				name = name.left(3) + "."
			draw_string(font, Vector2(rr.position.x, rr.get_center().y), name, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, fs, Board.TEXT)
			draw_string(font, Vector2(rr.position.x, rr.get_center().y + fs), "%d×%d" % [rc.size.x, rc.size.y], HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, mini(15, fs), Color(Board.TEXT, 0.6))
			if k == ed.selected:
				draw_rect(rr.grow(1.0), GOLD, false, 4.0)
				var e := rr.end
				draw_colored_polygon(PackedVector2Array([e, e - Vector2(cs * 0.45, 0), e - Vector2(0, cs * 0.45)]), GOLD)
		# наружные стены, окна, вход
		for i in n * n:
			if pr.cells[i] != pr.FREE:
				continue
			for d in 4:
				if not pr.is_outer(i, d):
					continue
				var seg := _edge(i % n, i / n, d)
				if pr.is_entrance(i, d):
					draw_line(seg[0], seg[1], GOLD, 9.0)
				elif pr.window_index(i, d) >= 0:
					draw_line(seg[0], seg[1], Color("#E8DCC8"), 7.0)
					draw_line(seg[0], seg[1], Color("#8FD3FF"), 3.0)
				else:
					draw_line(seg[0], seg[1], Color("#E8DCC8"), 4.0)
		if _mode == "create":
			var pv := Rect2(origin() + Vector2(preview.position) * cs, Vector2(preview.size) * cs).grow(-2.0)
			draw_rect(pv, Color(Board.ROOM_COLORS.get(ed.room_type, Color.WHITE), 0.6))
			draw_rect(pv, Board.OK if preview_ok else Board.BAD, false, 3.0)
		var now := Time.get_ticks_msec() / 1000.0
		if now < flash_until:
			draw_rect(Rect2(origin(), Vector2(n, n) * cs), Color(Board.BAD, 0.6 * (flash_until - now) / 0.35), false, 6.0)
		elif flash_until > 0.0:
			flash_until = 0.0

	func _edge(x: int, y: int, d: int) -> Array:
		var r := cell_rect(x, y)
		match d:
			0: return [r.position, Vector2(r.end.x, r.position.y)]
			1: return [Vector2(r.end.x, r.position.y), r.end]
			2: return [Vector2(r.position.x, r.end.y), r.end]
		return [r.position, Vector2(r.position.x, r.end.y)]
