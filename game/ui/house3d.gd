## 3D-показ готовой квартиры по кнопке «3D» в окне победы (docs/TASKS.md, P-08).
## Создаётся только по нажатию и освобождается при закрытии — без нажатия 3D
## ничего не загружает. Всё кодом: BoxMesh / CylinderMesh + StandardMaterial3D,
## без моделей. Пол цветом комнат, стены поднимаются из чертежа, проёмы-двери,
## светящиеся окна, стояк; мебель выпрыгивает волной от прихожей; камера из вида
## сверху опускается и облетает дом, потом дом можно крутить пальцем.
extends Control

const HouseModel = preload("res://game/logic/house_model.gd")
const PlanLevel = preload("res://game/logic/plan_level.gd")
const Board = preload("res://game/ui/board.gd")

signal closed

const WALL_H := 0.7
const WALL_T := 0.08
const BG := Color("#142A40")
const WALL := Color("#E9EEF4")
const WALL_IN := Color("#F3EBDD")
const GLASS := Color("#8FD3FF")
const DOOR := Color("#6BD49A")
const INTRO_SEC := 3.6        ## облёт камеры
const TALL := ["#7A6A9E", "#A0896F", "#5B6470"]  ## шкаф, полки, плита — выше

var lv
var layout: Array = []
var tx

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var close_btn: Button
var hint: Label
var meshes := 0              ## сколько мешей построено (для тестов)
var _items: Array = []       ## [MeshInstance3D, задержка появления]
var _t0 := 0.0
var _yaw := 0.0
var _pitch := 1.45           ## от горизонта: 1.45 — почти сверху, как чертёж
var _dist := 8.0
var _target := Vector3.ZERO  ## центр комнат: Г-образный план крутится вокруг себя, а не пустого угла
var _auto := true
var _drag := false


func setup(level, lay: Array, texts) -> void:
	lv = level
	layout = lay
	tx = texts


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(vp)
	close_btn = Button.new()
	close_btn.text = tx.t("ui_close") if tx != null else "×"
	close_btn.custom_minimum_size = Vector2(160, 72)
	close_btn.add_theme_font_size_override("font_size", 26)
	close_btn.pressed.connect(close)
	add_child(close_btn)
	hint = Label.new()
	hint.text = tx.t("ui_3d_hint") if tx != null else ""
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color("#9FB6CC"))
	add_child(hint)
	resized.connect(_layout_ui)
	_build_world()
	_t0 = _now()
	_update_camera()


func _layout_ui() -> void:
	close_btn.position = Vector2(size.x - 176.0, 20.0)
	hint.position = Vector2(24.0, size.y - 60.0)


func close() -> void:
	closed.emit()
	queue_free()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# ---------- построение ----------

