## Генерация набора уровней и отчёт: godot --headless -s tools/gen_levels.gd [-- на_размер]
## Пишет levels/packs/gen_v0.json и docs/reports/levels_v0.md.
## Каждый уровень перепроверяется независимо: решатель с условиями (а не список
## раскладок генератора), необходимость каждого условия, жадный бот.
extends SceneTree

const PlanLevel = preload("res://game/logic/plan_level.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")
const LayoutGenerator = preload("res://game/logic/layout_generator.gd")
const GreedyBot = preload("res://game/logic/greedy_bot.gd")

const SIZES := [[5, 5, 4, 5], [6, 6, 5, 6], [6, 7, 6, 7], [7, 8, 7, 8], [7, 9, 8, 9]]  ## w, h, комнат от, до


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var per := int(args[0]) if args.size() > 0 else 40
	var levels := []
	var by_size := {}
	var rejected := {}
	var t_start := Time.get_ticks_msec()
	for si in SIZES.size():
		var sz: Array = SIZES[si]
		var key := "%d×%d" % [sz[0], sz[1]]
		by_size[key] = {"levels": [], "gen_ms": [], "attempts": [], "missing": 0, "recheck_fail": []}
		for k in per:
			var p := {"w": sz[0], "h": sz[1], "rooms_min": sz[2], "rooms_max": sz[3]}
			p["shape"] = "L" if k % 3 == 2 else "rect"
			p["two_clients"] = k % 10 == 9
			var g = LayoutGenerator.new(p)
			var seed_value := 20261215 + si * 1000 + k
			var lv = g.generate(seed_value)
			for r in g.stats["rejected"]:
				rejected[r] = int(rejected.get(r, 0)) + int(g.stats["rejected"][r])
			if lv == null:
				by_size[key]["missing"] += 1
				continue
			var problems := _recheck(lv)
			if not problems.is_empty():
				by_size[key]["recheck_fail"].append("seed %d: %s" % [seed_value, ", ".join(problems)])
			lv.meta["size"] = key
			lv.meta["shape"] = p["shape"]
			lv.meta["boss"] = p["two_clients"]
			by_size[key]["levels"].append(lv)
			by_size[key]["gen_ms"].append(lv.meta["gen_ms"])
			by_size[key]["attempts"].append(lv.meta["attempts"])
			levels.append(lv)
		printerr("%s: %d уровней" % [key, by_size[key]["levels"].size()])
	# сложность 1..10 — децили raw по всему набору
	var raws := levels.map(func(l): return l.meta["difficulty_raw"])
	raws.sort()
	for lv in levels:
		var pos := raws.bsearch(lv.meta["difficulty_raw"], false) - 1
		lv.meta["difficulty"] = clampi(1 + int(10.0 * float(pos) / float(levels.size())), 1, 10)
	var pack := {"version": 1, "generated": Time.get_date_string_from_system(), "levels": levels.map(func(l): return l.to_dict())}
	DirAccess.make_dir_recursive_absolute("res://levels/packs")
	var f := FileAccess.open("res://levels/packs/gen_v0.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(pack, " ", false))
	f = null
	_report(levels, by_size, rejected, per, Time.get_ticks_msec() - t_start)
	quit(0)


func _solve(lv) -> int:
	var s = LayoutSolver.new()
	s.store_solutions = 0
	s.node_limit = 20000000
	var r: Dictionary = s.solve(lv)
	return -1 if r["aborted"] else int(r["solutions"])


func _recheck(lv) -> Array:
	var out := []
	if not lv.validate().is_empty():
		out.append("validate")
	if not Conditions.evaluate(lv, lv.solution)["win"]:
		out.append("решение не выигрывает")
	var n := _solve(lv)
	if n != int(lv.meta["solutions"]) or n < 1 or n > 2:
		out.append("решений %d (генератор: %d)" % [n, lv.meta["solutions"]])
	for i in lv.conditions.size():
		var lv2 = PlanLevel.from_dict(lv.to_dict())
		lv2.conditions.remove_at(i)
		var m := _solve(lv2)
		if m >= 0 and m <= n:
			out.append("лишнее условие %d" % i)
	if GreedyBot.play(lv)["win"]:
		out.append("жадный бот выигрывает")
	return out


func _report(levels: Array, by_size: Dictionary, rejected: Dictionary, per: int, total_ms: int) -> void:
	var md := "# Отчёт: %d сгенерированных уровней «Планировки» (P-04)\n\n" % levels.size()
	md += "Сгенерировано: %s, Godot %s, облачная машина (не телефон). Всего %.1f с.\n\n" % [Time.get_date_string_from_system(), Engine.get_version_info()["string"], total_ms / 1000.0]
	var fails := 0
	for key in by_size:
		fails += by_size[key]["recheck_fail"].size()
	md += "**Независимая перепроверка:** %d из %d уровней прошли (корректность, задуманное решение выигрывает, решатель с условиями даёт 1–2 решения и столько же, сколько генератор, каждое условие необходимо, жадный бот проигрывает). Провалов: %d.\n\n" % [levels.size() - fails, levels.size(), fails]
	md += "Каждый 3-й уровень — Г-образный контур, каждый 10-й — босс «два клиента».\n\n"
	md += "## По размерам\n\n| Размер | Уровней | Не получилось | Время, мс (медиана / макс) | Попыток (медиана) | Раскладок без условий (медиана / макс) | Решений 1 / 2 | Условий (медиана) | Сложность 1..10 (медиана) |\n|---|---|---|---|---|---|---|---|---|\n"
	for key in by_size:
		var b: Dictionary = by_size[key]
		var lv_list: Array = b["levels"]
		var til := lv_list.map(func(l): return l.meta["tilings"])
		var cnd := lv_list.map(func(l): return l.conditions.size())
		var dif := lv_list.map(func(l): return l.meta["difficulty"])
		var one := lv_list.filter(func(l): return l.meta["solutions"] == 1).size()
		md += "| %s | %d | %d | %s / %s | %s | %s / %s | %d / %d | %s | %s |\n" % [key, lv_list.size(), b["missing"], _med(b["gen_ms"]), _max(b["gen_ms"]), _med(b["attempts"]), _med(til), _max(til), one, lv_list.size() - one, _med(cnd), _med(dif)]
	md += "\n## Типы условий\n\n| Условие | Сколько раз | Доля уровней |\n|---|---|---|\n"
	var freq := {}
	var in_levels := {}
	for lv in levels:
		var seen := {}
		for c in lv.conditions:
			var t := String(c["type"])
			freq[t] = int(freq.get(t, 0)) + 1
			seen[t] = true
		for t in seen:
			in_levels[t] = int(in_levels.get(t, 0)) + 1
	var types := freq.keys()
	types.sort_custom(func(a, b): return freq[a] > freq[b])
	for t in types:
		md += "| %s | %d | %d%% |\n" % [t, freq[t], int(round(100.0 * in_levels[t] / levels.size()))]
	md += "\n## Почему отбрасывались попытки\n\n| Причина | Попыток |\n|---|---|\n"
	var rk := rejected.keys()
	rk.sort_custom(func(a, b): return rejected[a] > rejected[b])
	for r in rk:
		md += "| %s | %d |\n" % [r, rejected[r]]
	md += "\n## Сложность по размерам (сколько уровней в каждом дециле)\n\n| Размер | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |\n|---|---|---|---|---|---|---|---|---|---|---|\n"
	for key in by_size:
		var row := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
		for lv in by_size[key]["levels"]:
			row[int(lv.meta["difficulty"]) - 1] += 1
		md += "| %s | %s |\n" % [key, " | ".join(row.map(func(v): return str(v)))]
	if fails > 0:
		md += "\n## Провалы перепроверки\n\n"
		for key in by_size:
			for s in by_size[key]["recheck_fail"]:
				md += "- %s %s\n" % [key, s]
	md += "\nВоспроизвести: `godot --headless -s tools/gen_levels.gd -- %d`.\n" % per
	var f := FileAccess.open("res://docs/reports/levels_v0.md", FileAccess.WRITE)
	f.store_string(md)
	printerr(md)


func _med(a: Array) -> String:
	if a.is_empty():
		return "—"
	var b := a.duplicate()
	b.sort()
	return str(b[b.size() / 2])


func _max(a: Array) -> String:
	var m := 0
	for v in a:
		m = maxi(m, int(v))
	return str(m)
