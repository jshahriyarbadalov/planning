extends "res://tests/test_case.gd"

## Тесты экрана headless: настоящие жесты (нажать → провести → отпустить), касания,
## отмена, победа, наставник, карточка нового условия, языки, прогресс.

const Texts = preload("res://game/ui/texts.gd")
const PlanLevel = preload("res://game/logic/plan_level.gd")
const SAVE := "user://test_progress_ui.json"
const Stars = preload("res://game/logic/stars.gd")


func _make(fresh: bool = true) -> Control:
	if fresh and FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var g: Control = load("res://game/ui/game.tscn").instantiate()
	g.save_path = SAVE
	g.win_delay = 0.0
	g.sound = false
	tree.root.add_child(g)
	if g.board == null:
		g._ready()
	g.set_anchors_preset(Control.PRESET_TOP_LEFT)
	g.size = Vector2(720, 1280)
	if fresh:
		g.set_lang("ru")
	_layout(g)
	return g


func _layout(g: Control) -> void:
	g.layout_layers()
	_sort(g)
	g.board.size = Vector2(688, 860)
	g.board._relayout()
	g.coach.retarget()


## Тесты идут до запуска дерева сцен: контейнеры не раскладываются. Поле получает
## размер как на телефоне 720×1280 вручную; рамку вокруг желаний проверяет запуск
## со скриншотом (tools/screenshot.gd).
func _sort(n: Node) -> void:
	if n is Container:
		n.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for c in n.get_children():
		_sort(c)


func _free(g: Control) -> void:
	tree.root.remove_child(g)
	g.free()


## Точка, отпустив в которой комнату r (хват за центр), получим левый верхний угол в клетке (x, y).
func _drop_point(b, r: int, x: int, y: int, rot: int) -> Vector2:
	var s: Vector2 = b._room_size(r, rot) * b.cell
	return b.origin + Vector2(x, y) * b.cell + s / 2.0 + Vector2(0, b.cell * 0.5)


func test_starts_with_lesson() -> bool:
	var g := _make()
	check_eq(g.mode, "lesson", "начинаем с обучения")
	check_eq(g.title.text, "Урок 1 из 5", "заголовок")
	check(g.coach.active(), "наставник показан")
	check_eq(g.coach.label.text, Texts.new("ru").t("tut_plan"), "первая карточка")
	check_eq(g.board.tray_slots.size(), 2, "в лотке 2 комнаты")
	_free(g)
	return ok()


func test_drag_from_tray_to_plan() -> bool:
	var g := _make()
	var b = g.board
	var from: Vector2 = b.tray_slots[0].get_center()
	b.gesture(from, _drop_point(b, 0, 0, 0, 0))
	check_eq(b.layout[0], {"x": 0, "y": 0, "rot": 0}, "прихожая встала в угол")
	check_eq(b.tray_slots.size(), 1, "в лотке осталась 1 комната")
	# мимо плана — комната остаётся в лотке
	b.gesture(b.tray_slots[1].get_center(), Vector2(5, 5))
	check(b.layout[1] == null, "отпущенная мимо осталась в лотке")
	# с плана мимо — возвращается в лоток
	b.gesture(b.room_rect(0).get_center(), Vector2(700, 1100))
	check(b.layout[0] == null, "унесённая с плана вернулась в лоток")
	_free(g)
	return ok()


func test_drag_on_occupied_is_refused() -> bool:
	var g := _make()
	var b = g.board
	check(b.place(1, 1, 0, 0), "гостиная справа")
	b.gesture(b.tray_slots[0].get_center(), _drop_point(b, 0, 1, 0, 0))
	check(b.layout[0] == null, "на занятое место не ставится")
	_free(g)
	return ok()


func test_tap_rotates() -> bool:
	var g := _make()
	g.load_lesson(1)
	_layout(g)
	var b = g.board
	check_eq(b.tray_rot[1], 0, "коридор в лотке стоит вертикально")
	b.tap(b.tray_slots[1].get_center())
	check_eq(b.tray_rot[1], 1, "касание в лотке поворачивает")
	b.gesture(b.tray_slots[1].get_center(), _drop_point(b, 1, 1, 0, 1))
	check_eq(b.layout[1], {"x": 1, "y": 0, "rot": 1}, "повёрнутый коридор встал")
	b.tap(b.room_rect(1).get_center())
	check_eq(b.layout[1]["rot"], 1, "на плане не поворачивается, если повёрнутый не влезает")
	_free(g)
	return ok()


