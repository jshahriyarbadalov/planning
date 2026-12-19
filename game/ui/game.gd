## Экран игры: заголовок, желания клиента, поле, кнопки, наставник, окно победы.
## Порядок игры: 5 уроков обучения → кампания (levels/packs/campaign_v0.json).
## Прогресс и язык хранятся в save_path. docs/GAME_DESIGN.md, разделы 1, 5.
extends Control

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const JsonIo = preload("res://addons/master_core/level/json_io.gd")
const Texts = preload("res://game/ui/texts.gd")
const BoardScript = preload("res://game/ui/board.gd")
const CoachScript = preload("res://game/ui/coach.gd")
const FaceScript = preload("res://game/ui/client_face.gd")
const Sfx = preload("res://game/ui/sfx.gd")
const Stars = preload("res://game/logic/stars.gd")
const StudioIntro = preload("res://game/ui/studio_intro.gd")
const House3D = preload("res://game/ui/house3d.gd")
const Hints = preload("res://game/logic/hints.gd")
const Twist = preload("res://game/logic/twist.gd")
const BuildingScript = preload("res://game/ui/building.gd")
const ProjectEditor = preload("res://game/ui/editor.gd")

const MASTER_MOVE_COST := 30
const COINS_PER_STAR := 10

const LESSONS := "res://levels/tutorial/lessons.json"
const CAMPAIGN := "res://levels/packs/campaign_v0.json"
const BG := Color("#142A40")
const PANEL := Color("#1C3653")
const MUTED := Color("#9FB6CC")
const GOLD := Color("#F2B544")
const OK := Color("#6BD49A")

var save_path := "user://progress.json"
var win_delay := 1.6       ## пауза между победой и окном: квартира «оживает» (в тестах 0)
var sound := true
var haptics := true
var tx
var lessons: Array = []
var orders: Array = []
var lesson := 0            ## пройдено уроков
var order := 0             ## пройдено заказов
var mode := ""             ## "lesson", "order", "done"
var idx := 0               ## номер текущего урока или заказа
var lv
var won := false
var last_eval := {}
var stats: Array = []      ## по пройденным уровням: время, ходы, отмены — для проверки на телефоне
var best_stars := {}       ## номер заказа (строкой) → лучшие звёзды
var coins := 0
var hinted := false        ## в этом заказе был «Ход мастера» — максимум 2 звезды
var twist_extra := 0       ## клиент передумал: на столько комнат выросла норма ходов
var new_wishes: Array = [] ## номера желаний, которые клиент добавил в этом заказе
var twist_seen := false    ## объяснение «клиент передумал» уже показано
var last_stat := {}
var _level_start := 0
var _players: Array = []
var _next_player := 0
var _say_k := 0

var title: Label
var subtitle: Label
var lang_btn: Button       ## в начальном меню
var menu_btn: Button       ## «Меню» в верхней панели
var menu_layer: Control    ## начальное меню (P-14)
var menu_play: Button
var menu_house: Button
var menu_project: Button
var menu_tutorial: Button
var sound_btn: Button
var menu_brand: Label
var menu_title: Label
var menu_tag: Label
var menu_progress: Label
var menu_face
var menu_art: Control
var menu_return := false   ## «Дом» или «Свой проект» открыты из меню — закрыли, вернуться в меню
var chapters_btn: Button
var coins_lbl: Label
var hint_btn: Button
var win_coins: Label
var picker_layer: CenterContainer
var building                ## дом: этаж — глава, окно — заказ (P-12)
var picker_title: Label
var picker_sub: Label
var pending_floor := 0      ## этаж заселён — показать дом после «Дальше»
var picker_tutorial: Button
var picker_project: Button
var editor = null           ## «Свой проект» (P-13), создаётся по кнопке
var project_path := "user://projects.json"
var picker_close: Button
var wishes_box: VBoxContainer
var face
var board
var undo_btn: Button
var reset_btn: Button
var coach
var win_layer: VBoxContainer
var win_label: Label
var win_stats: Label
var win_stars
var win_par: Label
var win_btn: Button
var btn_3d: Button
var house3d = null        ## 3D-показ: создаётся только по кнопке «3D»


func _ready() -> void:
	if board != null:
		return
	tx = Texts.new(Texts.device_lang())
	_build()
	_load_data()
	_load_progress()
	start_current()
	# Заставка студии — только при настоящем запуске игры. Тесты и tools/screenshot.gd
	# кладут сцену в дерево сами (current_scene у них пустой) и заставку не ждут.
	if is_inside_tree() and get_tree().current_scene == self:
		show_menu()
		show_intro()


## Заставка «Active Dream Studio» поверх всего. Касание пропускает.
func show_intro() -> Control:
	var intro: Control = StudioIntro.new()
	intro.z_index = 100  # выше лица клиента (у него z_index 10 ради облачка)
	add_child(intro)
	layout_layers()  # слой на весь экран сразу, не дожидаясь изменения размера
	return intro


