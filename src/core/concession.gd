class_name Concession
extends RefCounted
## Kompakte Welt (M5.5b Teil 3, Konzept `docs/FREIE_WELT.md` 0d): Umrechnung zwischen der
## **Konzernstatistik** (gefällt, bis 390 Mrd.) und dem überschaubaren Konzessionsgebiet
## (einige 100.000 Weltbäume) und Baumklassen. Reine Logik, keine Nodes, deterministisch (Regeln
## R1/R5/R6 aus `docs/MULTIPLAYER.md`).
##
## **Statistik → Welt.** C(F) ist das kumulierte „gefällt in der Welt“ (in mittleren Weltbäumen,
## Ä) zu F Statistik-Bäumen:
##   C = F                      für F ≤ A   (ein Weltbaum = ein Baum, Faktor 1)
##   C = A · (1 + ln(F / A))    für F > A   (Faktor N = dF/dC = F / A, steigt mit dem Fortschritt)
## A wird so gelöst, dass C(Ziel) = P (P = Bäume einer Rodung ohne Start-Lichtung).
## Damit läuft die Front über das logarithmische Spiel etwa gleichmäßig, und am Ende ist alles
## gerodet. Ein Baum mit Rang r (0..P, relativ zur Start-Lichtung) fällt bei C = r; der Urwald
## steht vor der Front (r ≥ C). Nichts wächst nach (Paket B1: Plantage entfernt). Alles ist eine
## reine Funktion von C; die Darstellung braucht keine Deltas (R6).

var world: DefsWorld.WorldDef
## Ziel der Statistik (Bäume).
var target: float = 3.9e11
## Bäume einer Rodung ohne Start-Lichtung (Ä).
var pass_trees: float = 1.0
## Knick A der Umrechnung (Statistik-Bäume); 0 = linear (kleine Test-Ziele).
var knee: float = 0.0
## Linearer Faktor, falls das Ziel kleiner als die Weltbäume ist.
var linear: float = 1.0
## Gewicht je Klasse (Holzwert relativ zum Mittel, Ä je Baum).
var weights: PackedFloat32Array = PackedFloat32Array()
var shares: PackedFloat32Array = PackedFloat32Array()
var mean_volume: float = 1.0
## Konzessions-Erweiterungen (vorbereitet, Konzept 0d.5).
var expansions: int = 0
## Versatz des Gesamtstands C (Weltbaum-Äquivalente): [method world_felled] zieht ihn vom
## Gesamtstand ab (der Lauf-Offset einer Welt, [method apply_run]). Der Aufrufer setzt ihn vor
## jeder Rechnung ([method Economy.concession]); 0 = kein Versatz (erster Lauf).
var offset: float = 0.0


## [param w] = Abschnitt "world", [param p_target] = Ziel der Statistik, [param start_trees] =
## Bäume der Start-Lichtung, [param p_expansions] = Konzessions-Erweiterungen (vorbereitet).
func _init(
	w: DefsWorld.WorldDef = null,
	p_target: float = 3.9e11,
	start_trees: float = -1.0,
	p_expansions: int = 0
) -> void:
	world = w if w != null else DefsWorld.default_world()
	target = maxf(p_target, 1.0)
	var start: float = start_trees if start_trees >= 0.0 else default_start_trees()
	expansions = maxi(p_expansions, 0)
	pass_trees = maxf(world_trees(world, expansions) - start, 1.0)
	var total_vol: float = 0.0
	var total_share: float = 0.0
	for c: DefsWorld.TreeClassDef in world.tree_classes:
		total_vol += c.share * c.volume_m3
		total_share += c.share
		shares.append(c.share)
	mean_volume = total_vol / total_share if total_share > 0.0 else 1.0
	for c: DefsWorld.TreeClassDef in world.tree_classes:
		weights.append(c.volume_m3 / mean_volume)
	_solve_knee()


## Konzession aus den Spieldaten; [param world_id] wählt die Welt-Definition ([DefsWorlds], ""
## oder unbekannt = Standard-Welt).
static func from_defs(defs: Defs, p_expansions: int = 0, world_id: String = "") -> Concession:
	var w: DefsWorlds.WorldEntry = defs.get_world(world_id)
	if w == null:
		w = defs.get_world(defs.default_world_id())
	return w.concession(defs, p_expansions)


## Konzession der aktiven Welt von [param state] samt Lauf-Offset ([method apply_run]).
static func for_state(defs: Defs, state: GameState) -> Concession:
	var c: Concession = from_defs(defs, state.concession_expansions, state.active_world)
	c.apply_run(state.run().run_base_felled)
	return c


## Setzt den Lauf-Offset: [param run_base_felled] sind die Statistik-Bäume vor diesem Lauf
## ([member WorldRun.run_base_felled]); die Front beginnt mit jeder Konzession bei null. Gibt
## true zurück, wenn sich der Offset geändert hat.
func apply_run(run_base_felled: float) -> bool:
	var o: float = raw_world(run_base_felled) if run_base_felled > 0.0 else 0.0
	if o == offset:
		return false
	offset = o
	return true


## Bäume der Start-Lichtung (wie [member ForestCells.start_trees]).
static func default_start_trees() -> float:
	return ClearingPattern.DENSITY * PI * ForestCells.CLEARING_RADIUS * ForestCells.CLEARING_RADIUS