func _build_world() -> void:
	world = Node3D.new()
	vp.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 0.96, 0.9)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, 35, 0)
	sun.light_energy = 1.1
	world.add_child(sun)
	cam = Camera3D.new()
	# экран телефона вертикальный: угол обзора считаем по ширине, чтобы дом
	# целиком влезал по бокам при любом повороте (диагональ плана + запас)
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 55.0
	world.add_child(cam)
	_dist = Vector2(lv.w, lv.h).length() * 0.5 / tan(deg_to_rad(cam.fov / 2.0)) * 1.12 + 0.8

	var m := HouseModel.build(lv, layout)
	var mass := 0.0
	var centroid := Vector3.ZERO
	# подложка чертежа под каждой клеткой квартиры
	for i in lv.w * lv.h:
		if lv.cells[i] != PlanLevel.OUT:
			_box(Vector3(i % lv.w + 0.5, -0.03, i / lv.w + 0.5), Vector3(1.0, 0.04, 1.0), Board.PLAN)
	for f in m["floors"]:
		var r: Rect2i = f["rect"]
		var area := float(r.size.x * r.size.y)
		mass += area
		centroid += (_to3(r.position.x + r.size.x / 2.0, r.position.y + r.size.y / 2.0)) * area
		var col: Color = Board.ROOM_COLORS.get(f["type"], Color.WHITE)
		_box(Vector3(r.position.x + r.size.x / 2.0, 0.02, r.position.y + r.size.y / 2.0), Vector3(r.size.x - 0.02, 0.04, r.size.y - 0.02), col)
	if mass > 0.0:
		_target = centroid / mass
	for s in m["walls"]:
		_wall(s, 0.0, WALL_H if not s["inner"] else WALL_H * 0.85, WALL_IN if s["inner"] else WALL)
	for s in m["windows"]:
		_wall(s, 0.0, 0.22, WALL)
		var g := _wall(s, 0.22, 0.32, GLASS, 0.6)
		var mat: StandardMaterial3D = g.material_override
		mat.emission_enabled = true
		mat.emission = Color("#FFE3A3")
		mat.emission_energy_multiplier = 0.8
		_wall(s, 0.54, WALL_H - 0.54, WALL)
	for s in m["doors"]:
		_wall(s, WALL_H * 0.72, WALL_H * 0.13, WALL_IN)  # перемычка над проёмом
	for s in m["entrance"]:
		_wall(s, 0.0, 0.03, DOOR, 1.4)
		_wall(s, WALL_H * 0.75, WALL_H * 0.25, WALL)
	for p in m["posts"]:
		var c: Vector2i = p["cell"]
		if p["kind"] == "riser":
			_cyl(Vector3(c.x + 0.5, WALL_H / 2.0, c.y + 0.5), 0.22, WALL_H, Color("#8FD3FF"))
		else:
			_box(Vector3(c.x + 0.5, WALL_H / 2.0, c.y + 0.5), Vector3(0.9, WALL_H, 0.9), Board.DARK)
	# мебель — волной от входа
	var order := HouseModel.wave_order(lv, layout)
	for k in order.size():
		var r: int = order[k]
		var rect := Rect2(lv.room_rect(r, layout[r]))
		for it in Board.FURNITURE.get(String(lv.rooms[r]["type"]), []):
			var sz := Vector2(it[2] * rect.size.x, it[3] * rect.size.y)
			var ctr := rect.position + Vector2((it[0] + it[2] / 2.0) * rect.size.x, (it[1] + it[3] / 2.0) * rect.size.y)
			var col := Color(String(it[4]))
			var hh := 0.55 if TALL.has(String(it[4])) else 0.26
			var node: MeshInstance3D
			if it[5]:
				node = _cyl(Vector3(ctr.x, 0.04 + hh / 2.0, ctr.y), minf(sz.x, sz.y) / 2.0, hh, col)
			else:
				node = _box(Vector3(ctr.x, 0.04 + hh / 2.0, ctr.y), Vector3(sz.x, hh, sz.y), col)
			node.scale = Vector3.ONE * 0.001
			_items.append([node, 0.6 + 0.2 * k])


func _to3(x: float, z: float) -> Vector3:
	return Vector3(x - lv.w / 2.0, 0.0, z - lv.h / 2.0)


func _mat(col: Color, alpha: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col, alpha)
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.85
	return mat


func _box(center: Vector3, sz: Vector3, col: Color, alpha: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = _mat(col, alpha)
	mi.position = _to3(center.x, center.z) + Vector3(0, center.y, 0)
	world.add_child(mi)
	meshes += 1
	return mi


func _cyl(center: Vector3, radius: float, height: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 16
	mi.mesh = cm
	mi.material_override = _mat(col)
	mi.position = _to3(center.x, center.z) + Vector3(0, center.y, 0)
	world.add_child(mi)
	meshes += 1
	return mi


## Стена по краю клетки: от высоты y0, высотой hh.
func _wall(s: Dictionary, y0: float, hh: float, col: Color, alpha: float = 1.0) -> MeshInstance3D:
	var a: Vector2 = s["a"]
	var b: Vector2 = s["b"]
	var mid := (a + b) / 2.0
	var vertical := is_equal_approx(a.x, b.x)
	var sz := Vector3(WALL_T, hh, 1.0 + WALL_T) if vertical else Vector3(1.0 + WALL_T, hh, WALL_T)
	return _box(Vector3(mid.x, y0 + hh / 2.0, mid.y), sz, col, alpha)


# ---------- анимация и камера ----------

func _process(_delta: float) -> void:
	var t := _now() - _t0
	for it in _items:
		var k := clampf((t - float(it[1])) / 0.35, 0.0, 1.0)
		var s := k + sin(k * PI) * 0.25
		it[0].scale = Vector3.ONE * maxf(s, 0.001)
	if _auto:
		var k := clampf(t / INTRO_SEC, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		_pitch = lerpf(1.45, 0.85, clampf(t / 1.4, 0.0, 1.0))
		_yaw = lerpf(0.0, TAU / 3.0, e)
		if k >= 1.0:
			_auto = false
	_update_camera()


func _update_camera() -> void:
	if cam == null:
		return
	var off := Vector3(0, sin(_pitch) * _dist, cos(_pitch) * _dist).rotated(Vector3.UP, _yaw)
	cam.position = _target + off
	cam.look_at(_target, Vector3.UP)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		if e.pressed:
			_auto = false
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_yaw -= e.relative.x * 0.008
		_pitch = clampf(_pitch + e.relative.y * 0.005, 0.35, 1.5)
		accept_event()