# ---------- построение ----------

func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var top := HBoxContainer.new()
	col.add_child(top)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(titles)
	title = _label(34, Color.WHITE)
	titles.add_child(title)
	subtitle = _label(22, MUTED)
	titles.add_child(subtitle)
	var coin_box := HBoxContainer.new()
	coin_box.add_theme_constant_override("separation", 6)
	top.add_child(coin_box)
	var coin := Coin.new()
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_box.add_child(coin)
	coins_lbl = _label(26, GOLD)
	coins_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_box.add_child(coins_lbl)
	chapters_btn = Button.new()
	chapters_btn.custom_minimum_size = Vector2(120, 64)
	chapters_btn.add_theme_font_size_override("font_size", 22)
	chapters_btn.pressed.connect(open_picker)
	top.add_child(chapters_btn)
	menu_btn = Button.new()
	menu_btn.custom_minimum_size = Vector2(110, 64)
	menu_btn.add_theme_font_size_override("font_size", 22)
	menu_btn.pressed.connect(show_menu)
	top.add_child(menu_btn)

	var wp := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.set_corner_radius_all(16)
	sb.set_content_margin_all(14)
	wp.add_theme_stylebox_override("panel", sb)
	col.add_child(wp)
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 14)
	wp.add_child(wrow)
	face = FaceScript.new()
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	wrow.add_child(face)
	wishes_box = VBoxContainer.new()
	wishes_box.add_theme_constant_override("separation", 6)
	wishes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrow.add_child(wishes_box)

	board = BoardScript.new()
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.changed.connect(_on_board_changed)
	board.placed.connect(_on_placed)
	board.refused.connect(_on_refused)
	board.picked.connect(func(): play("pick"))
	col.add_child(board)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	col.add_child(bottom)
	undo_btn = _button(bottom, func():
		if board.undo():
			play("undo"))
	reset_btn = _button(bottom, func():
		if board.rooms_left() < board.layout.size():
			board.reset_all()
			say("unhappy", "say_reset"))
	hint_btn = _button(bottom, show_hint)
	for k in 4:
		var pl := AudioStreamPlayer.new()
		add_child(pl)
		_players.append(pl)

	coach = CoachScript.new()
	coach.z_index = 20  # выше лица клиента (z_index 10 ради облачка)
	coach.tx = tx
	coach.target_fn = target_rect
	coach.finished.connect(_on_coach_finished)
	coach.skipped.connect(skip_tutorial)
	coach.action.connect(master_move)
	add_child(coach)

	# окно победы — внизу, поверх лотка: ожившая квартира остаётся на виду
	win_layer = VBoxContainer.new()
	win_layer.z_index = 20  # выше лица клиента
	win_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(win_layer)
	var wgap := Control.new()
	wgap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wgap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win_layer.add_child(wgap)
	var wcenter := CenterContainer.new()
	win_layer.add_child(wcenter)
	var wbottom := Control.new()
	wbottom.custom_minimum_size = Vector2(0, 110)
	wbottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win_layer.add_child(wbottom)
	var wpanel := PanelContainer.new()
	var wsb := StyleBoxFlat.new()
	wsb.bg_color = Color("#0B1B2B")
	wsb.border_color = GOLD
	wsb.set_border_width_all(3)
	wsb.set_corner_radius_all(22)
	wsb.set_content_margin_all(32)
	wpanel.add_theme_stylebox_override("panel", wsb)
	wcenter.add_child(wpanel)
	var wbox := VBoxContainer.new()
	wbox.add_theme_constant_override("separation", 24)
	wpanel.add_child(wbox)
	win_label = _label(40, GOLD)
	win_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wbox.add_child(win_label)
	win_stars = StarRow.new()
	win_stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	win_stars.star.connect(func(): play("star", 1.0 + 0.12 * win_stars.shown))
	win_stars.visible = false
	wbox.add_child(win_stars)
	win_stats = _label(24, MUTED)
	win_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wbox.add_child(win_stats)
	win_par = _label(20, MUTED)
	win_par.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wbox.add_child(win_par)
	win_coins = _label(26, GOLD)
	win_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wbox.add_child(win_coins)
	var wbtns := HBoxContainer.new()
	wbtns.add_theme_constant_override("separation", 14)
	wbox.add_child(wbtns)
	btn_3d = Button.new()
	btn_3d.custom_minimum_size = Vector2(120, 80)
	btn_3d.add_theme_font_size_override("font_size", 30)
	btn_3d.pressed.connect(open_3d)
	wbtns.add_child(btn_3d)
	win_btn = Button.new()
	win_btn.custom_minimum_size = Vector2(320, 80)
	win_btn.add_theme_font_size_override("font_size", 30)
	win_btn.pressed.connect(_on_next)
	wbtns.add_child(win_btn)
	win_layer.visible = false
	_build_picker()
	_build_menu()
	resized.connect(layout_layers)
	layout_layers()


