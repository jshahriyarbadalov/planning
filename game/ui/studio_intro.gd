## Заставка студии «Active Dream Studio». Перенесена из «Давления»
## (master-pressure, game/ui/studio_intro.gd, T-72 / 1.0.11) без изменений рисунка:
## знак и цвета бренда одинаковы во всех играх студии. Показывается один раз при
## запуске игры, поверх экрана: капля воды, название, медная черта, «STUDIO».
## Появление, пауза, исчезание — всего 1,8 с; касание пропускает.
## Фон — фон «Планировки», тот же, что у загрузочного экрана (boot_splash/bg_color),
## поэтому переход от загрузки к заставке не мигает.
## Название студии — бренд, на az/en не переводится, поэтому его нет в data/texts.
extends Control

## Цвета бренда — как в теме «Давления»; фон — «Планировки».
const COLORS := {
	"bg": Color("#142A40"),
	"water_hi": Color("#6FD3FF"),
	"text": Color("#F2E6D0"),
	"copper": Color("#D08A48"),
	"copper_hi": Color("#F3C27F"),
}

signal finished

const TITLE := "Active Dream"
const SUB := "STUDIO"
const FADE_IN := 0.4
const HOLD := 1.0
const FADE_OUT := 0.4
const SKIP_FADE := 0.15  ## исчезание после касания — быстрее обычного

var _tween: Tween
var _leaving := false
var _done := false
var clear_bg := false  ## tools/make_studio_logo.gd: прозрачный фон для PNG-логотипа


static func total_time() -> float:
	return FADE_IN + HOLD + FADE_OUT


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # касания не проходят к меню под заставкой
	modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, FADE_IN)
	_tween.tween_interval(HOLD)
	_tween.tween_callback(_leave.bind(FADE_OUT))


func _gui_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventMouseButton and event.pressed)
	if tap:
		accept_event()
		skip()


## Остановить анимацию (рисование логотипа в PNG).
func stop_animation() -> void:
	if _tween != null:
		_tween.kill()


## Пропустить заставку (касание). fade = 0 — убрать сразу (тесты).
func skip(fade := SKIP_FADE) -> void:
	if _leaving and fade > 0.0:
		return
	if _tween != null:
		_tween.kill()
	_leave(fade)


func _leave(fade: float) -> void:
	_leaving = true
	if fade <= 0.0 or not is_inside_tree():
		_finish()
		return
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, fade)
	_tween.tween_callback(_finish)


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	queue_free()


## Знак студии: капля воды («Active» — вода в движении), внутри полумесяц
## («Dream»), рядом медная звёздочка. center — центр круглой части капли.
static func draw_mark(ci: CanvasItem, center: Vector2, r: float) -> void:
	var water := COLORS["water_hi"]
	# кончик капли: плавный контур из точек окружности + вершины
	var pts := PackedVector2Array()
	var tip := center + Vector2(0, -r * 2.05)
	pts.append(tip)
	for i in range(0, 33):
		var a := deg_to_rad(-35.0 + 250.0 * i / 32.0)  # нижняя дуга от правого края к левому
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	ci.draw_colored_polygon(pts, water)
	ci.draw_circle(center, r, water)
	# полумесяц: тёмный круг, сдвинутый круг воды «выедает» его
	var moon := center + Vector2(-r * 0.08, r * 0.05)
	ci.draw_circle(moon, r * 0.5, COLORS["bg"])
	ci.draw_circle(moon + Vector2(r * 0.24, -r * 0.16), r * 0.44, water)
	# звёздочка
	_star(ci, center + Vector2(r * 0.95, -r * 1.35), r * 0.32, COLORS["copper_hi"])


static func _star(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := deg_to_rad(-90.0 + 45.0 * i)
		var rr := s if i % 2 == 0 else s * 0.3
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	ci.draw_colored_polygon(pts, col)


func _draw() -> void:
	if not clear_bg:
		draw_rect(Rect2(Vector2.ZERO, size), COLORS["bg"])
	var font := get_theme_default_font()
	var cx := size.x / 2.0
	var cy := size.y / 2.0 + 60.0  # весь знак с надписью — по центру экрана
	draw_mark(self, Vector2(cx, cy - 130.0), 40.0)
	# название
	var big := 66
	var w := font.get_string_size(TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	draw_string(font, Vector2(cx - w / 2.0, cy + 10.0), TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, big, COLORS["text"])
	# медная черта, как хомут на трубе
	var half := minf(w / 2.0, size.x * 0.4)
	draw_line(Vector2(cx - half, cy + 42.0), Vector2(cx + half, cy + 42.0), COLORS["copper"], 4.0)
	# STUDIO вразрядку
	var small := 30
	var gap := 14.0
	var widths := []
	var total := 0.0
	for ch in SUB:
		var cw := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		widths.append(cw)
		total += cw
	total += gap * (SUB.length() - 1)
	var x := cx - total / 2.0
	for i in SUB.length():
		draw_string(font, Vector2(x, cy + 92.0), SUB[i], HORIZONTAL_ALIGNMENT_LEFT, -1, small, COLORS["copper_hi"])
		x += float(widths[i]) + gap
