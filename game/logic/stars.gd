## Звёзды за мастерство (docs/TASKS.md, P-07b). Минимум ходов в заказе — число
## комнат: каждую поставить один раз. Чем ближе к минимуму, тем больше звёзд.
##   ★★★ — ходов не больше, чем комнат;
##   ★★  — не больше, чем комнат + max(2, половина комнат);
##   ★   — решил.
extends RefCounted


static func par(rooms: int) -> int:
	return rooms


static func two_star_limit(rooms: int) -> int:
	return rooms + maxi(2, ceili(rooms / 2.0))


static func stars(moves: int, rooms: int) -> int:
	if moves <= par(rooms):
		return 3
	if moves <= two_star_limit(rooms):
		return 2
	return 1
