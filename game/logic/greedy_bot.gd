## Жадный бот: заполняет план с левого верхнего угла и каждый раз ставит первую
## комнату, которая подходит сама по себе (её окно, вход, стояк, солнце и соседство
## с уже стоящими комнатами), без возвратов. Если он выигрывает — уровень решается
## «не думая», генератор такой уровень отбрасывает (docs/GAME_DESIGN.md, раздел 3).
extends RefCounted

const LayoutSolver = preload("res://game/logic/layout_solver.gd")
const Conditions = preload("res://game/logic/conditions.gd")


## Возвращает {"win": bool, "placed": int, "layout": Array}.
static func play(lv) -> Dictionary:
	var s = LayoutSolver.new()
	# состояние решателя переиспользуем: сетка, группы, локальные и парные проверки
	s.lv = lv
	s._w = lv.w
	s._h = lv.h
	s._n = lv.w * lv.h
	s._owner.resize(s._n)
	for i in s._n:
		s._owner[i] = -1 if lv.cells[i] == 0 else -2
	s._place = []
	s._place.resize(lv.rooms.size())
	s._build_groups()
	s._build_conditions()
	var order := range(lv.rooms.size())
	var placed := 0
	while true:
		var c := 0
		while c < s._n and s._owner[c] != -1:
			c += 1
		if c >= s._n:
			break
		var cx: int = c % lv.w
		var cy: int = c / lv.w
		var done := false
		for r in order:
			if s._place[r] != null:
				continue
			var room: Dictionary = lv.rooms[r]
			var orients := [[room["w"], room["h"], 0]]
			if room["w"] != room["h"]:
				orients.append([room["h"], room["w"], 1])
			for o in orients:
				if not s._fits(cx, cy, o[0], o[1]):
					continue
				var rect := Rect2i(cx, cy, o[0], o[1])
				if not s._local_ok(r, rect):
					continue
				s._place[r] = {"x": cx, "y": cy, "rot": o[2]}
				if not s._pairs_ok(r):
					s._place[r] = null
					continue
				s._stamp(rect, r)
				placed += 1
				done = true
				break
			if done:
				break
		if not done:
			break
	var ev := Conditions.evaluate(lv, s._place)
	return {"win": ev["win"], "placed": placed, "layout": s._place.duplicate(true)}
