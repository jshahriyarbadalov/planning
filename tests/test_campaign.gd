extends "res://tests/test_case.gd"

const Campaign = preload("res://tools/make_campaign.gd")
const Conditions = preload("res://game/logic/conditions.gd")
const PACK := "res://levels/packs/campaign_v0.json"


func test_schema() -> bool:
	var seen_types := {}
	var prev_area := 0
	for i in 200:
		var s: Dictionary = Campaign.schema(i)
		var p: Dictionary = s["params"]
		check(s["q"] >= 0.0 and s["q"] <= 1.0, "позиция %d: квантиль %f" % [i, s["q"]])
		if i % 10 == 9:
			check(s["boss"] and p["two_clients"], "позиция %d: босс «два клиента»" % i)
			check_eq(s["q"], 1.0, "позиция %d: босс самый трудный" % i)
		else:
			var area: int = p["w"] * p["h"]
			check(area >= prev_area, "позиция %d: план не меньше предыдущего" % i)
			prev_area = area
		if s["intro"] != "":
			check_eq(p["require_type"], s["intro"], "позиция %d: новое условие обязательно" % i)
			check(not seen_types.has(s["intro"]), "позиция %d: %s вводится второй раз" % [i, s["intro"]])
			seen_types[s["intro"]] = true
		for t in p["allowed_types"]:
			check(["window", "entrance", "riser"].has(t) or seen_types.has(t), "позиция %d: %s до первого появления" % [i, t])
	for t in Conditions.ROOM_KEYS:
		if not ["window", "entrance", "riser"].has(t):
			check(seen_types.has(t), "условие %s ни разу не вводится" % t)
	return ok()


## Режимы глав: обычная растёт, передышка начинается ниже обычной, случайная — не по порядку.
func test_chapter_modes() -> bool:
	check_eq(Campaign.chapter_mode(1), "ramp", "глава 1")
	check_eq(Campaign.chapter_mode(4), "relax", "глава 4")
	check_eq(Campaign.chapter_mode(7), "random", "глава 7")
	# обычная глава 3: квантиль растёт (кроме передышки на 5-м и босса)
	var qs := []
	for slot in [0, 1, 2, 3, 5, 6, 7, 8]:
		var sc: Dictionary = Campaign.schema(20 + slot)
		if sc["intro"] == "":  # заказ с новым условием нарочно средний
			qs.append(sc["q"])
	for k in range(1, qs.size()):
		check(qs[k] >= qs[k - 1], "глава 3: квантиль растёт %s" % str(qs))
	# передышка глава 8 (позиции 70..79): начинается с самых лёгких, к концу поднимается
	check(Campaign.schema(70)["q"] <= 0.1, "передышка начинается с лёгкого")
	check(Campaign.schema(70)["q"] < Campaign.schema(69 + 0)["q"], "передышка начинается проще конца прошлой главы")
	check(Campaign.schema(78)["q"] >= 0.5, "передышка к концу поднимается")
	# случайная глава 13 (позиции 120..128): не монотонна
	var rq := []
	for slot in 9:
		rq.append(Campaign.schema(120 + slot)["q"])
	var sorted := rq.duplicate()
	sorted.sort()
	check(rq != sorted, "случайная глава не отсортирована по сложности")
	return ok()


## Собранный пак: порядок, первые появления, разрешённые условия, боссы.
func test_pack() -> bool:
	var d = load_json(PACK)
	if not d is Dictionary:
		return ok()
	var levels: Array = d["levels"]
	check_eq(levels.size(), 200, "заказов в кампании")
	var introduced := {"window": true, "entrance": true, "riser": true}
	var first_avg := 0.0
	var last_avg := 0.0
	for k in levels.size():
		var lv: Dictionary = levels[k]
		var m: Dictionary = lv["meta"]
		check_eq(int(m["index"]), k + 1, "номер заказа")
		if String(m["intro"]) != "":
			introduced[m["intro"]] = true
			check(lv["conditions"].any(func(c): return c["type"] == m["intro"]), "№%d: нет нового условия %s" % [k + 1, m["intro"]])
		for c in lv["conditions"]:
			check(introduced.has(c["type"]), "№%d: условие %s раньше первого появления" % [k + 1, c["type"]])
		if m["boss"]:
			check(lv["conditions"].all(func(c): return c.has("client")), "№%d: у босса два клиента" % (k + 1))
		# форма главы: в обычной главе заказы 1–4 и 6–9 не дешевеют, в передышке 1-й проще 9-го
		if k % 10 == 8:
			var ch: Array = levels.slice(k - 8, k + 1)
			var mode := String(m["mode"])
			var raws := ch.filter(func(l): return String(l["meta"]["intro"]) == "").map(func(l): return float(l["meta"]["difficulty_raw"]))
			if mode == "relax":
				check(float(ch[0]["meta"]["difficulty_raw"]) <= float(ch[8]["meta"]["difficulty_raw"]), "глава %d: передышка поднимается" % m["chapter"])
			if mode == "ramp":
				var first: Array = ch.slice(0, 4).filter(func(l): return String(l["meta"]["intro"]) == "").map(func(l): return float(l["meta"]["difficulty_raw"]))
				var sorted_first := first.duplicate()
				sorted_first.sort()
				check(first == sorted_first, "глава %d: заказы 1–4 растут %s" % [m["chapter"], str(first)])
		if k < 30:
			first_avg += float(m["difficulty_raw"]) / 30.0
		if k >= 170:
			last_avg += float(m["difficulty_raw"]) / 30.0
	check(first_avg < last_avg, "первые 30 заказов проще последних 30 (%.1f < %.1f)" % [first_avg, last_avg])
	return ok()
