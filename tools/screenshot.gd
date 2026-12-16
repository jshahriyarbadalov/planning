## Скриншоты экрана в настоящем запуске (не headless), для ревью и PR:
##   xvfb-run -s "-screen 0 720x1280x24" godot --rendering-driver opengl3 -s tools/screenshot.gd -- <папка>
## Сцены: урок 1 с наставником; заказ с карточкой нового условия; заказ в процессе
## с комнатой «в руке»; окно победы урока со статистикой; выбор главы. Печатает рамку цели наставника.
extends SceneTree

var out_dir := "user://shots"
var g: Control
var frame := 0
var shots := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = Vector2i(720, 1280)
	var save := "user://shot_progress.json"
	if FileAccess.file_exists(save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
	g = load("res://game/ui/game.tscn").instantiate()
	g.save_path = save
	root.add_child(g)


func _process(_delta: float) -> bool:
	frame += 1
	match frame:
		5:
			g.set_lang("ru")
		12:
			_shot("1_lesson_coach")
			g.skip_tutorial()
			g.load_order(23)  # первое «окно на солнце»
		20:
			printerr("цель карточки нового условия: ", g.coach.target)
			_shot("2_intro_card")
			g.coach.next()
			g.load_order(57)
		26:
			var lv = g.lv
			# две комнаты по решению, третья «в руке» над планом
			for r in mini(2, lv.rooms.size()):
				var p: Dictionary = lv.solution[r]
				g.board.place(r, p["x"], p["y"], p["rot"])
			var b = g.board
			var r := 2
			var from: Vector2 = b.tray_slots[r].get_center() if b.tray_slots.has(r) else b.room_rect(r).get_center()
			b._send_button(from, true)
			var m := InputEventMouseMotion.new()
			m.position = b.plan_rect().get_center()
			m.button_mask = MOUSE_BUTTON_MASK_LEFT
			b._gui_input(m)
		32:
			_shot("3_order_drag")
			g.board._press = false
			g.board._drag = false
			g.lesson = 0
			g.load_lesson(0)
			g.coach.stop()
			g.board.place(0, 0, 0, 0)
			g.board.place(1, 1, 0, 0)
		38:
			_shot("4_win")
			g.win_layer.visible = false
			g.open_picker()
		44:
			_shot("5_chapters")
			return true
	return false


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	var path := "%s/%s.png" % [out_dir, name]
	img.save_png(path)
	shots += 1
	printerr("снимок: ", path, " ", img.get_size())
