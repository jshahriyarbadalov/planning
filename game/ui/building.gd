## «Дом заселяется» (P-12): кампания — это дом. Глава — этаж, заказ — квартира
## (окно). Сданный заказ зажигает окно, в нём виден клиент — тот же, что заказывал.
## Яркость окна — по звёздам. Этажи, до которых игрок ещё не дошёл, — чертёж,
## над стройкой — кран; когда построены все 20 — крыша. Нажатие на этаж — глава.
## Всё рисуется кодом, как и остальной интерфейс.
extends Control

signal floor_picked(ch: int)

const FaceScript = preload("res://game/ui/client_face.gd")

const FLOORS := 20
const PER_FLOOR := 10
const GOLD := Color("#F2B544")
const MUTED := Color("#9FB6CC")
const FACADE := Color("#35536F")
const FACADE_LINE := Color("#2A4560")
const BLUEPRINT := Color(0.55, 0.75, 1.0, 0.35)
const DARK_WINDOW := Color("#152536")
const LIT := [Color("#B9925A"), Color("#E3B068"), Color("#FFD683")]  ## 1, 2, 3 звезды
const FRAME := Color("#E8DCC8")

const LEFT := 50.0     ## номера этажей
const RIGHT := 84.0    ## звёзды этажа
const TOP := 26.0      ## небо над 20-м этажом (крыша); кран стоит на чертеже
const GROUND := 52.0   ## земля и подъезд

var stars := {}        ## номер заказа (строкой) → лучшие звёзды
var progress := 0      ## пройдено заказов по порядку
var current := -1      ## текущий заказ или -1
var seeds: Array = []  ## по заказу: seed клиента
var celebrate_floor := 0
var refused_floor := 0     ## этаж-чертёж, на который нажали: мигает красным
var _refuse_t := -10.0
var _t0 := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(600, 860)
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(best_stars: Dictionary, done: int, cur: int, client_seeds: Array, celebrate: int = 0) -> void:
	stars = best_stars
	progress = done
	current = cur
	seeds = client_seeds
	celebrate_floor = celebrate
	_t0 = _now()
	queue_redraw()


## Построено этажей: пройденные главы и та, что строится сейчас.
func built() -> int:
	return clampi(progress / PER_FLOOR + 1, 1, FLOORS)


func lit(j: int) -> bool:
	return int(stars.get(str(j), 0)) > 0


func floor_stars(ch: int) -> int:
	var n := 0
	for j in range((ch - 1) * PER_FLOOR, ch * PER_FLOOR):
		n += int(stars.get(str(j), 0))
	return n


func refuse(ch: int) -> void:
	refused_floor = ch
	_refuse_t = _now()
	queue_redraw()


func floor_text(ch: int) -> String:
	return "%d/%d" % [floor_stars(ch), PER_FLOOR * 3]


func floor_h() -> float:
	return (size.y - TOP - GROUND) / FLOORS


func floor_rect(ch: int) -> Rect2:
	var fh := floor_h()
	return Rect2(LEFT, size.y - GROUND - ch * fh, size.x - LEFT - RIGHT, fh)


func window_rect(j: int) -> Rect2:
	var fr := floor_rect(j / PER_FLOOR + 1)
	var cw := fr.size.x / PER_FLOOR
	var x := fr.position.x + (j % PER_FLOOR) * cw
	return Rect2(x + cw * 0.17, fr.position.y + fr.size.y * 0.2, cw * 0.66, fr.size.y * 0.62)


