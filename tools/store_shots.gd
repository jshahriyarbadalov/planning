## Сырые кадры для скриншотов Google Play (P-19): 6 экранов на одном языке.
##   xvfb-run -a -s "-screen 0 900x1640x24" godot --rendering-driver opengl3 \
##     --resolution 900x1600 -s tools/store_shots.gd -- <папка> <ru|az|en>
## Кадр 900×1600 (9:16); подписи и фон добавляет tools/make_store_screens.py.
## Экраны: 1_order — заказ в работе; 2_twist — клиент передумал; 3_win — победа;
## 4_house — дом заселяется; 5_project — свой проект; 6_3d — проект в 3D.
extends SceneTree

const Dir = preload("res://addons/master_core/grid/dir.gd")
const TT = preload("res://tests/test_twist.gd")

var out_dir := "/tmp/store_raw"
var lang := "ru"
var g: Control
var step := 0
var wait_until := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		lang = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	for f in ["user://store_progress.json", "user://store_projects.json"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	g = load("res://game/ui/game.tscn").instantiate()
	g.save_path = "user://store_progress.json"
	g.project_path = "user://store_projects.json"
	g.sound = false
	root.add_child(g)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _wait(sec: float) -> void:
	wait_until = _now() + sec


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, lang, name])


func _progress(done: int) -> void:
	g.lesson = g.lessons.size()
	g.order = done
	g.best_stars = {}
	for j in done:
		g.best_stars[str(j)] = [3, 3, 2, 3, 3, 1, 3, 2, 3][j % 9]
	g.coins = 340


func _place(lay: Array, rooms: Array) -> void:
	for r in rooms:
		g.board.place(r, lay[r]["x"], lay[r]["y"], lay[r]["rot"])


func _process(_d: float) -> bool:
	if _now() < wait_until:
		return false
	step += 1
	match step:
		1:
			g.set_lang(lang)
			_progress(44)
			g.load_order(44)
			g.coach.stop()
			var sol: Array = g.lv.solution
			var n: int = sol.size()
			var part := []
			for r in range(0, n - 2):
				part.append(r)
			_place(sol, part)
			g.face.set_base("happy")  # без облачка: видны все желания
			_wait(0.8)
		2:
			_shot("1_order")
			_progress(26)
			g.load_order(TT.first_twist())
			g.coach.stop()
			g.twist_seen = true
			var miss: Array = TT.phase1_miss(g.lv)
			_place(miss, range(miss.size()))
			g.coach.stop()
			g.face.react("thinking", g.tx.t("say_twist"), 30.0)
			_wait(0.8)
		3:
			_shot("2_twist")
			_progress(12)
			g.load_order(12)
			g.coach.stop()
			_place(g.lv.solution, range(g.lv.solution.size()))
			_wait(4.5)
		4:
			_shot("3_win")
			g.win_layer.visible = false
			_progress(57)
			g.load_order(57)
			g.open_picker()
			_wait(1.0)
		5:
			_shot("4_house")
			g.close_picker()
			g.open_project()
			_wait(0.3)
		6:
			_build_project()
			_wait(0.8)
		7:
			_shot("5_project")
			g.editor.btn_3d.pressed.emit()
			_wait(3.5)
		8:
			# для рекламного кадра — ближе, чем в игре (там запас на любой поворот)
			g.house3d._dist *= 0.8
			g.house3d._update_camera()
			_wait(0.3)
		9:
			_shot("6_3d")
			return true
	return false


## Г-образная квартира для 5_project и 6_3d.
func _build_project() -> void:
	var p = g.editor.project
	for y in range(2, 10):
		for x in range(1, 11):
			p.paint(x, y, x <= 6 or y >= 6)
	for m in [["kitchen", 1, 2, 3, 3], ["living", 4, 2, 3, 4], ["bathroom", 1, 5, 2, 2], ["storage", 3, 5, 1, 1],
			["corridor", 4, 6, 1, 4], ["hall", 5, 6, 2, 2], ["bedroom", 7, 6, 4, 4], ["kids", 1, 7, 3, 3], ["office", 5, 8, 2, 2]]:
		p.add_room(m[0], Rect2i(m[1], m[2], m[3], m[4]))
	for c in [[1, 2, Dir.N], [2, 2, Dir.N], [5, 2, Dir.N], [6, 3, Dir.E], [6, 4, Dir.E], [10, 7, Dir.E], [10, 8, Dir.E], [1, 8, Dir.W], [1, 9, Dir.S]]:
		p.toggle_window(c[1] * 12 + c[0], c[2])
	p.set_entrance(6 * 12 + 9, Dir.N)
	g.editor.selected = 6
	g.editor.room_type = "bedroom"
	g.editor._update_buttons()
