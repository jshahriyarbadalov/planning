## Кампания: 20 глав × 10 заказов, от лёгкого к сложному.
##   godot --headless -s tools/make_campaign.gd [-- кандидатов_на_позицию]
## Пишет levels/packs/campaign_v0.json и docs/reports/campaign_v0.md.
##
## Схема позиции i (0..199): глава i / 10, место в главе i % 10.
##  - Размер растёт по главам: 5×5 → 6×6 → 6×7 → 7×8 → 7×9.
##  - Условия вводятся по одному (INTRO): в позиции первого появления это условие
##    обязано быть в уровне, раньше его не бывает. Окно, вход и стояк — из обучения.
##  - Кандидаты всех обычных заказов главы складываются в общий пул и сортируются
##    по оценке; заказ берёт уровень с нужного места пула (квантиль). Так форма
##    сложности внутри главы задаётся явно: рост, передышка, случайная. 5-й заказ
##    обычной главы — передышка, 10-й — босс (самый трудный, «два клиента», размер
##    на ступень больше). Заказ с новым условием выбирается из своих кандидатов.
##  - Режим главы (RELAX_CHAPTERS, RANDOM_CHAPTERS) меняет квантиль внутри главы.
## Всё детерминировано: тот же код — тот же пак.
extends SceneTree

