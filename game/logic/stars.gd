## Звёзды за мастерство (docs/TASKS.md, P-07b). Минимум ходов в заказе — число
## комнат: каждую поставить один раз. Чем ближе к минимуму, тем больше звёзд.
##   ★★★ — ходов не больше, чем комнат;
##   ★★  — не больше, чем комнат + max(2, половина комнат);
##   ★   — решил.
## extra — добавка к норме, когда клиент передумал (P-11): столько комнат пришлось
## переставить из уже готовой раскладки.
extends RefCounted


static func par(rooms: int, extra: int = 0) -> int:
	return rooms + extra


static func two_star_limit(rooms: int, extra: int = 0) -> int:
	return par(rooms, extra) + maxi(2, ceili(rooms / 2.0))


static func stars(moves: int, rooms: int, extra: int = 0) -> int:
	if moves <= par(rooms, extra):
		return 3
	if moves <= two_star_limit(rooms, extra):
		return 2
	return 1
