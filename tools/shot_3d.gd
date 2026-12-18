## Скриншоты 3D-показа (P-08) в настоящем запуске:
##   xvfb-run -a -s "-screen 0 720x1280x24" godot --rendering-driver opengl3 --resolution 720x1280 -s tools/shot_3d.gd -- <папка> [заказ]
extends SceneTree

var g: Control
var out := "user://shots"
var order := 57
var t0 := 0
var step := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		order = int(a[1])
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(720, 1280)
	g = load("res://game/ui/game.tscn").instantiate()
	g.save_path = "user://shot3d_progress.json"
	g.win_delay = 0.0
	root.add_child(g)


func _process(_d: float) -> bool:
	step += 1
	if step == 5:
		g.set_lang("ru")
		g.load_order(order)
		g.coach.stop()
		var lv = g.lv
		for r in lv.rooms.size():
			var p: Dictionary = lv.solution[r]
			g.board.place(r, p["x"], p["y"], p["rot"])
	elif step == 10:
		g.open_3d()
		t0 = Time.get_ticks_msec()
	elif t0 > 0:
		var t := Time.get_ticks_msec() - t0
		if t > 1300 and not FileAccess.file_exists(out + "/3d_start.png"):
			root.get_texture().get_image().save_png(out + "/3d_start.png")
		if t > 4500:
			root.get_texture().get_image().save_png(out + "/3d_end.png")
			printerr("мешей: ", g.house3d.meshes)
			return true
	return false
