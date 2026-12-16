## Скриншоты экрана в настоящем запуске (не headless), для ревью и PR:
##   xvfb-run -s "-screen 0 720x1280x24" godot --rendering-driver opengl3 -s tools/screenshot.gd -- <папка>
## Сцены: урок 1 с наставником; заказ с карточкой нового условия; заказ в процессе
## с комнатой «в руке»; окно победы урока со статистикой; выбор главы;
## недовольный клиент (комната не влезла); квартира «ожила» до окна победы. Печатает рамку цели наставника.
extends SceneTree

var out_dir := "user://shots"
var g: Control
var frame := 0
var shots := 0
var _t_alive := 0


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
			g.picker_layer.visible = false
			g.load_order(57)
			g.coach.stop()
			# сломать желание: поставить комнату так, чтобы клиент возмутился
			var lv = g.lv
			for r in lv.rooms.size():
				var p: Dictionary = lv.solution[r]
				g.board.place(r, p["x"], p["y"], p["rot"])
				if r == 1:
					break
			var b = g.board
			var r2 := 2
			b._send_button(b.tray_slots[r2].get_center(), true)
			var m := InputEventMouseMotion.new()
			m.position = b.room_rect(0).get_center() + Vector2(0, b.cell * 0.5)
			m.button_mask = MOUSE_BUTTON_MASK_LEFT
			b._gui_input(m)
			b._send_button(m.position, false)
		50:
			_shot("6_unhappy")
			var lv = g.lv
			for r in lv.rooms.size():
				var p: Dictionary = lv.solution[r]
				if g.board.layout[r] == null:
					g.board.place(r, p["x"], p["y"], p["rot"])
			_t_alive = Time.get_ticks_msec()
		_:
			if _t_alive > 0 and Time.get_ticks_msec() - _t_alive > 3200:
				_shot("7_alive")
				g.win_layer.visible = false
				g.open_picker()
				_t_alive = -Time.get_ticks_msec()
			elif _t_alive < 0 and Time.get_ticks_msec() + _t_alive > 400:
				_shot("8_chapters_stars")
				return true
	return false


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	var path := "%s/%s.png" % [out_dir, name]
	img.save_png(path)
	shots += 1
	printerr("снимок: ", path, " ", img.get_size())
