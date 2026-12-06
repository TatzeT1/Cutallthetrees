class_name DominoFall
extends RefCounted
## Domino-Fällen (Entscheidung 2026-12-06): Ein sauber von Hand gefällter Baum (Befehl `fell`)
## reißt mit Wahrscheinlichkeit Nachbarn **in Fallrichtung** mit. Die Chance je Nachbar kommt aus
## dem Effekt `domino_chance` der Shop-Artikel `domino_1` bis `domino_3` (10 / 25 / 40 %, kaufbar
## ab der Axt, [member DefsProgress.FX_DOMINO]); die Geometrie steht in `felling.domino`
## ([DefsDomino]). Ohne Lizenz fällt genau ein Baum. Reine Logik, deterministisch: Würfe sind ein
## Hash aus Wald-Seed, Baum, Schlagzähler des Spielers und Kettentiefe (kein Zustand, koop-tauglich,
## weil nur Befehle den Schlagzähler fortschreiben).


## Ergebnis von [method run].
class Result:
	extends RefCounted
	## Mitgefallene Bäume ([ForestCells.TreeInfo]) in Fallreihenfolge (Ziel nicht enthalten).
	var felled: Array = []
	## Gewicht (Ä) je Mitgefallenem, gleiche Reihenfolge.
	var weights: PackedFloat64Array = PackedFloat64Array()
	## Welt-Deltas (R6) für Ziel und Mitgefallene zusammen, wie [member HandFelled.Strike.deltas].
	var deltas: Array = []

	func count() -> int:
		return felled.size()

	func total_weight() -> float:
		var w: float = 0.0
		for x: float in weights:
			w += x
		return w


## Chance (0..1) des Spielers [param p], dass ein Nachbar in Fallrichtung mitfällt.
static func chance(defs: Defs, state: GameState, p: PlayerState) -> float:
	if not defs.felling.domino.enabled or not HandFellRules.enabled(defs):
		return 0.0
	return clampf(Character.base_mods(defs, state, p).f(DefsProgress.FX_DOMINO), 0.0, 1.0)


## true, wenn das Ergebnis des Minigames für die Domino-Kette zählt: sauberer Schnitt, kein
## Schnellfällen. Ein hängender Stamm ([constant HandFellRules.TAG_HANG]) zählt mit: Der Baum im
## Fallweg ist genau der Nachbar, den die Kette mitreißen kann (sonst gäbe es im Wald fast nie
## eine Kette); der Ertragsabzug fürs Hängen bleibt.
static func counts(plan: HandFellRules.Plan, quick: bool) -> bool:
	return plan != null and not quick and plan.outcome == HandFellRules.OUT_CLEAN


## Würfelt die Kette hinter dem schon in [param hand] eingetragenen Zielbaum [param target]
## (Rang [param target_rank], Gewicht [param target_weight]); [param dir] = Fallrichtung (rad).
## Mitgefallene werden in [param hand] eingetragen. [param seed_value] = Wald-Seed,
## [param strikes] = Schlagzähler des Spielers.
static func run(
	g: DefsDomino.DominoDef,
	hand: HandFelled,
	cells: ForestCells,
	target: ForestCells.TreeInfo,
	target_rank: float,
	target_weight: float,
	dir: float,
	p_chance: float,
	seed_value: int,
	strikes: int,
	is_standing: Callable,
	rank_fn: Callable,
	weight_fn: Callable
) -> Result:
	var out: Result = Result.new()
	if p_chance <= 0.0 or not g.enabled:
		return out
	var heading: Vector2 = Vector2.from_angle(dir)
	var min_dot: float = cos(deg_to_rad(g.cone_deg) * 0.5)
	var ranks: Array[float] = [target_rank]
	var weights: Array[float] = [target_weight]
	var trees: Array[ForestCells.TreeInfo] = [target]
	var queue: Array[Array] = [[target, 0]]
	var head: int = 0
	while head < queue.size() and out.felled.size() < g.max_trees:
		var cur: ForestCells.TreeInfo = queue[head][0]
		var depth: int = queue[head][1]
		head += 1
		if depth >= g.max_depth:
			continue
		var odds: float = p_chance * pow(g.follow_mult, float(depth))
		for t: ForestCells.TreeInfo in cells.trees_in_radius(
			cur.wx, cur.wz, g.reach_m, is_standing
		):
			if out.felled.size() >= g.max_trees:
				break
			var v: Vector2 = Vector2(t.wx - cur.wx, t.wz - cur.wz)
			var dist: float = v.length()
			if dist < 1e-6 or v.dot(heading) / dist < min_dot:
				continue
			if roll(seed_value, t.key(), strikes, depth + 1) >= odds:
				continue
			var r: float = rank_fn.call(t)
			var w: float = weight_fn.call(t)
			hand.add_tree(t.key(), r, w)
			out.felled.append(t)
			out.weights.append(w)
			trees.append(t)
			ranks.append(r)
			weights.append(w)
			queue.append([t, depth + 1])
	if not out.felled.is_empty():
		out.deltas = deltas_of(hand, trees, ranks)
	return out


## Gleichverteilter Wurf in [0, 1) für den Nachbarn [param key] auf Kettentiefe [param depth].
static func roll(seed_value: int, key: int, strikes: int, depth: int) -> float:
	var m: int = ForestCells.HASH_MASK
	var h: int = ForestCells.hash32(seed_value & m)
	h = ForestCells.hash32(h ^ ((key ^ (key >> 32)) & m))
	h = ForestCells.hash32(h ^ (strikes & m))
	h = ForestCells.hash32(h ^ (depth & m))
	return float(h & m) / 4294967296.0


## Welt-Deltas (R6) für [param trees] mit Rängen [param ranks]: je Chunk und Rotation eines.
static func deltas_of(
	hand: HandFelled, trees: Array[ForestCells.TreeInfo], ranks: Array[float]
) -> Array:
	var touched: Dictionary[Vector2i, Dictionary] = {}
	for i: int in trees.size():
		var t: ForestCells.TreeInfo = trees[i]
		var ch: Vector2i = ForestCells.chunk_of_cell(t.gx, t.gz)
		var rot: int = hand.rotation_of(ranks[i])
		if not touched.has(ch):
			touched[ch] = {}
		var by_rot: Dictionary = touched[ch]
		if not by_rot.has(rot):
			by_rot[rot] = []
		(by_rot[rot] as Array).append(HandFelled.cell_index(t.gx, t.gz))
	var out: Array = []
	for ch: Vector2i in touched:
		var by_rot: Dictionary = touched[ch]
		for rot: int in by_rot:
			out.append([ch.x, ch.y, hand.revision(ch), rot, by_rot[rot]])
	return out
