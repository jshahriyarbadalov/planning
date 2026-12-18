## Лицо клиента: пиксельный портрет 12×12, нарисованный кодом. Внешность — от seed
## заказа (кожа, волосы, причёска, одежда). Настроение:
##   neutral   — ждёт;
##   happy     — желание выполнено: улыбается и подпрыгивает;
##   unhappy   — желание сломано или комната не влезла: хмурится, краснеет, трясёт
##               головой и говорит фразу в облачке;
##   delighted — победа: открытая улыбка, прыгает дважды;
##   thinking  — передумал: глаза вверх, бровь поднята, рот «о», покачивается.
## Реакция держится REACT_SEC, потом лицо возвращается к базовому настроению.
extends Control

const SeededRng = preload("res://addons/master_core/rng/seeded_rng.gd")

const PX := 8.0            ## размер «пикселя» портрета
const REACT_SEC := 1.8
const SKINS := ["#F1C9A5", "#E0AC80", "#C68863", "#8D5A3B"]
const HAIRS := ["#2B1B12", "#5A3A22", "#A0522D", "#D9B56A", "#7A7A7A"]
const SHIRTS := ["#6BA88F", "#5B8BD9", "#D9785B", "#9B7FD1", "#E0B24C"]
const DARK := Color("#1B2430")

var mood := "neutral"
var base_mood := "neutral"
var bubble_text := ""
var skin := Color(SKINS[0])
var hair := Color(HAIRS[0])
var shirt := Color(SHIRTS[0])
var long_hair := false
var mustache := false

var _react_until := 0.0
var _anim := ""
var _anim_t0 := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(12, 12) * PX
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 10  # облачко поверх текста желаний


## Внешность клиента по seed заказа.
func set_client(seed_value: int) -> void:
	var pal := palette(seed_value)
	skin = pal["skin"]
	hair = pal["hair"]
	shirt = pal["shirt"]
	long_hair = pal["long_hair"]
	mustache = pal["mustache"]
	mood = "neutral"
	base_mood = "neutral"
	bubble_text = ""
	_anim = ""
	queue_redraw()


## Внешность клиента по seed — та же и в окне дома (game/ui/building.gd).
static func palette(seed_value: int) -> Dictionary:
	var rng = SeededRng.new(seed_value * 7 + 3)
	var d := {}
	d["skin"] = Color(SKINS[rng.rand_int(0, SKINS.size() - 1)])
	d["hair"] = Color(HAIRS[rng.rand_int(0, HAIRS.size() - 1)])
	d["shirt"] = Color(SHIRTS[rng.rand_int(0, SHIRTS.size() - 1)])
	d["long_hair"] = rng.chance(0.5)
	d["mustache"] = not d["long_hair"] and rng.chance(0.35)
	return d


func set_base(m: String) -> void:
	base_mood = m
	if not reacting():
		mood = m
	queue_redraw()


## Реакция с анимацией и, если есть, фразой в облачке.
func react(m: String, phrase: String = "", sec: float = REACT_SEC) -> void:
	mood = m
	bubble_text = phrase
	_anim = {"happy": "bounce", "unhappy": "shake", "delighted": "jump", "thinking": "sway"}.get(m, "")
	_anim_t0 = _now()
	_react_until = _now() + sec
	queue_redraw()


func reacting() -> bool:
	return _now() < _react_until


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(_delta: float) -> void:
	if _anim != "" or bubble_text != "":
		if not reacting():
			_anim = ""
			bubble_text = ""
			mood = base_mood
		queue_redraw()


func _offset() -> Vector2:
	var t := _now() - _anim_t0
	match _anim:
		"shake":
			if t < 0.5:
				return Vector2(sin(t * 50.0) * 7.0 * (1.0 - t / 0.5), 0)
		"bounce":
			if t < 0.35:
				return Vector2(0, -sin(t / 0.35 * PI) * 10.0)
		"jump":
			if t < 0.8:
				return Vector2(0, -absf(sin(t / 0.4 * PI)) * 14.0)
		"sway":
			if t < 1.6:
				return Vector2(sin(t * 6.0) * 5.0, 0)
	return Vector2.ZERO


