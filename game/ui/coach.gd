## Наставник: карточки по шагам урока (levels/tutorial/lessons.json) и карточка
## нового условия в кампании. Подсвечивает цель золотой рамкой; шаг с wait = "win"
## не показывает «Дальше» и ждёт победы. Поле под карточкой остаётся доступным.
extends Control

signal finished
signal skipped
signal action          ## кнопка действия карточки (например «Ход мастера»)

const GOLD := Color("#F2B544")
const PANEL := Color("#0B1B2B")

var tx
var target_fn: Callable    ## цель шага (String) → Rect2 в координатах наставника
var steps: Array = []
var step := -1
var target := Rect2()

var panel: PanelContainer
var head: Label
var label: Label
var next_btn: Button
var skip_btn: Button
var action_btn: Button


func _ready() -> void:
	if panel != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	head = Label.new()
	head.add_theme_font_size_override("font_size", 22)
	head.add_theme_color_override("font_color", GOLD)
	box.add_child(head)
	label = Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 28)
	box.add_child(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	skip_btn = Button.new()
	skip_btn.flat = true
	skip_btn.add_theme_font_size_override("font_size", 22)
	skip_btn.pressed.connect(func(): skipped.emit())
	row.add_child(skip_btn)
	action_btn = Button.new()
	action_btn.custom_minimum_size = Vector2(0, 64)
	action_btn.add_theme_font_size_override("font_size", 24)
	action_btn.pressed.connect(func(): action.emit())
	action_btn.visible = false
	row.add_child(action_btn)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	next_btn = Button.new()
	next_btn.custom_minimum_size = Vector2(180, 64)
	next_btn.add_theme_font_size_override("font_size", 26)
	next_btn.pressed.connect(next)
	row.add_child(next_btn)
	visible = false


## action_text — подпись кнопки действия (пусто — без неё); action_enabled — доступна ли.
func start(list: Array, can_skip: bool, header: String = "", action_text: String = "", action_enabled: bool = true) -> void:
	_ready()
	steps = list
	step = -1
	skip_btn.visible = can_skip
	action_btn.text = action_text
	action_btn.visible = action_text != ""
	action_btn.disabled = not action_enabled
	head.text = header
	head.visible = header != ""
	visible = true
	next()


func active() -> bool:
	return step >= 0


func stop() -> void:
	step = -1
	steps = []
	visible = false


func next() -> void:
	step += 1
	if step >= steps.size():
		stop()
		finished.emit()
		return
	refresh()


## Победа: шаг «ждать победы» завершён.
func on_win() -> void:
	if active() and String(steps[step].get("wait", "")) == "win":
		next()


func waiting_win() -> bool:
	return active() and String(steps[step].get("wait", "")) == "win"


func refresh() -> void:
	if not active():
		return
	var st: Dictionary = steps[step]
	label.text = String(st["raw"]) if st.has("raw") else tx.t(String(st["text"]))
	next_btn.text = tx.t("ui_next")
	skip_btn.text = tx.t("ui_skip")
	next_btn.visible = String(st.get("wait", "")) != "win"
	retarget()


## Цель пересчитывается каждый кадр: экран раскладывается после показа карточки,
## а комната из урока переезжает из лотка на план.
func _process(_delta: float) -> void:
	if active():
		retarget()


func retarget() -> void:
	if not active():
		return
	var st: Dictionary = steps[step]
	var t: Rect2 = target_fn.call(String(st.get("target", ""))) if target_fn.is_valid() else Rect2()
	if t != target or panel.position == Vector2.ZERO:
		target = t
		_place_panel()
		queue_redraw()


func _place_panel() -> void:
	var w := size.x - 40.0
	panel.size = Vector2(w, 0)
	panel.reset_size()
	panel.size.x = w
	var h := panel.get_combined_minimum_size().y
	# карточка — с той стороны экрана, где нет цели
	var top := target.size != Vector2.ZERO and target.get_center().y > size.y * 0.5
	panel.position = Vector2(20.0, 110.0 if top else size.y - h - 120.0)


func _draw() -> void:
	if active() and target.size != Vector2.ZERO:
		draw_rect(target.grow(8.0), GOLD, false, 5.0)