## Bäume des Konzessionsgebiets mit [param count] Erweiterungen (Konzept 0d.5,
## vorbereitet: per Skill wächst das Gebiet um [member DefsWorld.WorldDef.expansion_trees]).
static func world_trees(w: DefsWorld.WorldDef, count: int = 0) -> float:
	return w.concession_trees + maxf(float(count), 0.0) * w.expansion_trees


## Ziel des Rodungsmusters ([ClearingPattern]): alle Bäume des Gebiets inklusive Start-Lichtung.
func pattern_target() -> float:
	return world_trees(world, expansions)


## Weltbäume insgesamt (C am Spielende).
func total_world() -> float:
	return pass_trees


func _solve_knee() -> void:
	var total: float = total_world()
	if target <= total:
		knee = 0.0
		linear = total / target
		return
	# A · (1 + ln(T / A)) = total; links steigt in A (0 < A < T).
	var lo: float = 1e-9
	var hi: float = total
	for _i: int in 200:
		var mid: float = (lo + hi) * 0.5
		if mid * (1.0 + log(target / mid)) < total:
			lo = mid
		else:
			hi = mid
	knee = (lo + hi) * 0.5


# --- Statistik <-> Welt ---------------------------------------------------------------------


## Gesamtstand C zu [param felled] Statistik-Bäumen, ohne Kappung beim Ziel (Endlos läuft darüber
## hinaus weiter).
func raw_world(felled: float) -> float:
	var f: float = felled if felled > 0.0 and is_finite(felled) else 0.0
	if knee <= 0.0:
		return f * linear
	if f <= knee:
		return f
	return knee * (1.0 + log(f / knee))


## Umkehrung von [method raw_world] ohne Kappung: Statistik-Bäume bei Gesamtstand [param c].
func raw_stat(c: float) -> float:
	var w: float = maxf(c, 0.0)
	if knee <= 0.0:
		return w / linear
	if w <= knee:
		return w
	return knee * exp(w / knee - 1.0)


## Statistik-Bäume, bei denen alles gerodet ist (Front am Ende) beim Versatz [member offset];
## die Crews fällen darüber hinaus nichts mehr.
func urwald_cap() -> float:
	return raw_stat(total_world() + offset) if offset > 0.0 else target


## Rang der Rodungsfront (Ä) zu [param felled] Statistik-Bäumen: Gesamtstand abzüglich des
## Versatzes ([member offset]), nie über dem Ende.
func world_felled(felled: float) -> float:
	var f: float = felled if felled > 0.0 and is_finite(felled) else 0.0
	if offset <= 0.0:
		if knee <= 0.0:
			return minf(f * linear, total_world())
		if f >= target:
			return total_world()
		if f <= knee:
			return f
		return minf(knee * (1.0 + log(f / knee)), total_world())
	return clampf(raw_world(f) - offset, 0.0, total_world())


## Umkehrung: Statistik-Bäume, bei denen die Front den Rang [param c] erreicht.
func stat_felled(c: float) -> float:
	var w: float = clampf(c, 0.0, total_world())
	if offset <= 0.0:
		if knee <= 0.0:
			return w / linear
		if w <= knee:
			return w
		if w >= total_world():
			return target
		return minf(knee * exp(w / knee - 1.0), target)
	return minf(raw_stat(w + offset), target)


## Konzernstatistik-Faktor: Statistik-Bäume je Weltbaum (dF/dC) bei [param felled].
func factor(felled: float) -> float:
	if knee <= 0.0:
		return 1.0 / linear
	return maxf(1.0, felled / knee)


## Weltbäume je Sekunde bei [param rate] Statistik-Bäumen je Sekunde.
func world_rate(rate: float, felled: float) -> float:
	return rate / factor(felled) if rate > 0.0 else 0.0


# --- Stehende Bäume ---------------------------------------------------------------------------


## Rang-Schwelle des Urwalds (relativ): Urwald steht bei r ≥ Schwelle. Nach der Rodung steht
## keiner mehr.
func original_threshold(c: float) -> float:
	return c if c < pass_trees else pass_trees * 2.0 + 1.0


## true, wenn am Rang [param r] bei [param c] ein Baum steht (Urwald vor der Front).
func is_standing(r: float, c: float) -> bool:
	return r >= original_threshold(c)


## C, bei dem die Front den stehenden Baum am Rang [param r] rodet (absoluter Rang für
## [HandFelled]); −1, wenn dort gerade nichts steht.
func next_clear(r: float, c: float) -> float:
	return r if r >= original_threshold(c) else -1.0


# --- Baumklassen -----------------------------------------------------------------------------


## Klasse zum Zufallswert [param u] (0..1) nach den Anteilen.
func pick_class(u: float) -> int:
	return ForestCells.pick_weighted(shares, u)


## Gewicht (Ä) eines Baums der Klasse [param cls].
func weight(cls: int) -> float:
	return weights[cls] if cls >= 0 and cls < weights.size() else 1.0


## Holzwert (fm) eines Baums der Klasse [param cls].
func volume(cls: int) -> float:
	return weight(cls) * mean_volume


## Preisaufschlag der Klasse [param cls].
func price_factor(cls: int) -> float:
	if cls < 0 or cls >= world.tree_classes.size():
		return 1.0
	return world.tree_classes[cls].price_factor


## Rodungsradius (m) als flächengleicher Kreis der Erstrodung (Feldbüro, Anfahrt).
func front_radius(felled: float) -> float:
	var c: float = minf(world_felled(felled), pass_trees) + default_start_trees()
	return sqrt(c / ClearingPattern.DENSITY / PI)