func test_undo_and_reset() -> bool:
	var g := _make()
	var b = g.board
	check(b.place(0, 0, 0, 0), "поставили")
	check(b.place(1, 1, 0, 0), "поставили вторую")
	check(b.undo(), "отмена")
	check(b.layout[1] == null and b.layout[0] != null, "отменён последний ход")
	b.reset_all()
	check(b.layout[0] == null, "«Сначала» убирает всё")
	check(b.undo(), "и это отменяется")
	check(b.layout[0] != null, "вернулось")
	_free(g)
	return ok()


func test_lesson_win_flow() -> bool:
	var g := _make()
	g.coach.next()
	g.coach.next()  # третий шаг ждёт победы
	check(g.coach.waiting_win(), "шаг ждёт победы")
	check(not g.coach.next_btn.visible, "без кнопки «Дальше»")
	g.board.place(0, 0, 0, 0)
	g.board.place(1, 1, 0, 0)
	check(g.won, "победа")
	check(g.board.locked, "поле заблокировано")
	check(g.win_layer.visible, "окно победы")
	check_eq(g.win_label.text, "Урок пройден!", "текст победы")
	g.win_btn.pressed.emit()
	check_eq(g.idx, 1, "открылся урок 2")
	check(not g.win_layer.visible, "окно победы закрыто")
	_free(g)
	# прогресс сохранился
	var g2 := _make(false)
	check_eq(g2.mode, "lesson", "после перезапуска — обучение")
	check_eq(g2.idx, 1, "с урока 2")
	_free(g2)
	return ok()


func test_all_lessons_through_ui() -> bool:
	var g := _make()
	for i in g.lessons.size():
		check_eq(g.idx, i, "урок %d" % (i + 1))
		var lv = g.lv
		for r in lv.rooms.size():
			var p: Dictionary = lv.solution[r]
			check(g.board.place(r, p["x"], p["y"], p["rot"]), "урок %d: комната %d встала" % [i + 1, r])
		check(g.won, "урок %d выигран" % (i + 1))
		while g.coach.active():
			g.coach.next()
		check(g.win_layer.visible, "урок %d: окно победы" % (i + 1))
		g.win_btn.pressed.emit()
	check_eq(g.mode, "order", "после уроков — кампания")
	check_eq(g.title.text, "Заказ 1", "первый заказ")
	_free(g)
	return ok()


func test_wishes_update() -> bool:
	var g := _make()
	g.load_lesson(2)  # окно
	check(not g.wish_ok(0), "окна у кухни пока нет")
	check(g.board.place(1, 1, 0, 0), "кухня под окном")
	check(g.wish_ok(0), "желание выполнено")
	var dot = g.wishes_box.get_child(0).get_child(0)
	check(dot.ok, "кружок стал зелёным")
	_free(g)
	return ok()


func test_skip_and_intro_card() -> bool:
	var g := _make()
	g.skip_tutorial()
	check_eq(g.mode, "order", "обучение пропущено")
	check(not g.coach.active(), "у первого заказа нет карточки")
	g.load_order(3)  # №4 — первое «рядом с»
	_layout(g)
	check(g.coach.active(), "карточка нового условия")
	check_eq(g.coach.head.text, "Новое желание", "заголовок карточки")
	check_eq(g.coach.label.text, Texts.new("ru").t("intro_adjacent"), "текст карточки")
	check_eq(String(g.coach.steps[0]["target"]), "wishes", "подсвечиваются желания")
	_free(g)
	return ok()


func test_coach_targets() -> bool:
	var g := _make()
	for i in g.lessons.size():
		g.load_lesson(i)
		_layout(g)
		for st in g.lessons[i]["steps"]:
			if String(st["target"]) == "wishes":
				continue  # контейнер — см. комментарий к _sort
			var r: Rect2 = g.target_rect(String(st["target"]))
			check(r.size != Vector2.ZERO, "урок %d: цель %s найдена" % [i + 1, st["target"]])
	_free(g)
	return ok()


