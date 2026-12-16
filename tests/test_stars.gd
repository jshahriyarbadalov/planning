extends "res://tests/test_case.gd"

const Stars = preload("res://game/logic/stars.gd")


func test_thresholds() -> bool:
	check_eq(Stars.stars(5, 5), 3, "минимум — три звезды")
	check_eq(Stars.stars(4, 5), 3, "меньше минимума не бывает, но тоже три")
	check_eq(Stars.stars(6, 5), 2, "чуть больше — две")
	check_eq(Stars.stars(8, 5), 2, "5 + max(2, 3) = 8 — ещё две")
	check_eq(Stars.stars(9, 5), 1, "больше — одна")
	check_eq(Stars.two_star_limit(2), 4, "маленький заказ: запас не меньше 2")
	check_eq(Stars.two_star_limit(9), 14, "9 комнат: 9 + 5")
	return ok()
