## Тексты игрока на трёх языках: data/texts/ui_<язык>.json + tutorial_<язык>.json.
## Нет ключа в языке — берётся русский, нет и там — сам ключ (видно в тестах).
extends RefCounted

const JsonIo = preload("res://addons/master_core/level/json_io.gd")
const LANGS: Array[String] = ["az", "ru", "en"]

var lang := "ru"
var _t := {}
var _ru := {}


func _init(l: String = "ru") -> void:
	_ru = _load("ru")
	set_lang(l)


func set_lang(l: String) -> void:
	lang = l if LANGS.has(l) else "ru"
	_t = _ru if lang == "ru" else _load(lang)


static func _load(l: String) -> Dictionary:
	var out := {}
	for part in ["ui", "tutorial"]:
		var d = JsonIo.read("res://data/texts/%s_%s.json" % [part, l])
		if d is Dictionary and d.get("texts") is Dictionary:
			out.merge(d["texts"], true)
	return out


func has(key: String) -> bool:
	return _t.has(key)


## Текст по ключу; args — подстановки {a}, {n} и т. п.
func t(key: String, args: Dictionary = {}) -> String:
	var s: String = _t.get(key, _ru.get(key, key))
	for k in args:
		s = s.replace("{%s}" % k, str(args[k]))
	return s


## Язык устройства → один из трёх; по умолчанию английский.
static func device_lang() -> String:
	var l := OS.get_locale_language()
	if l == "az" or l == "ru":
		return l
	return "en"


## Название комнаты r; если в уровне есть ещё комната этого типа — с размером.
func room_name(lv, r: int) -> String:
	var room: Dictionary = lv.rooms[r]
	var s := t("room_" + String(room["type"]))
	for k in lv.rooms.size():
		if k != r and lv.rooms[k]["type"] == room["type"]:
			return "%s %d×%d" % [s, mini(room["w"], room["h"]), maxi(room["w"], room["h"])]
	return s


## Подпись условия клиента.
func condition(lv, c: Dictionary) -> String:
	var t_ := String(c["type"])
	var args := {}
	if c.has("room"):
		args["a"] = room_name(lv, int(c["room"]))
	if c.has("a"):
		args["a"] = room_name(lv, int(c["a"]))
	if c.has("b"):
		args["b"] = room_name(lv, int(c["b"]))
	if c.has("via"):
		args["b"] = room_name(lv, int(c["via"]))
	if c.has("between"):
		args["n"] = int(c["between"])
	return t("cond_" + t_, args)