func test_language_switch() -> bool:
	var g := _make()
	g.set_lang("az")
	check_eq(g.title.text, "Dərs 1 / 5", "заголовок по-азербайджански")
	check_eq(g.undo_btn.text, "Geri al", "кнопка по-азербайджански")
	check_eq(g.lang_btn.text, "Dil: AZ", "кнопка языка в меню")
	g.cycle_lang()
	check_eq(g.tx.lang, "ru", "az → ru")
	g.cycle_lang()
	check_eq(g.undo_btn.text, "Undo", "ru → en")
	_free(g)
	return ok()


## Все подписи условий кампании и уроков — без пропущенных подстановок, на 3 языках.
func test_condition_texts_complete() -> bool:
	var g := _make()
	var all_levels: Array = g.orders.duplicate()
	for les in g.lessons:
		all_levels.append(les["level"])
	for lang in Texts.LANGS:
		var t = Texts.new(lang)
		for typ in PlanLevel.ROOM_TYPES:
			check(t.has("room_" + typ), "%s: нет названия %s" % [lang, typ])
		for d in all_levels:
			var lv = PlanLevel.from_dict(d)
			for c in lv.conditions:
				var s: String = t.condition(lv, c)
				check(not s.contains("{") and not s.begins_with("cond_"), "%s: «%s»" % [lang, s])
	_free(g)
	return ok()


## Окно победы показывает время, ходы и отмены; они сохраняются для проверки на телефоне.
func test_stats_on_win() -> bool:
	var g := _make()
	var b = g.board
	b.place(0, 0, 0, 0)
	b.place(1, 1, 0, 0)  # победа сразу — проверим отдельным уровнем ниже
	check(g.won, "победа")
	check_eq(g.last_stat["moves"], 2, "ходов")
	g.load_lesson(1)
	b.place(0, 0, 0, 0)
	b.reset_all()
	b.undo()
	b.place(1, 1, 0, 1)
	check(g.won, "победа в уроке 2")
	check_eq(g.last_stat["moves"], 2, "ходов в уроке 2")
	check_eq(g.last_stat["undos"], 1, "отмен")
	check_eq(g.last_stat["resets"], 1, "«Сначала»")
	check(g.win_stats.visible, "строка статистики видна")
	check(g.win_stats.text.contains("ходов 2") and g.win_stats.text.contains("отмен 1"), "текст: %s" % g.win_stats.text)
	check_eq(g.stats.size(), 2, "записей статистики")
	_free(g)
	var g2 := _make(false)
	check_eq(g2.stats.size(), 2, "статистика пережила перезапуск")
	_free(g2)
	return ok()


func test_chapter_picker() -> bool:
	var g := _make()
	g.order = 70  # построено 8 этажей
	check_eq(g.chapters_btn.text, "Дом", "кнопка дома")
	g.chapters_btn.pressed.emit()
	check(g.picker_layer.visible, "дом открыт")
	check_eq(g.picker_title.text, "Дом", "заголовок")
	g.building.size = Vector2(600, 860)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	ev.position = g.building.floor_rect(8).get_center()
	g.building._gui_input(ev)
	check(not g.picker_layer.visible, "дом закрылся")
	check_eq(g.mode, "order", "кампания")
	check_eq(g.title.text, "Заказ 71", "глава 8 начинается с заказа 71")
	g.chapters_btn.pressed.emit()
	g.picker_tutorial.pressed.emit()
	check_eq(g.mode, "lesson", "вернулись к обучению")
	check_eq(g.idx, 0, "с первого урока")
	_free(g)
	return ok()


## Клиент реагирует: выполнил желание — доволен, сломал — недоволен с фразой по типу желания.
func test_client_reactions() -> bool:
	var g := _make()
	var t = Texts.new("ru")
	g.load_lesson(2)  # кухне нужно окно
	var b = g.board
	b.place(1, 1, 0, 0)  # кухня под окном
	check_eq(g.face.mood, "happy", "желание выполнено — доволен")
	check(g.face.bubble_text != "", "говорит фразу")
	b.place(1, 1, 1, 0)  # сдвинули кухню вниз — окна нет
	check_eq(g.face.mood, "unhappy", "желание сломано — недоволен")
	check_eq(g.face.bubble_text, t.t("say_unhappy_window"), "фраза про окно")
	_free(g)
	return ok()