func _draw() -> void:
	var o := _offset()
	var rows := [
		"..HHHHHHHH..",
		".HHHHHHHHHH.",
		".HSSSSSSSSH.",
		".HSSSSSSSSH." if not long_hair else ".HSSSSSSSSH.",
		".SSSSSSSSSS." if not long_hair else "HSSSSSSSSSSH",
		".SSSSSSSSSS." if not long_hair else "HSSSSSSSSSSH",
		".SSSSSSSSSS." if not long_hair else "HSSSSSSSSSSH",
		".SSSSSSSSSS." if not long_hair else "HSSSSSSSSSSH",
		"..SSSSSSSS.." if not long_hair else "HHSSSSSSSSHH",
		"...SSSSSS...",
		".TTTTTTTTTT.",
		"TTTTTTTTTTTT",
	]
	for y in 12:
		for x in 12:
			var ch: String = rows[y][x]
			var col := Color.TRANSPARENT
			match ch:
				"H": col = hair
				"S": col = skin
				"T": col = shirt
			if col.a > 0.0:
				_px(o, x, y, col)
	# глаза
	if mood == "delighted":
		for ex in [3, 8]:
			_px(o, ex - 1, 4, DARK)
			_px(o, ex + 1, 4, DARK)
			_px(o, ex, 3, DARK)
	elif mood == "thinking":
		_px(o, 4, 3, DARK)
		_px(o, 9, 3, DARK)
		_px(o, 8, 2, hair)
		_px(o, 9, 2, hair)
	else:
		_px(o, 3, 4, DARK)
		_px(o, 8, 4, DARK)
	# брови и щёки
	if mood == "unhappy":
		_px(o, 2, 3, DARK)
		_px(o, 3, 3, DARK)
		_px(o, 8, 3, DARK)
		_px(o, 9, 3, DARK)
		_px(o, 2, 6, Color("#E0574A"))
		_px(o, 9, 6, Color("#E0574A"))
	elif mood == "happy" or mood == "delighted":
		_px(o, 2, 6, Color("#F29C9C"))
		_px(o, 9, 6, Color("#F29C9C"))
	# усы
	if mustache:
		for mx in range(3, 9):
			_px(o, mx, 6, hair)
	# рот
	match mood:
		"happy":
			_px(o, 3, 7, DARK)
			_px(o, 8, 7, DARK)
			for mx in range(4, 8):
				_px(o, mx, 8, DARK)
		"delighted":
			for mx in range(4, 8):
				_px(o, mx, 7, DARK)
				_px(o, mx, 8, Color("#B85C4B"))
		"unhappy":
			for mx in range(4, 8):
				_px(o, mx, 7, DARK)
			_px(o, 3, 8, DARK)
			_px(o, 8, 8, DARK)
		"thinking":
			_px(o, 6, 7, DARK)
			_px(o, 7, 7, DARK)
			_px(o, 6, 8, DARK)
			_px(o, 7, 8, DARK)
		_:
			for mx in range(4, 8):
				_px(o, mx, 8, DARK)
	if bubble_text != "":
		_draw_bubble()


func _px(o: Vector2, x: int, y: int, col: Color) -> void:
	draw_rect(Rect2(o + Vector2(x, y) * PX, Vector2(PX, PX)), col)


func _draw_bubble() -> void:
	var font := get_theme_default_font()
	var fs := 24
	var ts := font.get_string_size(bubble_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pad := Vector2(16, 10)
	var pos := Vector2(12 * PX + 18, -6)
	var r := Rect2(pos, ts + pad * 2.0)
	var bg := Color("#FFF4E0") if mood != "unhappy" else Color("#FFE1DC")
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(14)
	draw_style_box(sb, r)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(2, 22), pos + Vector2(-14, 34), pos + Vector2(2, 34)]), bg)
	draw_string(font, pos + Vector2(pad.x, pad.y + fs * 0.85), bubble_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, DARK)