## Этаж под точкой: 1..20 или 0.
func floor_at(p: Vector2) -> int:
	for ch in range(1, FLOORS + 1):
		var r := floor_rect(ch)
		if p.y >= r.position.y and p.y < r.end.y and p.x >= 0.0 and p.x <= size.x:
			return ch
	return 0


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		var ch := floor_at(e.position)
		if ch > 0:
			accept_event()
			floor_picked.emit(ch)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var t := _now() - _t0
	var font := get_theme_default_font()
	var b := built()
	var top_r := floor_rect(b)
	var base_r := floor_rect(1)
	var body := Rect2(top_r.position.x - 8, top_r.position.y - 6, top_r.size.x + 16, base_r.end.y - top_r.position.y + 6)
	# земля и тротуар
	draw_rect(Rect2(0, size.y - GROUND, size.x, GROUND), Color("#1D3A30"))
	draw_rect(Rect2(0, size.y - GROUND, size.x, 6), Color("#5C6B73"))
	# фасад построенной части
	draw_rect(body, FACADE)
	for ch in range(1, b + 1):
		var fr := floor_rect(ch)
		draw_line(Vector2(body.position.x, fr.end.y), Vector2(body.end.x, fr.end.y), FACADE_LINE, 2.0)
	# чертёж будущих этажей
	for ch in range(b + 1, FLOORS + 1):
		var fr := floor_rect(ch)
		draw_rect(Rect2(fr.position.x - 8, fr.position.y, fr.size.x + 16, fr.size.y), BLUEPRINT, false, 1.5)
		for k in PER_FLOOR:
			draw_rect(window_rect((ch - 1) * PER_FLOOR + k), BLUEPRINT, false, 1.0)
	# окна построенных этажей
	for ch in range(1, b + 1):
		for k in PER_FLOOR:
			_draw_window((ch - 1) * PER_FLOOR + k, t)
	# подъезд
	var door := Rect2(body.position.x + body.size.x * 0.5 - 26, size.y - GROUND + 6, 52, 10)
	draw_rect(door, Color("#8A5A3C"))
	draw_rect(Rect2(door.position.x - 8, door.end.y, door.size.x + 16, 6), Color("#7A848A"))
	# кран или крыша
	if b < FLOORS:
		_draw_crane(body)
	else:
		draw_rect(Rect2(body.position.x - 6, body.position.y - 14, body.size.x + 12, 14), Color("#24394F"))
	# подписи этажей
	for ch in range(1, FLOORS + 1):
		var fr := floor_rect(ch)
		var col := Color.WHITE if ch <= b else MUTED
		var fs := 20
		var y := fr.position.y + fr.size.y * 0.5 + fs * 0.35
		draw_string(font, Vector2(4, y), str(ch), HORIZONTAL_ALIGNMENT_RIGHT, LEFT - 14, fs, col)
		if ch <= b:
			var st := floor_text(ch)
			_draw_star(Vector2(fr.end.x + 22, fr.position.y + fr.size.y * 0.5), 8.0, GOLD if floor_stars(ch) > 0 else MUTED)
			draw_string(font, Vector2(fr.end.x + 34, y), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MUTED)
	# нажали на чертёж — этаж ещё не построен
	if refused_floor > 0 and _now() - _refuse_t < 0.5:
		var fr := floor_rect(refused_floor)
		draw_rect(Rect2(fr.position.x - 8, fr.position.y, fr.size.x + 16, fr.size.y), Color("#E0533D"), false, 3.0)
	# праздник: этаж заселён
	if celebrate_floor > 0 and t < 2.4:
		var fr := floor_rect(celebrate_floor)
		var a := 0.35 * (1.0 - t / 2.4) * (0.6 + 0.4 * sin(t * 9.0))
		draw_rect(Rect2(fr.position.x - 8, fr.position.y, fr.size.x + 16, fr.size.y), Color(GOLD, a))
		draw_rect(Rect2(fr.position.x - 8, fr.position.y, fr.size.x + 16, fr.size.y), GOLD, false, 3.0)


func _draw_window(j: int, t: float) -> void:
	var r := window_rect(j)
	var on := lit(j)
	# на празднике окна этажа зажигаются по очереди слева направо
	if on and celebrate_floor > 0 and j / PER_FLOOR + 1 == celebrate_floor:
		on = t > 0.25 + (j % PER_FLOOR) * 0.12
	if not on:
		draw_rect(r, DARK_WINDOW)
	else:
		var st := clampi(int(stars.get(str(j), 1)), 1, 3)
		draw_rect(r, LIT[st - 1])
		if j < seeds.size():
			_draw_resident(r, int(seeds[j]))
	draw_rect(r, FRAME if on else Color(FRAME, 0.35), false, 1.5)
	draw_line(Vector2(r.position.x + r.size.x * 0.5, r.position.y), Vector2(r.position.x + r.size.x * 0.5, r.end.y), Color(FRAME, 0.5 if on else 0.2), 1.0)
	if j == current:
		var a := 0.55 + 0.45 * sin(t * 5.0)
		draw_rect(r.grow(3.0), Color(GOLD, a), false, 2.5)


## Клиент в окне: голова и плечи — цвета как у его портрета в заказе.
func _draw_resident(r: Rect2, seed_value: int) -> void:
	var pal: Dictionary = FaceScript.palette(seed_value)
	var c := Vector2(r.position.x + r.size.x * 0.3, r.end.y)
	var hr := r.size.y * 0.2
	draw_rect(Rect2(c.x - hr * 1.5, c.y - hr * 1.6, hr * 3.0, hr * 1.6), pal["shirt"])
	draw_circle(Vector2(c.x, c.y - hr * 2.4), hr, pal["skin"])
	draw_rect(Rect2(c.x - hr, c.y - hr * 3.5, hr * 2.0, hr * 0.7), pal["hair"])


func _draw_crane(body: Rect2) -> void:
	var col := Color(GOLD, 0.85)
	var mx := body.end.x - 30
	var y0 := body.position.y
	var top := maxf(6.0, y0 - floor_h() * 2.2)
	draw_line(Vector2(mx, y0), Vector2(mx, top), col, 4.0)
	draw_line(Vector2(mx + 30, top + 8), Vector2(mx - body.size.x * 0.55, top + 8), col, 4.0)
	draw_line(Vector2(mx, top), Vector2(mx - body.size.x * 0.3, top + 8), col, 1.5)
	var hx := mx - body.size.x * 0.4
	draw_line(Vector2(hx, top + 8), Vector2(hx, y0 - 22), col, 1.5)
	draw_rect(Rect2(hx - 12, y0 - 22, 24, 12), Color("#C97A4A"))


func _draw_star(c: Vector2, ro: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI / 2.0 + k * PI / 5.0
		var rr := ro if k % 2 == 0 else ro * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, col)