func test_refused_drop_makes_client_unhappy() -> bool:
	var g := _make()
	var b = g.board
	b.place(1, 1, 0, 0)
	b.gesture(b.tray_slots[0].get_center(), _drop_point(b, 0, 1, 0, 0))
	check(b.layout[0] == null, "не встала")
	check_eq(g.face.mood, "unhappy", "клиент недоволен")
	check_eq(g.face.bubble_text, Texts.new("ru").t("say_refused"), "«Туда не влезет!»")
	_free(g)
	return ok()


func test_win_comes_alive() -> bool:
	var g := _make()
	g.board.place(0, 0, 0, 0)
	g.board.place(1, 1, 0, 0)
	check(g.board.alive, "квартира ожила")
	check_eq(g.face.mood, "delighted", "клиент в восторге")
	check(g.face.bubble_text != "", "благодарит")
	_free(g)
	return ok()


## Фразы клиента на 3 языках для каждого типа условия; мебель для каждого типа комнаты; звуки не пустые.
func test_feedback_assets() -> bool:
	const Conditions = preload("res://game/logic/conditions.gd")
	const Board = preload("res://game/ui/board.gd")
	const Sfx = preload("res://game/ui/sfx.gd")
	for lang in Texts.LANGS:
		var t = Texts.new(lang)
		for typ in Conditions.ROOM_KEYS:
			check(t.has("say_unhappy_" + typ), "%s: нет фразы для %s" % [lang, typ])
		for k in ["say_refused", "say_reset", "say_happy_1", "say_happy_2", "say_happy_3", "say_win_1", "say_win_2", "say_win_3"]:
			check(t.has(k), "%s: нет %s" % [lang, k])
	for typ in PlanLevel.ROOM_TYPES:
		check(Board.FURNITURE.has(typ), "нет мебели для %s" % typ)
	for n in Sfx.NAMES:
		check(Sfx.get_stream(n).data.size() > 1000, "звук %s пустой" % n)
	return ok()


func test_client_look_depends_on_order() -> bool:
	var g := _make()
	var looks := {}
	for j in 12:
		g.load_order(j)
		looks["%s|%s|%s|%s" % [g.face.skin, g.face.hair, g.face.shirt, g.face.long_hair]] = true
	check(looks.size() >= 5, "у заказов разные клиенты (%d видов на 12 заказов)" % looks.size())
	_free(g)
	return ok()


## Звёзды: за минимум ходов — три; лучший результат не портится повтором; видны в выборе глав.
func test_stars_on_win_and_best() -> bool:
	var g := _make()
	g.skip_tutorial()
	var lv = g.lv
	for r in lv.rooms.size():
		var p: Dictionary = lv.solution[r]
		g.board.place(r, p["x"], p["y"], p["rot"])
	check(g.won, "заказ 1 выигран")
	check_eq(g.last_stat["stars"], 3, "ходов = комнат — три звезды")
	check(g.win_stars.visible and g.win_stars.shown == 3, "в окне три звезды")
	check(g.win_par.text.contains(str(lv.rooms.size())), "минимум ходов показан: %s" % g.win_par.text)
	# переиграть заказ 1 хуже — лучший результат остаётся
	g.load_order(0)
	var n: int = lv.rooms.size()
	for k in Stars.two_star_limit(n) + 1:
		g.board.place(0, lv.solution[0]["x"], lv.solution[0]["y"], lv.solution[0]["rot"])
		g.board.remove(0)
	for r in lv.rooms.size():
		var p: Dictionary = lv.solution[r]
		g.board.place(r, p["x"], p["y"], p["rot"])
	check(g.won, "выигран повторно")
	check_eq(g.last_stat["stars"], 1, "много ходов — одна звезда")
	check_eq(int(g.best_stars["0"]), 3, "лучший результат сохранён")
	g.open_picker()
	check_eq(g.building.floor_text(1), "3/30", "звёзды главы 1 на этаже дома")
	check(g.building.lit(0), "окно заказа 1 горит")
	_free(g)
	var g2 := _make(false)
	check_eq(int(g2.best_stars.get("0", 0)), 3, "звёзды пережили перезапуск")
	_free(g2)
	return ok()