## Слои (фон, содержимое, наставник, окно победы) — на весь экран.
func layout_layers() -> void:
	for c in get_children():
		if c is Control:
			c.position = Vector2.ZERO
			c.size = size


## Выбор главы — это дом (P-12). Открыты построенные этажи: пройденные главы и
## текущая (P-17); выше — чертёж, туда нельзя.
func _build_picker() -> void:
	picker_layer = CenterContainer.new()
	picker_layer.z_index = 20  # выше лица клиента
	picker_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(picker_layer)
	var pp := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0B1B2B")
	sb.border_color = GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(22)
	sb.set_content_margin_all(18)
	pp.add_theme_stylebox_override("panel", sb)
	picker_layer.add_child(pp)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	pp.add_child(box)
	picker_title = _label(32, GOLD)
	box.add_child(picker_title)
	picker_sub = _label(20, MUTED)
	picker_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	picker_sub.custom_minimum_size = Vector2(600, 0)
	box.add_child(picker_sub)
	building = BuildingScript.new()
	building.floor_picked.connect(pick_chapter)
	box.add_child(building)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	picker_project = _button(row, open_project)
	picker_project.custom_minimum_size = Vector2(0, 64)
	picker_tutorial = _button(row, pick_tutorial)
	picker_tutorial.custom_minimum_size = Vector2(0, 64)
	picker_close = Button.new()
	picker_close.flat = true
	picker_close.custom_minimum_size = Vector2(0, 56)
	picker_close.add_theme_font_size_override("font_size", 24)
	picker_close.pressed.connect(close_picker)
	box.add_child(picker_close)
	picker_layer.visible = false


## Дом: этаж — глава, окно — заказ. celebrate — номер только что заселённого этажа.
func open_picker(celebrate: int = 0) -> void:
	var seeds := []
	for j in orders.size():
		seeds.append(int(orders[j].get("seed", 0)) + j * 131)
	building.setup(best_stars, order, idx if mode == "order" else -1, seeds, celebrate)
	if celebrate > 0:
		picker_title.text = tx.t("ui_floor_done", {"n": celebrate})
		play("win")
	else:
		picker_title.text = tx.t("ui_house")
	picker_sub.text = tx.t("ui_project_unlocked") if celebrate == 1 else tx.t("ui_pick_chapter")
	_update_project_buttons()
	picker_tutorial.text = tx.t("ui_tutorial")
	picker_close.text = tx.t("ui_close")
	picker_layer.visible = true


## Сумма лучших звёзд за 10 заказов главы.
func chapter_stars(ch: int) -> int:
	var n := 0
	for j in range((ch - 1) * 10, ch * 10):
		n += int(best_stars.get(str(j), 0))
	return n


## Этаж открыт: построен — пройденные главы и текущая.
func floor_open(ch: int) -> bool:
	return ch >= 1 and ch <= mini(order / 10 + 1, 20)


## «Свой проект» — награда за заселённый 1-й этаж.
func project_open() -> bool:
	return order >= 10


func pick_chapter(ch: int) -> void:
	if orders.is_empty():
		return
	if not floor_open(ch):
		building.refuse(ch)
		picker_sub.text = tx.t("ui_floor_locked", {"n": ch})
		play("unhappy", 1.2)
		return
	picker_layer.visible = false
	menu_return = false
	# первый несданный заказ этажа (не дальше пройденного); всё сдано — с начала
	var j := (ch - 1) * 10
	for k in range((ch - 1) * 10, mini(ch * 10, orders.size())):
		if not best_stars.has(str(k)) and k <= order:
			j = k
			break
	load_order(clampi(j, 0, orders.size() - 1))


## «Свой проект»: редактор макета поверх игры; 3D — тем же показом.
func open_project() -> void:
	if editor != null or not project_open():
		return
	picker_layer.visible = false
	editor = ProjectEditor.new()
	editor.setup(tx, project_path)
	editor.z_index = 40
	editor.closed.connect(_on_editor_closed)
	editor.show_3d.connect(open_3d_for)
	add_child(editor)


func _on_editor_closed() -> void:
	editor = null
	if menu_return:
		show_menu()


func close_picker() -> void:
	picker_layer.visible = false
	if menu_return:
		show_menu()


func pick_tutorial() -> void:
	picker_layer.visible = false
	load_lesson(0)


