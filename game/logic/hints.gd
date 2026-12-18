## Подсказки мастера (docs/TASKS.md, P-10) — чистая логика, без узлов.
## Опора — решение, сохранённое в уровне (lv.solution). Комнаты перебираются
## волной от входа (как мебель в «квартира ожила»), чтобы совет шёл от прихожей.
##   tip(): совет словами — какая комната стоит не там, или с чего начать;
##   master_move(): какую комнату поставить и какие неверные комнаты убрать с её места.
extends RefCounted

const HouseModel = preload("res://game/logic/house_model.gd")


## Стоит ли комната r там же, где в решении (поворот квадрата не важен).
static func is_right(lv, layout: Array, r: int) -> bool:
	if layout[r] == null:
		return false
	return Rect2i(lv.room_rect(r, layout[r])) == Rect2i(lv.room_rect(r, lv.solution[r]))


static func order(lv) -> Array:
	return HouseModel.wave_order(lv, lv.solution)


## Совет: {"kind": "wrong" | "cond" | "start" | "none", "room": r, "cond": индекс или -1}.
##   wrong — комната r стоит не на своём месте;
##   cond  — начни с комнаты r и подумай о желании cond (оно про неё);
##   start — начни с комнаты r;
##   none  — всё уже стоит как в решении.
static func tip(lv, layout: Array) -> Dictionary:
	for r in order(lv):
		if layout[r] != null and not is_right(lv, layout, r):
			return {"kind": "wrong", "room": r, "cond": -1}
	for r in order(lv):
		if not is_right(lv, layout, r):
			for k in lv.conditions.size():
				var c: Dictionary = lv.conditions[k]
				for key in ["room", "a", "b"]:
					if c.has(key) and int(c[key]) == r:
						return {"kind": "cond", "room": r, "cond": k}
			return {"kind": "start", "room": r, "cond": -1}
	return {"kind": "none", "room": -1, "cond": -1}


## Ход мастера: {"room": r, "remove": [комнаты, что стоят не на месте и мешают]}.
## room = -1 — ставить нечего.
static func master_move(lv, layout: Array) -> Dictionary:
	var target := -1
	for r in order(lv):
		if not is_right(lv, layout, r):
			target = r
			break
	if target < 0:
		return {"room": -1, "remove": []}
	var want := Rect2i(lv.room_rect(target, lv.solution[target]))
	var remove := []
	for k in layout.size():
		if k == target or layout[k] == null:
			continue
		if Rect2i(lv.room_rect(k, layout[k])).intersects(want):
			remove.append(k)
	if layout[target] != null:
		remove.append(target)
	return {"room": target, "remove": remove}