func test_no_stars_in_lessons() -> bool:
	var g := _make()
	g.board.place(0, 0, 0, 0)
	g.board.place(1, 1, 0, 0)
	check(not g.win_stars.visible, "в уроках звёзд нет")
	_free(g)
	return ok()


## 3D по кнопке: до нажатия ни одного 3D-узла; после — дом построен; «Закрыть» — снова пусто.
func test_3d_only_on_button() -> bool:
	var g := _make()
	g.coach.stop()  # окно победы урока — после карточек наставника
	check(g.find_children("*", "Node3D", true, false).is_empty(), "до победы 3D нет")
	g.board.place(0, 0, 0, 0)
	g.board.place(1, 1, 0, 0)
	check(g.win_layer.visible and g.btn_3d.visible, "в окне победы есть кнопка 3D")
	check_eq(g.btn_3d.text, "3D", "подпись кнопки")
	check(g.find_children("*", "Node3D", true, false).is_empty(), "без нажатия 3D не загружается")
	g.btn_3d.pressed.emit()
	_ready_3d(g)
	check(g.house3d != null, "3D открыт")
	check(g.house3d.meshes > 10, "дом построен (%d мешей)" % g.house3d.meshes)
	check(not g.find_children("*", "MeshInstance3D", true, false).is_empty(), "есть 3D-меши")
	check(g.house3d.z_index > g.face.z_index, "3D поверх всего, кроме заставки")
	var h = g.house3d
	g.btn_3d.pressed.emit()
	check_eq(g.house3d, h, "повторное нажатие не создаёт второй дом")
	h.close_btn.pressed.emit()
	check(g.house3d == null, "закрыт")
	check(h.is_queued_for_deletion(), "освобождается")
	_free(g)
	return ok()


func test_3d_in_campaign_order() -> bool:
	var g := _make()
	g.load_order(57)
	var lv = g.lv
	for r in lv.rooms.size():
		var p: Dictionary = lv.solution[r]
		g.board.place(r, p["x"], p["y"], p["rot"])
	g.open_3d()
	_ready_3d(g)
	check(g.house3d != null and g.house3d.meshes > 30, "дом заказа 58 построен")
	g.house3d.close()
	_free(g)
	return ok()



## Вне запущенного дерева _ready не вызывается сам — как для экрана в _make.
func _ready_3d(g: Control) -> void:
	if g.house3d != null and g.house3d.vp == null:
		g.house3d._ready()


func _solve_by_hand(g: Control) -> void:
	var lv = g.lv
	for r in lv.rooms.size():
		var p: Dictionary = lv.solution[r]
		g.board.place(r, p["x"], p["y"], p["rot"])


## Монеты: 10 за звезду; повтор без улучшения не даёт ничего; сохраняются.
func test_coins_for_stars() -> bool:
	var g := _make()
	g.skip_tutorial()
	check_eq(g.coins, 0, "старт без монет")
	_solve_by_hand(g)
	check_eq(g.last_stat["stars"], 3, "три звезды")
	check_eq(g.coins, 30, "30 монет")
	check(g.win_coins.visible and g.win_coins.text == "+30 монет", "в окне победы: %s" % g.win_coins.text)
	check_eq(g.coins_lbl.text, "30", "счётчик наверху")
	g.load_order(0)
	_solve_by_hand(g)
	check_eq(g.coins, 30, "повтор без улучшения — без монет")
	check(not g.win_coins.visible, "строки «+монет» нет")
	_free(g)
	var g2 := _make(false)
	check_eq(g2.coins, 30, "монеты пережили перезапуск")
	_free(g2)
	return ok()