const SeededRng = preload("res://addons/master_core/rng/seeded_rng.gd")
const LayoutGenerator = preload("res://game/logic/layout_generator.gd")
const LayoutSolver = preload("res://game/logic/layout_solver.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const GreedyBot = preload("res://game/logic/greedy_bot.gd")

const CHAPTERS := 20
## Блоки размеров: [первая глава, w, h, комнат от, до]
const SIZE_BLOCKS := [[0, 5, 5, 4, 5], [2, 6, 6, 5, 6], [5, 6, 7, 6, 7], [9, 7, 8, 7, 8], [14, 7, 9, 8, 9]]
const BASE_TYPES := ["window", "entrance", "riser"]
## Позиция первого появления условия.
const INTRO := {3: "adjacent", 12: "not_adjacent", 23: "sun", 34: "far", 47: "avoid", 63: "wet"}
## Режимы глав (номер главы с 1): передышка — сложность падает до нормы и снова растёт;
## случайная — сложность заказа выпадает случайно (детерминированно от номера).
## Остальные главы — обычные: сложность растёт.
const RELAX_CHAPTERS := [4, 8, 12, 16]
const RANDOM_CHAPTERS := [7, 13, 19]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var per := int(args[0]) if args.size() > 0 else 6
	var levels := []
	var rows := []
	var t0 := Time.get_ticks_msec()
	for ch in CHAPTERS:
		# кандидаты обычных заказов главы — в общий пул; новое условие и босс — отдельно
		var pool := []
		var own := {}
		for slot in 10:
			var i := ch * 10 + slot
			var sch := schema(i)
			var cands := _candidates(i, sch, per)
			if sch["boss"] or sch["intro"] != "":
				own[slot] = cands
			else:
				pool.append_array(cands)
		pool.sort_custom(func(a, b): return a.meta["difficulty_raw"] < b.meta["difficulty_raw"])
		var used := {}
		for slot in 10:
			var i := ch * 10 + slot
			var sch := schema(i)
			var lv = null
			if own.has(slot):
				var c: Array = own[slot]
				c.sort_custom(func(a, b): return a.meta["difficulty_raw"] < b.meta["difficulty_raw"])
				if not c.is_empty():
					lv = c[clampi(int(round(sch["q"] * (c.size() - 1))), 0, c.size() - 1)]
			elif not pool.is_empty():
				var want := clampi(int(round(sch["q"] * (pool.size() - 1))), 0, pool.size() - 1)
				var best := -1
				for d in pool.size():
					for k in [want - d, want + d]:
						if k >= 0 and k < pool.size() and not used.has(k):
							best = k
							break
					if best >= 0:
						break
				used[best] = true
				lv = pool[best]
			if lv == null:
				printerr("позиция %d: нет уровня" % i)
				rows.append({"i": i, "missing": true})
				continue
			lv.meta["index"] = i + 1
			lv.meta["chapter"] = ch + 1
			lv.meta["boss"] = sch["boss"]
			lv.meta["intro"] = sch["intro"]
			lv.meta["mode"] = sch["mode"]
			levels.append(lv)
			rows.append({"i": i})
		printerr("глава %d готова, %.0f с" % [ch + 1, (Time.get_ticks_msec() - t0) / 1000.0])
	var pack := {"version": 1, "generated": Time.get_date_string_from_system(), "levels": levels.map(func(l): return l.to_dict())}
	var f := FileAccess.open("res://levels/packs/campaign_v0.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(pack, " ", false))
	f = null
	_report(levels, rows, per, Time.get_ticks_msec() - t0)
	quit(0)


func _candidates(i: int, sch: Dictionary, per: int) -> Array:
	var out := []
	var seed_value := 9000000 + i * 1000
	var tries := 0
	while out.size() < per and tries < per * 6:
		var g = LayoutGenerator.new(sch["params"])
		var lv = g.generate(seed_value + tries)
		tries += 1
		if lv != null:
			out.append(lv)
	return out


## Параметры позиции i. Отдельная функция — её проверяют тесты.
static func schema(i: int) -> Dictionary:
	var ch := i / 10
	var slot := i % 10
	var boss := slot == 9
	var bi := 0
	for b in SIZE_BLOCKS.size():
		if ch >= SIZE_BLOCKS[b][0]:
			bi = b
	var blk: Array = SIZE_BLOCKS[mini(bi + 1, SIZE_BLOCKS.size() - 1)] if boss else SIZE_BLOCKS[bi]
	# обычные заказы главы берут условия, введённые ДО главы: их кандидаты идут в общий
	# пул главы и могут встать на любое место в ней
	var allowed := BASE_TYPES.duplicate()
	var intro := ""
	for pos in INTRO:
		if pos < ch * 10 or pos == i:
			allowed.append(INTRO[pos])
		if pos == i:
			intro = INTRO[pos]
	# прогресс главы внутри блока одного размера (0..1) → квантиль в пуле главы
	var first_ch: int = SIZE_BLOCKS[bi][0]
	var last_ch: int = SIZE_BLOCKS[bi + 1][0] - 1 if bi + 1 < SIZE_BLOCKS.size() else CHAPTERS - 1
	var pr := float(ch - first_ch) / maxf(1.0, float(last_ch - first_ch))
	var mode := chapter_mode(ch + 1)
	var t := float(slot) / 8.0
	var q := 0.1 + 0.5 * pr + 0.4 * t                 # рост: от лёгкого к трудному
	if mode == "relax":
		q = 0.05 + (0.5 + 0.5 * pr - 0.05) * t         # с «нормы» вниз — и обратно вверх
	elif mode == "random":
		q = 0.1 + 0.8 * float(SeededRng.fnv1a32("chapter-q-%d" % i) % 1001) / 1000.0
	if slot == 4 and mode == "ramp":
		q = maxf(0.0, q - 0.3)  # передышка внутри главы
	if intro != "":
		q = 0.5                 # среди своих кандидатов — средний
	if boss:
		q = 1.0
	q = clampf(q, 0.0, 1.0)
	var p := {
		"w": blk[1], "h": blk[2], "rooms_min": blk[3], "rooms_max": blk[4],
		"shape": "L" if slot % 3 == 2 else "rect",
		"two_clients": boss,
		"allowed_types": allowed,
		"require_type": intro,
		"conds_min": 3 if boss else 2,
	}
	return {"params": p, "q": q, "boss": boss, "intro": intro, "mode": mode}


static func chapter_mode(chapter: int) -> String:
	if RELAX_CHAPTERS.has(chapter):
		return "relax"
	if RANDOM_CHAPTERS.has(chapter):
		return "random"
	return "ramp"


func _report(levels: Array, rows: Array, per: int, ms: int) -> void:
	var md := "# Кампания v0: %d заказов от лёгкого к сложному (P-04b)\n\n" % levels.size()
	md += "Сгенерировано: %s, Godot %s, облачная машина. %d кандидатов на позицию, всего %.0f с.\n\n" % [Time.get_date_string_from_system(), Engine.get_version_info()["string"], per, ms / 1000.0]
	var fails := 0
	for lv in levels:
		var s = LayoutSolver.new()
		s.store_solutions = 0
		var n: int = s.solve(lv)["solutions"]
		if n < 1 or n > 2 or not Conditions.evaluate(lv, lv.solution)["win"] or GreedyBot.play(lv)["win"]:
			fails += 1
	md += "**Перепроверка:** %d из %d уровней решаемы (1–2 решения по решателю), задуманное решение выигрывает, жадный бот проигрывает. Провалов: %d.\n\n" % [levels.size() - fails, levels.size(), fails]
	md += "Перед кампанией — 5 уроков обучения (`levels/tutorial/lessons.json`): без пустот, поворот, окно, вход, стояк.\n\n"
	md += "## Главы\n\n| Глава | Режим | Размер (обычный / босс) | Оценка: мин / средн / макс | Оценки заказов 1→10 | Средн. условий | Новое условие |\n|---|---|---|---|---|---|---|\n"
	for ch in CHAPTERS:
		var part := levels.filter(func(l): return l.meta["chapter"] == ch + 1)
		if part.is_empty():
			continue
		var raws := part.map(func(l): return float(l.meta["difficulty_raw"]))
		var mn: float = raws.min()
		var mx: float = raws.max()
		var avg := 0.0
		var cavg := 0.0
		for l in part:
			avg += l.meta["difficulty_raw"]
			cavg += l.conditions.size()
		avg /= part.size()
		cavg /= part.size()
		var intros := part.filter(func(l): return l.meta["intro"] != "").map(func(l): return "%s (№%d)" % [l.meta["intro"], l.meta["index"]])
		var normal = part[0]
		var boss_l = part[part.size() - 1]
		var seq := " ".join(part.map(func(l): return "%.0f" % l.meta["difficulty_raw"]))
		var mode_name: String = {"ramp": "рост", "relax": "передышка", "random": "случайная"}[part[0].meta["mode"]]
		md += "| %d | %s | %d×%d / %d×%d | %.1f / %.1f / %.1f | %s | %.1f | %s |\n" % [ch + 1, mode_name, normal.w, normal.h, boss_l.w, boss_l.h, mn, avg, mx, seq, cavg, ", ".join(intros)]
	var missing := rows.filter(func(r): return r.get("missing", false)).size()
	if missing > 0:
		md += "\nПозиций без уровня: %d.\n" % missing
	md += "\nОценка — `difficulty_raw` (стартовые веса, не откалиброваны по человеку). Внутри главы она растёт, 5-й заказ — передышка, 10-й — босс.\n\nВоспроизвести: `godot --headless -s tools/make_campaign.gd -- %d`.\n" % per
	var f := FileAccess.open("res://docs/reports/campaign_v0.md", FileAccess.WRITE)
	f.store_string(md)
	printerr(md)
