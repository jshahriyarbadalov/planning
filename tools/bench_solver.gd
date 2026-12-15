## Замер скорости решателя: godot --headless -s tools/bench_solver.gd [-- seeds]
## Пишет docs/reports/solver_bench.md. Машина — та, где запущено (не телефон).
extends SceneTree

const RandomPlans = preload("res://tools/random_plans.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")

const SIZES := [[5, 5, 5], [6, 8, 7], [7, 9, 9]]  ## w, h, комнат
const TIME_LIMIT_MS := 5000


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := int(args[0]) if args.size() > 0 else 8
	var md := "# Замер решателя (P-03)\n\n"
	md += "Сгенерировано: %s. Godot %s, машина: облачная Linux x86_64 (не телефон). Предел %d мс на один перебор.\n\n" % [Time.get_date_string_from_system(), Engine.get_version_info()["string"], TIME_LIMIT_MS]
	md += "Планы — случайный разрез прямоугольника (`tools/random_plans.gd`), 4 условия, верные для известного решения, стояк над планом. По %d планов на строку.\n\n" % seeds
	for min_side in [2, 1]:
		md += "## Мин. сторона комнаты %d%s\n\n" % [min_side, " (узкие комнаты 1×k разрешены)" if min_side == 1 else ""]
		md += "| Размер | Комнат | Раскладок без условий (медиана) | Время без условий, мс (медиана / макс) | Не досчитано | Решений с условиями (медиана) | Время с условиями, мс (медиана / макс) | Не досчитано |\n"
		md += "|---|---|---|---|---|---|---|---|\n"
		for sz in SIZES:
			var t_all := []
			var t_cond := []
			var n_all := []
			var n_cond := []
			var ab_all := 0
			var ab_cond := 0
			for k in seeds:
				var lv = RandomPlans.make(500 + k * 7 + min_side, sz[0], sz[1], sz[2], 4, true, true, min_side)
				var s1 = LayoutSolver.new()
				s1.use_conditions = false
				s1.node_limit = 1 << 40
				s1.time_limit_ms = TIME_LIMIT_MS
				var r1: Dictionary = s1.solve(lv)
				t_all.append(r1["time_ms"])
				n_all.append(r1["solutions"])
				if r1["aborted"]:
					ab_all += 1
				var s2 = LayoutSolver.new()
				s2.node_limit = 1 << 40
				s2.time_limit_ms = TIME_LIMIT_MS
				var r2: Dictionary = s2.solve(lv)
				t_cond.append(r2["time_ms"])
				n_cond.append(r2["solutions"])
				if r2["aborted"]:
					ab_cond += 1
			md += "| %d×%d | %d | %s | %s / %s | %d из %d | %s | %s / %s | %d из %d |\n" % [
				sz[0], sz[1], sz[2], _med(n_all), _med(t_all), _max(t_all), ab_all, seeds,
				_med(n_cond), _med(t_cond), _max(t_cond), ab_cond, seeds]
			print("min_side=%d %dx%d готово" % [min_side, sz[0], sz[1]])
		md += "\n"
	md += "Воспроизвести: `godot --headless -s tools/bench_solver.gd -- %d`.\n" % seeds
	DirAccess.make_dir_recursive_absolute("res://docs/reports")
	var f := FileAccess.open("res://docs/reports/solver_bench.md", FileAccess.WRITE)
	f.store_string(md)
	print(md)
	quit(0)


func _med(a: Array) -> String:
	var b := a.duplicate()
	b.sort()
	return str(b[b.size() / 2])


func _max(a: Array) -> String:
	var m := 0
	for v in a:
		m = maxi(m, int(v))
	return str(m)