func test_hint_tip_and_master_move() -> bool:
	var g := _make()
	g.skip_tutorial()
	check(g.hint_btn.visible, "в заказе есть «Подсказка»")
	check_eq(g.hint_btn.text, "Подсказка", "подпись")
	g.hint_btn.pressed.emit()
	check(g.coach.active(), "карточка совета")
	check_eq(g.coach.head.text, "Совет мастера", "заголовок")
	check(g.coach.label.text.begins_with("Начни с комнаты"), "совет: %s" % g.coach.label.text)
	check(g.coach.action_btn.visible and g.coach.action_btn.disabled, "ход мастера виден, но без монет недоступен")
	g.coach.stop()
	g.coins = 100
	g.hint_btn.pressed.emit()
	check(not g.coach.action_btn.disabled, "с монетами — доступен")
	check_eq(g.coach.action_btn.text, "Ход мастера · 30", "цена на кнопке")
	g.coach.action_btn.pressed.emit()
	check_eq(g.coins, 70, "списано 30")
	check(not g.coach.active(), "карточка закрылась")
	check(g.hinted, "заказ с подсказкой")
	var placed: int = g.board.layout.filter(func(p): return p != null).size()
	check_eq(placed, 1, "мастер поставил одну комнату")
	# дорешать — звёзд не больше двух
	_solve_by_hand(g)
	check(g.won, "решено")
	check(g.last_stat["stars"] <= 2, "с подсказкой максимум 2 звезды")
	check(g.win_par.text.contains("максимум 2 звезды"), "это написано: %s" % g.win_par.text)
	_free(g)
	return ok()


func test_hint_wrong_room() -> bool:
	var g := _make()
	g.skip_tutorial()
	var lv = g.lv
	# поставить первую комнату волны не туда
	var Hints = preload("res://game/logic/hints.gd")
	var r: int = Hints.order(lv)[0]
	var done := false
	for y in lv.h:
		for x in lv.w:
			if not done and not (x == lv.solution[r]["x"] and y == lv.solution[r]["y"]) and g.board.place(r, x, y, 0):
				done = true
	check(done, "комната стоит не на месте")
	g.hint_btn.pressed.emit()
	check(g.coach.label.text.ends_with("стоит не на своём месте."), "совет: %s" % g.coach.label.text)
	check_eq(String(g.coach.steps[0]["target"]), "room:%d" % r, "рамка у этой комнаты")
	_free(g)
	return ok()


func test_no_hint_in_lessons() -> bool:
	var g := _make()
	check(not g.hint_btn.visible, "в уроках подсказку даёт наставник")
	_free(g)
	return ok()



## Лицо клиента поднято (z_index) ради облачка — всё, что открывается поверх, должно быть выше.
func test_overlays_above_face() -> bool:
	var g := _make()
	for layer in [g.coach, g.win_layer, g.picker_layer]:
		check(layer.z_index > g.face.z_index, "%s выше лица клиента" % layer.get_class())
	_free(g)
	return ok()


## Клиент передумал: решил видимое, но не скрытое — клиент добавляет желание,
## заказ продолжается; первый раз — объяснение; норма ходов растёт; дорешал — победа.
func test_client_changes_mind() -> bool:
	var TT = preload("res://tests/test_twist.gd")
	var g := _make()
	g.skip_tutorial()
	var j: int = TT.first_twist()
	g.load_order(j)
	var lv = g.lv
	var n: int = lv.conditions.size()
	check(not g.hint_btn.disabled, "заказ загружен")
	var miss: Array = TT.phase1_miss(lv)
	for r in miss.size():
		g.board.place(r, miss[r]["x"], miss[r]["y"], miss[r]["rot"])
	check(not g.won, "не победа — клиент передумал")
	check(g.lv.twist.is_empty(), "скрытое желание добавлено")
	check_eq(g.lv.conditions.size(), n + 1, "желаний стало больше")
	check_eq(g.new_wishes, [n], "отмечено новое")
	check(not g.wish_ok(n), "новое желание не выполнено")
	check_eq(g.face.mood, "thinking", "клиент задумался")
	check_eq(g.face.bubble_text, "Ой… я передумал!", "фраза")
	var row: HBoxContainer = g.wishes_box.get_child(n)
	check((row.get_child(1) as Label).text.begins_with("Новое: "), "строка помечена")
	check(g.twist_extra >= 2, "норма выросла: +%d" % g.twist_extra)
	check(g.coach.active() and g.coach.head.text == "Клиент передумал", "объяснение в первый раз")
	check(g.twist_seen, "запомнили, что объяснили")
	g.coach.stop()
	# дорешать: снять всё не на месте и поставить по решению
	for r in lv.rooms.size():
		g.board.remove(r)
	_solve_by_hand(g)
	check(g.won, "решено с новым желанием")
	check_eq(int(g.last_stat["par"]), lv.rooms.size() + g.twist_extra, "норма в статистике")
	check(g.win_par.text.contains("передумал: +%d" % g.twist_extra), "в окне: %s" % g.win_par.text)
	# второй раз объяснения нет
	g.load_order(j)
	for r in miss.size():
		g.board.place(r, miss[r]["x"], miss[r]["y"], miss[r]["rot"])
	check(not g.coach.active(), "второй раз без объяснения")
	check(not g.won, "но клиент снова передумал")
	_free(g)
	return ok()


