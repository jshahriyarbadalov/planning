## «Клиент передумал» (P-11): в каждой главе с 3-й один заказ получает скрытое
## желание — клиент добавит его, когда выполнены все видимые.
##   godot --headless -s tools/add_twists.gd
## Правит levels/packs/campaign_v0.json на месте (повторный запуск сначала
## возвращает скрытые желания в список, результат тот же).
##
## Выбор: в заказе с желаниями S пробуем убрать одно желание t. Без него у заказа
## m решений (S \ t); из них часть случайно выполняет и t. Нужен t, который игрок,
## решив видимое, скорее всего НЕ выполнил: m ≥ 3 и доля таких решений ≤ 1/3.
## Комнаты из t не должны стать «одинаковыми» без t — иначе доля врёт.
## Для разнообразия сначала — тип желания, который скрывали реже; затем меньшая доля. Боссы и заказы с новым условием не трогаем.
extends SceneTree

const PlanLevel = preload("res://game/logic/plan_level.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const JsonIo = preload("res://addons/master_core/level/json_io.gd")

const PACK := "res://levels/packs/campaign_v0.json"
const FIRST_CHAPTER := 3
const SLOTS := [6, 5, 7, 3, 8, 2]   ## места в главе по порядку предпочтения (с 0)
const MAX_FRAC := 0.34
const MIN_PHASE1 := 3


func _init() -> void:
	var d: Dictionary = JsonIo.ints(JSON.parse_string(FileAccess.get_file_as_string(PACK)))
	var levels: Array = d["levels"]
	for ld in levels:
		if ld.has("twist"):
			(ld["conditions"] as Array).append_array(ld["twist"])
			ld.erase("twist")
			(ld["meta"] as Dictionary).erase("twist")
	var done := 0
	var used := {}
	for ch in range(FIRST_CHAPTER - 1, 20):
		var picked := false
		for slot in SLOTS:
			var ld: Dictionary = levels[ch * 10 + slot]
			var m: Dictionary = ld["meta"]
			if m["boss"] or String(m["intro"]) != "":
				continue
			var best := pick(PlanLevel.from_dict(ld), used)
			if best.is_empty():
				continue
			var k: int = best["k"]
			var conds: Array = ld["conditions"]
			ld["twist"] = [conds[k]]
			used[conds[k]["type"]] = int(used.get(conds[k]["type"], 0)) + 1
			conds.remove_at(k)
			m["twist"] = {"phase1_solutions": best["m"], "frac": snappedf(best["frac"], 0.01)}
			print("глава %d, заказ %d: передумал «%s», решений без него %d, доля %.2f" % [ch + 1, slot + 1, ld["twist"][0]["type"], best["m"], best["frac"]])
			picked = true
			done += 1
			break
		if not picked:
			printerr("глава %d: подходящего заказа нет" % (ch + 1))
	var f := FileAccess.open(PACK, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, " ", false))
	f = null
	print("заказов с «передумал»: %d" % done)
	quit(0)


## Лучшее скрываемое желание: {"k", "m", "frac"} или {}.
static func pick(lv, used: Dictionary = {}) -> Dictionary:
	var best := {}
	if lv.conditions.size() < 2:
		return best
	for k in lv.conditions.size():
		var r := score(lv, k)
		if r.is_empty():
			continue
		r["u"] = int(used.get(lv.conditions[k]["type"], 0))
		if best.is_empty() or [r["u"], r["frac"], r["m"]] < [best["u"], best["frac"], best["m"]]:
			best = r
	return best


## Оценка скрытия желания k: {"k", "m", "frac"} или {}, если не годится.
static func score(lv, k: int) -> Dictionary:
	var t: Dictionary = lv.conditions[k]
	var part = PlanLevel.from_dict(lv.to_dict())
	part.conditions.remove_at(k)
	# комнаты из t должны остаться различимыми для решателя
	var refd := LayoutSolver.referenced_rooms(part)
	for key in ["room", "a", "b", "via"]:
		if not t.has(key):
			continue
		var r := int(t[key])
		if refd.has(r):
			continue
		var gk := LayoutSolver.group_key(part, r, refd)
		for o in part.rooms.size():
			if o != r and not refd.has(o) and LayoutSolver.group_key(part, o, refd) == gk:
				return {}
	var s = LayoutSolver.new()
	s.store_solutions = 400
	s.max_solutions = 400
	s.time_limit_ms = 20000
	var res: Dictionary = s.solve(part)
	if res["aborted"] or int(res["solutions"]) < MIN_PHASE1:
		return {}
	var hit := 0
	for lay in res["stored"]:
		if Conditions.check_one(lv, t, Conditions.evaluate(lv, lay)):
			hit += 1
	if hit == 0:
		return {}
	var frac := float(hit) / float(res["stored"].size())
	if frac > MAX_FRAC:
		return {}
	return {"k": k, "m": int(res["solutions"]), "frac": frac}
