## Оценка сложности уровня v0 (docs/GAME_DESIGN.md, раздел 3).
## Признаки → взвешенная сумма (raw); по набору уровней raw переводится в 1..10
## по децилям (tools/gen_levels.gd). Веса стартовые, калибруются ботом позже.
extends RefCounted

const LayoutSolver = preload("res://game/logic/layout_solver.gd")

const WEIGHTS := {
	"rooms": 0.5,         ## комнат в лотке
	"tilings_log2": 0.6,  ## log2 раскладок без условий — неоднозначность упаковки
	"conds": 0.4,         ## условий клиента
	"graph_conds": 0.8,   ## условий на граф комнат (дальность, «не через», мокрые зоны)
	"solver_log10": 1.0,  ## log10 узлов решателя с условиями
	"solutions": -0.5,    ## чем больше решений, тем проще
}
const GRAPH := ["far", "avoid", "wet"]


## tilings — число раскладок без условий (генератор уже знает его).
static func features(lv, tilings: int, solutions: int) -> Dictionary:
	var graph := 0
	for c in lv.conditions:
		if GRAPH.has(String(c["type"])):
			graph += 1
	var s = LayoutSolver.new()
	s.store_solutions = 0
	s.node_limit = 5000000
	var res: Dictionary = s.solve(lv)
	return {
		"rooms": lv.rooms.size(),
		"tilings_log2": log(maxf(1.0, float(tilings))) / log(2.0),
		"conds": lv.conditions.size(),
		"graph_conds": graph,
		"solver_log10": log(maxf(1.0, float(res["nodes"]))) / log(10.0),
		"solutions": solutions,
	}


static func raw(f: Dictionary) -> float:
	var v := 0.0
	for k in WEIGHTS:
		v += WEIGHTS[k] * float(f[k])
	return snappedf(v, 0.01)