## Повезло: сразу поставил так, что и скрытое желание выполнено, — победа без твиста.
func test_client_twist_lucky() -> bool:
	var TT = preload("res://tests/test_twist.gd")
	var g := _make()
	g.skip_tutorial()
	g.load_order(TT.first_twist())
	_solve_by_hand(g)
	check(g.won, "победа сразу")
	check_eq(g.twist_extra, 0, "норма без добавки")
	check_eq(g.last_stat["stars"], 3, "три звезды")
	_free(g)
	return ok()



## Дом: окна сданных заказов горят, этажи — по прогрессу; сдан босс главы — этаж
## заселён, после «Дальше» показываем дом с праздником, следующий заказ уже загружен.
func test_house_floor_moved_in() -> bool:
	var g := _make()
	g.skip_tutorial()
	check_eq(g.building.built(), 1, "в начале строится первый этаж")
	check(not g.building.lit(0), "окна тёмные")
	for j in 9:
		g.best_stars[str(j)] = 3
	g.order = 9
	g.load_order(9)
	_solve_by_hand(g)
	check(g.won, "босс главы сдан")
	check_eq(g.pending_floor, 1, "этаж 1 заселён")
	g.win_btn.pressed.emit()
	check(g.picker_layer.visible, "показан дом")
	check_eq(g.picker_title.text, "Этаж 1 заселён!", "заголовок праздника")
	check_eq(g.building.celebrate_floor, 1, "праздник на 1-м этаже")
	check_eq(g.building.built(), 2, "началась стройка 2-го этажа")
	check(g.building.lit(9), "окно босса горит")
	check_eq(g.building.current, 10, "рамка у следующего заказа")
	check_eq(g.building.seeds.size(), g.orders.size(), "жильцы для всех квартир")
	check_eq(g.idx, 10, "следующий заказ уже загружен")
	g.picker_close.pressed.emit()
	check(not g.picker_layer.visible, "дом закрыт — играем дальше")
	# повторная сдача босса — без праздника
	g.load_order(9)
	_solve_by_hand(g)
	check_eq(g.pending_floor, 0, "повтор — этаж уже заселён")
	_free(g)
	return ok()