func _label(fs: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l


func _button(parent: Control, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 72)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


# ---------- данные и прогресс ----------

func _load_data() -> void:
	var d = JsonIo.read(LESSONS)
	lessons = d["lessons"] if d is Dictionary else []
	var c = JsonIo.read(CAMPAIGN)
	orders = c["levels"] if c is Dictionary else []


func _load_progress() -> void:
	var p = JsonIo.read(save_path) if FileAccess.file_exists(save_path) else null
	if p is Dictionary:
		lesson = int(p.get("lesson", 0))
		order = int(p.get("order", 0))
		if p.has("lang"):
			tx.set_lang(String(p["lang"]))
		if p.get("stats") is Array:
			stats = p["stats"]
		if p.get("stars") is Dictionary:
			best_stars = p["stars"]
		coins = int(p.get("coins", 0))
		twist_seen = bool(p.get("twist_seen", false))
		if p.has("sound"):
			sound = bool(p["sound"])


func save_progress() -> void:
	JsonIo.write(save_path, {"lesson": lesson, "order": order, "lang": tx.lang, "stats": stats, "stars": best_stars, "coins": coins, "twist_seen": twist_seen, "sound": sound})


# ---------- ход игры ----------

func start_current() -> void:
	if lesson < lessons.size():
		load_lesson(lesson)
	elif order < orders.size():
		load_order(order)
	else:
		mode = "done"
		coach.stop()
		win_label.text = tx.t("ui_all_done")
		win_stats.visible = false
		win_stars.visible = false
		win_par.visible = false
		win_coins.visible = false
		win_btn.visible = false
		btn_3d.visible = false
		win_layer.visible = true


func load_lesson(i: int) -> void:
	mode = "lesson"
	idx = i
	_load_level(lessons[i]["level"])
	coach.start(lessons[i]["steps"], true)


func load_order(j: int) -> void:
	mode = "order"
	idx = j
	_load_level(orders[j])
	var intro := String(lv.meta.get("intro", ""))
	if intro != "":
		coach.start([{"target": "wishes", "text": "intro_" + intro}], false, tx.t("ui_new_wish"))
	else:
		coach.stop()


func _load_level(d: Dictionary) -> void:
	lv = PlanLevel.from_dict(d)
	won = false
	win_layer.visible = false
	win_btn.visible = true
	board.setup(lv, tx)
	hinted = false
	twist_extra = 0
	new_wishes = []
	face.set_client(int(lv.seed_value) + idx * 131)
	_level_start = Time.get_ticks_msec()
	_update_texts()
	_refresh()
	face.set_base(_base_mood())


func _on_board_changed() -> void:
	var before: Array = last_eval.get("conds", [])
	_refresh()
	if last_eval.get("win", false) and not won:
		if not lv.twist.is_empty():
			_on_twist()
		else:
			_on_win()
		return
	# реакция клиента: что изменилось в желаниях после этого хода
	var now: Array = last_eval["conds"]
	var broken := -1
	var gained := false
	for k in mini(before.size(), now.size()):
		if before[k] and not now[k] and broken < 0:
			broken = k
		if not before[k] and now[k]:
			gained = true
	if broken >= 0:
		say("unhappy", "say_unhappy_" + String(lv.conditions[broken]["type"]))
		play("unhappy")
	elif gained:
		_say_k += 1
		say("happy", "say_happy_%d" % (_say_k % 3 + 1))
		play("wish")
	face.set_base(_base_mood())


## Клиент передумал: видимые желания выполнены — он добавляет скрытые.
## Норма ходов растёт на число комнат, которые придётся переставить.
func _on_twist() -> void:
	twist_extra = Twist.extra_moves(Twist.rework(lv, board.layout))
	new_wishes = Twist.apply(lv)
	_refresh()
	if last_eval.get("win", false):
		# повезло: новое желание уже выполнено
		twist_extra = 0
		say("happy", "say_twist_lucky")
		_on_win()
		return
	face.react("thinking", tx.t("say_twist"), 2.6)
	face.set_base("neutral")
	play("twist")
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(25)
	if not twist_seen:
		twist_seen = true
		save_progress()
		coach.start([{"target": "wishes", "text": "twist_intro"}], false, tx.t("ui_twist"))


func _base_mood() -> String:
	var conds: Array = last_eval.get("conds", [])
	if not conds.is_empty() and conds.all(func(v): return v):
		return "happy"
	return "neutral"


func _on_placed(r: int) -> void:
	var room: Dictionary = lv.rooms[r]
	var area: int = int(room["w"]) * int(room["h"])
	play("snap", clampf(1.45 - area * 0.06, 0.7, 1.45))
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(12)


func _on_refused() -> void:
	say("unhappy", "say_refused")
	play("unhappy", 1.2)
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(40)


## Реакция клиента с фразой (ключ текста).
func say(mood: String, key: String) -> void:
	face.react(mood, tx.t(key))


func play(name: String, pitch: float = 1.0) -> void:
	if not sound or _players.is_empty():
		return
	var pl: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	pl.stream = Sfx.get_stream(name)
	pl.pitch_scale = pitch
	pl.play()


func _refresh() -> void:
	last_eval = Conditions.evaluate(lv, board.layout)
	for ch in wishes_box.get_children():
		wishes_box.remove_child(ch)
		ch.queue_free()
	if lv.conditions.is_empty():
		var l := _label(24, MUTED)
		l.text = tx.t("ui_no_wishes")
		wishes_box.add_child(l)
		return
	var boss: bool = lv.conditions.any(func(c): return c.has("client"))
	for k in lv.conditions.size():
		var c: Dictionary = lv.conditions[k]
		var ok: bool = last_eval["conds"][k]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var dot := Dot.new()
		dot.ok = ok
		row.add_child(dot)
		var l := _label(24, OK if ok else Color.WHITE)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var s: String = tx.condition(lv, c)
		if boss:
			s = tx.t("ui_client", {"n": int(c["client"]) + 1}) + ": " + s
		if new_wishes.has(k):
			s = tx.t("ui_twist_tag") + ": " + s
			if not ok:
				l.add_theme_color_override("font_color", GOLD)
		l.text = s
		row.add_child(l)
		wishes_box.add_child(row)


## Желание k выполнено при текущей раскладке.
func wish_ok(k: int) -> bool:
	return last_eval["conds"][k]


func _on_win() -> void:
	won = true
	board.locked = true
	if mode == "lesson":
		lesson = maxi(lesson, idx + 1)
	elif mode == "order":
		order = maxi(order, idx + 1)
	last_stat = {
		"kind": mode, "n": idx + 1, "size": "%d×%d" % [lv.w, lv.h],
		"ms": Time.get_ticks_msec() - _level_start,
		"moves": board.moves, "undos": board.undos, "resets": board.resets,
		"rooms": lv.rooms.size(),
		"stars": Stars.stars(board.moves, lv.rooms.size(), twist_extra) if mode == "order" else 0,
		"par": Stars.par(lv.rooms.size(), twist_extra),
		"twist": twist_extra,
	}
	last_stat["coins"] = 0
	last_stat["hinted"] = hinted
	if mode == "order":
		# последний заказ главы сдан впервые — этаж заселён, покажем дом
		if idx % 10 == 9 and not best_stars.has(str(idx)):
			pending_floor = idx / 10 + 1
		if hinted:
			last_stat["stars"] = mini(int(last_stat["stars"]), 2)
		var key := str(idx)
		var old := int(best_stars.get(key, 0))
		var st_now := int(last_stat["stars"])
		best_stars[key] = maxi(old, st_now)
		# монеты — только за новые звёзды: повтор без улучшения ничего не даёт
		last_stat["coins"] = COINS_PER_STAR * maxi(0, st_now - old)
		coins += int(last_stat["coins"])
	stats.append(last_stat)
	if stats.size() > 500:
		stats.pop_front()
	save_progress()
	board.start_alive()
	face.set_base("happy")
	_say_k += 1
	say("delighted", "say_win_%d" % (_say_k % 3 + 1))
	play("win")
	coach.on_win()
	if not coach.active():
		if win_delay > 0.0 and is_inside_tree():
			get_tree().create_timer(win_delay).timeout.connect(_show_win_if_won)
		else:
			show_win()


func _update_coins() -> void:
	coins_lbl.text = str(coins)


## Подсказка: совет мастера словами и рамка у комнаты; в карточке — «Ход мастера».
func show_hint() -> void:
	if won or mode != "order":
		return
	var tp := Hints.tip(lv, board.layout)
	var text := ""
	var target := ""
	if tp["room"] >= 0:
		target = "room:%d" % tp["room"]
	match String(tp["kind"]):
		"wrong":
			text = tx.t("tip_wrong", {"a": tx.room_name(lv, tp["room"])})
		"cond":
			text = tx.t("tip_cond", {"a": tx.room_name(lv, tp["room"]), "c": tx.condition(lv, lv.conditions[tp["cond"]])})
		"start":
			text = tx.t("tip_start", {"a": tx.room_name(lv, tp["room"])})
		_:
			text = tx.t("tip_none")
	var can_move: bool = coins >= MASTER_MOVE_COST and tp["kind"] != "none"
	coach.start([{"target": target, "raw": text}], false, tx.t("ui_master_tip"), tx.t("ui_master_move", {"c": MASTER_MOVE_COST}), can_move)
	play("pick")


## Ход мастера: убрать мешающие неверные комнаты и поставить одну на её место.
func master_move() -> void:
	if won or coins < MASTER_MOVE_COST:
		return
	var mv := Hints.master_move(lv, board.layout)
	coach.stop()
	if mv["room"] < 0:
		return
	coins -= MASTER_MOVE_COST
	hinted = true
	for k in mv["remove"]:
		board.remove(k)
	var p: Dictionary = lv.solution[mv["room"]]
	board.place(mv["room"], p["x"], p["y"], p["rot"])
	_update_coins()
	save_progress()


## 3D-показ готовой квартиры — только по кнопке; при закрытии освобождается.
func open_3d() -> void:
	if lv != null:
		open_3d_for(lv, board.layout.duplicate(true))


func open_3d_for(level, lay: Array) -> void:
	if house3d != null:
		return
	house3d = House3D.new()
	house3d.setup(level, lay, tx)
	house3d.z_index = 50
	house3d.closed.connect(func(): house3d = null)
	add_child(house3d)
	layout_layers()


func _show_win_if_won() -> void:
	if won and not win_layer.visible:
		show_win()


func _on_coach_finished() -> void:
	if won:
		show_win()


func show_win() -> void:
	win_label.text = tx.t("ui_win_lesson" if mode == "lesson" else "ui_win")
	win_btn.text = tx.t("ui_next" if mode == "lesson" else "ui_next_order")
	btn_3d.text = tx.t("ui_3d")
	btn_3d.visible = true
	win_stats.text = stats_text(last_stat)
	win_stats.visible = not last_stat.is_empty()
	var st := int(last_stat.get("stars", 0))
	win_stars.visible = st > 0
	win_par.visible = st > 0
	var par := int(last_stat.get("par", Stars.par(int(last_stat.get("rooms", 0)))))
	if int(last_stat.get("twist", 0)) > 0:
		win_par.text = tx.t("ui_par_twist", {"p": par, "e": last_stat["twist"]})
	else:
		win_par.text = tx.t("ui_par", {"p": par})
	if last_stat.get("hinted", false):
		win_par.text += " · " + tx.t("ui_hint_capped")
	var gain := int(last_stat.get("coins", 0))
	win_coins.text = tx.t("ui_coins_gain", {"n": gain})
	win_coins.visible = gain > 0
	_update_coins()
	win_layer.visible = true
	if st > 0:
		win_stars.show_stars(st, win_delay > 0.0 and is_inside_tree())


## «0:42 · ходов 9 · отмен 2»
func stats_text(st: Dictionary) -> String:
	if st.is_empty():
		return ""
	var sec := int(st["ms"]) / 1000
	return tx.t("ui_stats", {"t": "%d:%02d" % [sec / 60, sec % 60], "m": st["moves"], "u": st["undos"]})


func _on_next() -> void:
	win_layer.visible = false
	start_current()
	if pending_floor > 0:
		var f := pending_floor
		pending_floor = 0
		open_picker(f)


func skip_tutorial() -> void:
	lesson = lessons.size()
	save_progress()
	coach.stop()
	start_current()


# ---------- язык ----------

func cycle_lang() -> void:
	var langs: Array = Texts.LANGS
	set_lang(langs[(langs.find(tx.lang) + 1) % langs.size()])


func set_lang(l: String) -> void:
	tx.set_lang(l)
	save_progress()
	_update_texts()
	_refresh()
	board.queue_redraw()
	coach.refresh()
	if win_layer.visible and mode != "done":
		show_win()


func _update_texts() -> void:
	lang_btn.text = tx.lang.to_upper()
	hint_btn.text = tx.t("ui_hint")
	hint_btn.visible = mode == "order"  # в уроках подсказывает наставник
	_update_coins()
	chapters_btn.text = tx.t("ui_chapters")
	menu_btn.text = tx.t("ui_menu")
	_update_menu_texts()
	undo_btn.text = tx.t("ui_undo")
	reset_btn.text = tx.t("ui_reset")
	if mode == "lesson":
		title.text = tx.t("ui_lesson", {"n": idx + 1, "m": lessons.size()})
		subtitle.text = ""
	elif mode == "order" and lv != null:
		title.text = tx.t("ui_order", {"n": idx + 1})
		var ch := int(lv.meta.get("chapter", idx / 10 + 1))
		subtitle.text = tx.t("ui_boss") if lv.meta.get("boss", false) else tx.t("ui_chapter", {"n": ch, "k": idx % 10 + 1})
	subtitle.visible = subtitle.text != ""


# ---------- цели наставника ----------

## Прямоугольник цели в координатах экрана (наставник растянут на весь экран).
func target_rect(t: String) -> Rect2:
	if t == "wishes":
		return Rect2(wishes_box.get_parent().global_position - global_position, wishes_box.get_parent().size)
	var r := Rect2()
	if t == "plan":
		r = board.plan_rect()
	elif t == "tray":
		r = board.tray_rect
	elif t == "entrance":
		r = board.entrance_rect()
	elif t == "riser":
		r = board.riser_rect()
	elif t.begins_with("room:"):
		r = board.room_rect(int(t.substr(5)))
	elif t.begins_with("window:"):
		r = board.window_rect(int(t.substr(7)))
	if r.size == Vector2.ZERO:
		return r
	return Rect2(r.position + board.global_position - global_position, r.size)


## Монета, нарисованная кодом (как в «Давлении»: золотые монеты).
class Coin extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(30, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(Vector2(15, 15), 13.0, Color("#F2B544"))
		draw_arc(Vector2(15, 15), 8.0, 0.0, TAU, 24, Color("#B9822A"), 2.5)


## Ряд звёзд, нарисованных кодом (в шрифте нет ★). show_stars(n, true) зажигает
## их по одной с сигналом star — игра играет звук.
class StarRow extends Control:
	signal star
	var count := 3
	var shown := 0
	var star_r := 26.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _notification(what: int) -> void:
		if what == NOTIFICATION_READY or what == NOTIFICATION_THEME_CHANGED:
			custom_minimum_size = Vector2(count * star_r * 2.4, star_r * 2.2)

	func show_stars(n: int, animate: bool) -> void:
		custom_minimum_size = Vector2(count * star_r * 2.4, star_r * 2.2)
		if not animate:
			shown = n
			queue_redraw()
			return
		shown = 0
		queue_redraw()
		for k in n:
			get_tree().create_timer(0.25 + 0.3 * k).timeout.connect(func():
				shown = k + 1
				star.emit()
				queue_redraw())

	func _draw() -> void:
		for k in count:
			var c := Vector2(star_r * 1.2 + k * star_r * 2.4, star_r * 1.1)
			var lit := k < shown
			draw_colored_polygon(star_points(c, star_r, star_r * 0.45), Color("#F2B544") if lit else Color("#2B4A68"))

	static func star_points(c: Vector2, ro: float, ri: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 10:
			var a := -PI / 2.0 + i * PI / 5.0
			pts.append(c + Vector2.from_angle(a) * (ro if i % 2 == 0 else ri))
		return pts


## Кружок статуса желания: зелёный с галочкой — выполнено, пустой — нет.
class Dot extends Control:
	var ok := false

	func _init() -> void:
		custom_minimum_size = Vector2(30, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(15, 15)
		if ok:
			draw_circle(c, 13.0, Color("#6BD49A"))
			draw_polyline(PackedVector2Array([c + Vector2(-6, 0), c + Vector2(-1, 5), c + Vector2(7, -5)]), Color("#10281C"), 3.0)
		else:
			draw_arc(c, 11.0, 0.0, TAU, 24, Color("#3B6488"), 3.0)


# ---------- начальное меню (P-14) ----------

## Экран при запуске (под заставкой студии): название, клиент здоровается, план
## «собирается» из комнат; «Играть / Продолжить», «Дом», «Свой проект», «Обучение»,
## язык и звук. Из игры — кнопка «Меню»; «Назад» на Android ведёт по слоям к меню.
func _build_menu() -> void:
	menu_layer = Control.new()
	menu_layer.z_index = 30  # выше лица клиента и окон игры, ниже 3D и заставки
	menu_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(menu_layer)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(620, 0)
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	menu_brand = _label(24, GOLD)
	menu_brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(menu_brand)
	menu_title = _label(76, Color.WHITE)
	menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(menu_title)
	menu_tag = _label(23, MUTED)
	menu_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(menu_tag)
	var face_row := HBoxContainer.new()
	face_row.custom_minimum_size = Vector2(0, 110)
	box.add_child(face_row)
	menu_face = FaceScript.new()
	menu_face.size_flags_vertical = Control.SIZE_SHRINK_END
	face_row.add_child(menu_face)
	menu_art = MenuArt.new()
	box.add_child(menu_art)
	menu_progress = _label(22, MUTED)
	menu_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(menu_progress)
	menu_play = _button(box, play_from_menu)
	menu_play.custom_minimum_size = Vector2(0, 88)
	menu_play.add_theme_font_size_override("font_size", 32)
	var sp := StyleBoxFlat.new()
	sp.bg_color = GOLD
	sp.set_corner_radius_all(16)
	for k in ["normal", "hover", "pressed", "focus"]:
		menu_play.add_theme_stylebox_override(k, sp)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		menu_play.add_theme_color_override(k, Color("#1B2430"))
	menu_house = _button(box, _menu_house)
	menu_project = _button(box, _menu_project)
	menu_tutorial = _button(box, _menu_tutorial)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	lang_btn = _button(row, cycle_lang)
	lang_btn.custom_minimum_size = Vector2(0, 64)
	sound_btn = _button(row, toggle_sound)
	sound_btn.custom_minimum_size = Vector2(0, 64)
	menu_layer.visible = false


## «Свой проект» закрыт до заселения 1-го этажа — кнопки серые, с пояснением.
func _update_project_buttons() -> void:
	var t: String = tx.t("ui_project") if project_open() else tx.t("ui_project_locked")
	for b in [picker_project, menu_project]:
		if b != null:
			b.text = t
			b.disabled = not project_open()


func _update_menu_texts() -> void:
	if menu_layer == null:
		return
	menu_brand.text = tx.t("ui_menu_brand")
	menu_title.text = tx.t("ui_menu_title")
	# длинное название (az: «Layihələndirmə») — шрифт меньше, чтобы влезло в ширину меню
	var fs := 76
	var font := menu_title.get_theme_font("font")
	while fs > 40 and font.get_string_size(menu_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 600:
		fs -= 2
	menu_title.add_theme_font_size_override("font_size", fs)
	menu_tag.text = tx.t("ui_menu_tag")
	var fresh := lesson == 0 and order == 0
	menu_play.text = tx.t("ui_menu_play" if fresh else "ui_menu_continue")
	menu_house.text = tx.t("ui_chapters")
	_update_project_buttons()
	menu_tutorial.text = tx.t("ui_tutorial")
	lang_btn.text = tx.t("ui_menu_lang", {"l": tx.lang.to_upper()})
	sound_btn.text = tx.t("ui_sound_on" if sound else "ui_sound_off")
	var total := 0
	for k in best_stars:
		total += int(best_stars[k])
	if fresh:
		menu_progress.text = ""
	elif lesson < lessons.size():
		menu_progress.text = tx.t("ui_lesson", {"n": lesson + 1, "m": lessons.size()})
	else:
		menu_progress.text = tx.t("ui_menu_progress", {"n": mini(order + 1, orders.size()), "m": orders.size(), "s": total})


func show_menu() -> void:
	menu_return = false
	if house3d != null:
		house3d.close()
	picker_layer.visible = false
	_update_menu_texts()
	menu_face.set_client(int(Time.get_ticks_msec()) % 997 if is_inside_tree() and get_tree().current_scene == self else 7)
	menu_face.react("happy", tx.t("ui_menu_hello"), 3600.0)  # облачко держится, пока открыто меню
	menu_art.restart()
	menu_layer.visible = true
	layout_layers()


func hide_menu() -> void:
	menu_layer.visible = false


func play_from_menu() -> void:
	hide_menu()
	if editor != null:
		editor.close()


func _menu_house() -> void:
	hide_menu()
	open_picker()
	menu_return = true


func _menu_project() -> void:
	hide_menu()
	open_project()
	menu_return = true


func _menu_tutorial() -> void:
	hide_menu()
	pick_tutorial()


func toggle_sound() -> void:
	sound = not sound
	save_progress()
	_update_menu_texts()
	play("snap")


## «Назад» (Android): закрыть верхний слой; в игре — меню; в меню — выйти.
func back() -> void:
	if house3d != null:
		house3d.close()
	elif editor != null:
		editor.close()
	elif picker_layer.visible:
		close_picker()
	elif not menu_layer.visible:
		show_menu()
	elif is_inside_tree():
		get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		back()


## Картинка меню: план квартиры собирается из комнат по одной.
class MenuArt extends Control:
	const B = preload("res://game/ui/board.gd")
	## [x, y, w, h, тип] на сетке 8×4
	const ROOMS := [
		[0, 0, 3, 2, "kitchen"], [3, 0, 3, 2, "living"], [6, 0, 2, 2, "bedroom"],
		[0, 2, 2, 2, "bathroom"], [2, 2, 2, 2, "hall"], [4, 2, 2, 2, "kids"], [6, 2, 2, 2, "office"],
	]
	var _t0 := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(620, 250)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func restart() -> void:
		_t0 = Time.get_ticks_msec() / 1000.0

	func _process(_d: float) -> void:
		if is_visible_in_tree() and Time.get_ticks_msec() / 1000.0 - _t0 < 2.5:
			queue_redraw()

	func _draw() -> void:
		var t := Time.get_ticks_msec() / 1000.0 - _t0
		var cs := minf(size.x / 8.0, size.y / 4.0)
		var o := Vector2((size.x - cs * 8.0) / 2.0, (size.y - cs * 4.0) / 2.0)
		draw_rect(Rect2(o, Vector2(8, 4) * cs), B.PLAN)
		for k in ROOMS.size():
			var m: Array = ROOMS[k]
			var a := clampf((t - 0.25 * k) / 0.3, 0.0, 1.0)
			if a <= 0.0:
				continue
			var r := Rect2(o + Vector2(m[0], m[1]) * cs, Vector2(m[2], m[3]) * cs)
			var sc := 0.85 + 0.15 * a
			r = Rect2(r.get_center() - r.size * sc / 2.0, r.size * sc)
			draw_rect(r.grow(-2.0), Color(B.ROOM_COLORS[m[4]], a))
			for it in B.FURNITURE.get(m[4], []):
				var fr := Rect2(r.position + Vector2(it[0], it[1]) * r.size, Vector2(it[2], it[3]) * r.size)
				var col := Color(String(it[4]), a)
				if it[5]:
					draw_circle(fr.get_center(), minf(fr.size.x, fr.size.y) / 2.0, col)
				else:
					draw_rect(fr, col)
		var wall := Color("#E8DCC8")
		draw_rect(Rect2(o, Vector2(8, 4) * cs), wall, false, 5.0)
		for wx in [1, 4, 6.5]:
			draw_line(o + Vector2(wx, 0) * cs, o + Vector2(wx + 1, 0) * cs, Color("#8FD3FF"), 5.0)
		draw_line(o + Vector2(2.5, 4) * cs, o + Vector2(3.5, 4) * cs, GOLD, 8.0)
