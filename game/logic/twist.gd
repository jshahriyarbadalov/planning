## «Клиент передумал» (P-11), без узлов.
## В заказе с lv.twist часть желаний скрыта; когда видимые выполнены, клиент
## добавляет их (apply). rework — сколько комнат надо переставить из раскладки
## игрока до ближайшего решения с новыми желаниями: на столько растёт норма ходов,
## чтобы три звезды оставались достижимы.
extends RefCounted

const PlanLevel = preload("res://game/logic/plan_level.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")


## Добавить скрытые желания к видимым. Возвращает их новые номера.
static func apply(lv) -> Array:
	var added := []
	for c in lv.twist:
		added.append(lv.conditions.size())
		lv.conditions.append(c)
	lv.twist = []
	return added


## Добавка к норме ходов: k комнат не на месте. План в этот момент заполнен целиком,
## поэтому первый ход — всегда снять комнату: k + 1 (k = 0 — ничего не нужно).
static func extra_moves(off: int) -> int:
	return off + 1 if off > 0 else 0


## Уровень со всеми желаниями (видимыми и скрытыми) — копия.
static func full(lv):
	var f = PlanLevel.from_dict(lv.to_dict())
	f.conditions.append_array(f.twist)
	f.twist = []
	return f


## Наименьшее число комнат не на своих местах относительно решений полного заказа.
## Одинаковые неупомянутые комнаты взаимозаменяемы.
static func rework(lv, layout: Array) -> int:
	var f = full(lv)
	var s = LayoutSolver.new()
	s.store_solutions = 16
	s.max_solutions = 16
	s.time_limit_ms = 300
	var sols: Array = s.solve(f)["stored"]
	if sols.is_empty() and not f.solution.is_empty():
		sols = [f.solution]
	var refd := LayoutSolver.referenced_rooms(f)
	var best: int = f.rooms.size()
	for sol in sols:
		best = mini(best, _diff(f, refd, sol, layout))
	return best


static func _diff(f, refd: Dictionary, sol: Array, layout: Array) -> int:
	var want := {}  # ключ группы -> {прямоугольник: сколько}
	for r in f.rooms.size():
		var key := LayoutSolver.group_key(f, r, refd)
		var rect: Rect2i = f.room_rect(r, sol[r])
		if not want.has(key):
			want[key] = {}
		want[key][rect] = int(want[key].get(rect, 0)) + 1
	var off := 0
	for r in f.rooms.size():
		var p = layout[r] if r < layout.size() else null
		var key := LayoutSolver.group_key(f, r, refd)
		if p == null:
			off += 1
			continue
		var rect: Rect2i = f.room_rect(r, p)
		var m: Dictionary = want[key]
		if int(m.get(rect, 0)) > 0:
			m[rect] = int(m[rect]) - 1
		else:
			off += 1
	return off