## Начальное меню: кнопки ведут куда надо; из «Дома» и «Своего проекта» —
## обратно в меню; «Меню» в игре; звук сохраняется; «Назад» — по слоям.
func test_main_menu() -> bool:
	var g := _make()
	g.order = 10  # 1-й этаж заселён: открыты 2-й этаж и «Свой проект»
	g.show_menu()
	check(g.menu_layer.visible, "меню открыто")
	check(g.menu_layer.z_index > g.picker_layer.z_index, "меню поверх окон игры")
	check_eq(g.menu_title.text, "Планировка", "название")
	g.order = 0
	g._update_menu_texts()
	check_eq(g.menu_play.text, "Играть", "новичку — «Играть»")
	g.order = 10
	check_eq(g.menu_face.bubble_text, "Здравствуйте, мастер!", "клиент здоровается")
	g.menu_house.pressed.emit()
	check(not g.menu_layer.visible and g.picker_layer.visible, "дом открыт из меню")
	g.picker_close.pressed.emit()
	check(g.menu_layer.visible, "закрыли дом — снова меню")
	g.menu_project.pressed.emit()
	check(g.editor != null and not g.menu_layer.visible, "свой проект из меню")
	g.back()
	check(g.editor == null and g.menu_layer.visible, "«Назад» из проекта — в меню")
	g.menu_play.pressed.emit()
	check(not g.menu_layer.visible, "играем")
	check_eq(g.menu_btn.text, "Меню", "кнопка меню в игре")
	g.menu_btn.pressed.emit()
	check(g.menu_layer.visible, "меню из игры")
	g.menu_house.pressed.emit()
	g.building.size = Vector2(600, 860)
	g.pick_chapter(2)
	check(not g.menu_layer.visible and not g.picker_layer.visible, "выбрали главу — играем, не в меню")
	check_eq(g.title.text, "Заказ 11", "глава 2")
	g.lesson = 1  # прошёл первый урок
	g.back()
	check(g.menu_layer.visible, "«Назад» в игре — меню")
	check_eq(g.menu_play.text, "Продолжить", "есть прогресс — «Продолжить»")
	g.sound = true  # в тестах звук выключен заранее
	g._update_menu_texts()
	check_eq(g.sound_btn.text, "Звук: вкл", "звук включён")
	g.sound_btn.pressed.emit()
	check(not g.sound, "звук выключен")
	check_eq(g.sound_btn.text, "Звук: выкл", "подпись")
	g.menu_tutorial.pressed.emit()
	check_eq(g.mode, "lesson", "обучение")
	_free(g)
	var g2 := _make(false)
	check(not g2.sound, "звук выключен и после перезапуска")
	_free(g2)
	return ok()



## Название игры на трёх языках; длинное азербайджанское влезает в меню.
func test_game_title_langs() -> bool:
	var g := _make()
	g.show_menu()
	var want := {"ru": "Планировка", "en": "Floor Plan", "az": "Layihələndirmə"}
	for l in want:
		g.set_lang(l)
		check_eq(g.menu_title.text, want[l], "название: " + l)
		var fs: int = g.menu_title.get_theme_font_size("font_size")
		var w: float = g.menu_title.get_theme_font("font").get_string_size(g.menu_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		check(w <= 600.0, "%s: влезает (%d px, шрифт %d)" % [l, int(w), fs])
	_free(g)
	return ok()


## Все звуки, которые зовёт игра, существуют (в тестах звук выключен — иначе не видно).
func test_sound_names_exist() -> bool:
	const Sfx = preload("res://game/ui/sfx.gd")
	var src := FileAccess.get_file_as_string("res://game/ui/game.gd")
	var re := RegEx.create_from_string('play\\("([a-z_]+)"')
	var seen := {}
	for m in re.search_all(src):
		seen[m.get_string(1)] = true
	check(seen.size() >= 5, "нашли вызовы звуков: %d" % seen.size())
	for n in seen:
		check(Sfx.NAMES.has(n), "звук «%s» есть в Sfx" % n)
	return ok()


## Релиз: этажи открываются по прогрессу, «Свой проект» — после 1-го этажа.
func test_floors_and_project_unlock() -> bool:
	var g := _make()
	g.skip_tutorial()
	g.open_picker()
	check(g.floor_open(1) and not g.floor_open(2), "в начале открыт только 1-й этаж")
	check(g.picker_project.disabled, "«Свой проект» закрыт")
	check_eq(g.picker_project.text, "Свой проект · после 1-го этажа", "с пояснением")
	g.pick_chapter(3)
	check(g.picker_layer.visible, "на чертёж нельзя — дом остаётся")
	check_eq(g.building.refused_floor, 3, "этаж мигает")
	check(g.picker_sub.text.begins_with("Этаж 3 ещё строится"), "пояснение")
	g.open_project()
	check(g.editor == null, "закрытый проект не открывается")
	g.best_stars["0"] = 3
	g.best_stars["1"] = 2
	g.order = 2
	g.pick_chapter(1)
	check_eq(g.idx, 2, "этаж открывается на первом несданном заказе")
	g.order = 10
	g.open_picker(1)
	check(g.floor_open(2) and not g.floor_open(3), "заселили 1-й — открыт 2-й")
	check(not g.picker_project.disabled, "«Свой проект» открыт")
	check(g.picker_sub.text.contains("Свой проект"), "сказали об этом на празднике")
	g.order = 200
	check(g.floor_open(20), "в конце открыт весь дом")
	_free(g)
	return ok()
