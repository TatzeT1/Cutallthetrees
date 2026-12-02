class_name Concession
extends RefCounted
## Kompakte Welt (M5.5b Teil 3, Konzept `docs/FREIE_WELT.md` 0d): Umrechnung zwischen der
## **Konzernstatistik** (gefällt, bis 390 Mrd.) und dem überschaubaren Konzessionsgebiet
## (einige 100.000 Weltbäume), Rotationen mit Nachwuchs und Baumklassen. Reine Logik, keine
## Nodes, deterministisch (Regeln R1/R5/R6 aus `docs/MULTIPLAYER.md`).
##
## **Statistik → Welt.** C(F) ist das kumulierte „gefällt in der Welt“ (in mittleren Weltbäumen,
## Ä) zu F Statistik-Bäumen:
##   C = F                      für F ≤ A   (ein Weltbaum = ein Baum, Faktor 1)
##   C = A · (1 + ln(F / A))    für F > A   (Faktor N = dF/dC = F / A, steigt mit dem Fortschritt)
## A wird so gelöst, dass C(Ziel) = Rotationen · P (P = Bäume einer Rodung ohne Start-Lichtung).
## Damit läuft die Front über das logarithmische Spiel etwa gleichmäßig, und am Ende ist die
## letzte Rotation vollständig gerodet.
##
## **Rotationen und Nachwuchs** (Konzept 0d.5, „nachhaltige Forstwirtschaft“). Ein Baum mit
## Rang r (0..P, relativ zur Start-Lichtung) wird in Rotation j bei C = j·P + r gerodet. Der
## Urwald steht nur in Rotation 0 vor der Front (r ≥ C). Nachwuchs (Plantage) wird
## [member delay] nach der Rodung gepflanzt, wächst in [member growth] aus und wird in der
## nächsten Rotation bei (j+1)·P + r wieder gerodet. In der letzten Rotation wird nicht mehr
## gepflanzt: Bei C = Rotationen · P ist alles gerodet. Alles ist eine reine Funktion von C;
## die Darstellung braucht keine Deltas (R6).

var world: DefsWorld.WorldDef
## Ziel der Statistik (Bäume).
var target: float = 3.9e11
## Bäume einer Rodung ohne Start-Lichtung (Ä).
var pass_trees: float = 1.0
var rotations: int = 1
## Nachwuchs-Verzögerung und Wuchsdauer (Ä, in C gemessen); bei einer Rodung gibt es keinen
## Nachwuchs, die Werte bleiben nur für die Darstellung (Shader-Parameter).
var delay: float = 0.0
var growth: float = 1.0
var chop_min_growth: float = 0.0
## Ränge darunter (Betriebsgelände um das Basislager) wachsen nie nach.
var keep: float = 0.0
## Knick A der Umrechnung (Statistik-Bäume); 0 = linear (kleine Test-Ziele).
var knee: float = 0.0
## Linearer Faktor, falls das Ziel kleiner als die Weltbäume ist.
var linear: float = 1.0
## Gewicht je Klasse (Holzwert relativ zum Mittel, Ä je Baum).
var weights: PackedFloat32Array = PackedFloat32Array()
var shares: PackedFloat32Array = PackedFloat32Array()
var mean_volume: float = 1.0
## Klasse des Nachwuchses (ohne Nachwuchs ungenutzt).
var plantation_class: int = 0
## Konzessions-Erweiterungen (vorbereitet, Konzept 0d.5).
var expansions: int = 0
## Plantagen-Kreislauf (`docs/FORTSCHRITT.md` 7.5): Das Ziel liegt bei [member goal_mult] mal den
## Weltbäumen des Urwalds; die Differenz müssen Plantagenernten liefern. 1 = nur Urwald.
var goal_mult: float = 1.0
## Weltbaum-Äquivalente der Plantagenernte (Spielstand `plant_world`); [method world_felled]
## zieht sie vom Gesamtstand ab (Rang der Urwald-Front). Der Aufrufer setzt es vor jeder
## Rechnung ([method Economy.concession]).
var offset: float = 0.0


## [param w] = Abschnitt "world", [param p_target] = Ziel der Statistik, [param start_trees] =
## Bäume der Start-Lichtung, [param p_expansions] = Konzessions-Erweiterungen (vorbereitet).
func _init(
	w: DefsWorld.WorldDef = null,
	p_target: float = 3.9e11,
	start_trees: float = -1.0,
	p_expansions: int = 0,
	p_goal_mult: float = 1.0
) -> void:
	world = w if w != null else DefsWorld.default_world()
	goal_mult = maxf(p_goal_mult, 1.0)
	target = maxf(p_target, 1.0)
	var start: float = start_trees if start_trees >= 0.0 else default_start_trees()
	expansions = maxi(p_expansions, 0)
	pass_trees = maxf(world_trees(world, expansions) - start, 1.0)
	rotations = maxi(world.rotations, 1)
	keep = world.regrow_keep_trees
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


## Konzession aus den Spieldaten.
static func from_defs(defs: Defs, p_expansions: int = 0) -> Concession:
	return Concession.new(defs.world, defs.target_trees, -1.0, p_expansions, defs.world.goal_mult)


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


## Weltbäume aller Rotationen zusammen (C am Spielende, einschließlich der Plantagenernte, die
## das Ziel [member goal_mult] mal größer macht als den Urwald).
func total_world() -> float:
	return pass_trees * rotations * goal_mult


## Weltbäume des Urwalds allein (Rang, bei dem keiner mehr steht).
func urwald_world() -> float:
	return pass_trees * rotations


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


## Gesamtstand C = Urwald + Plantagenernte (Ä) zu [param felled] Statistik-Bäumen, ohne Kappung
## beim Ziel (Endlos läuft darüber hinaus weiter).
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


## Statistik-Bäume nach [param dc] Weltbaum-Äquivalenten Plantagenernte auf [param felled]
## (geschlossene Form, auch jenseits des Ziels: F wächst um den Faktor exp(dc / A)).
func advance_stat(felled: float, dc: float) -> float:
	if not dc > 0.0:
		return felled
	return raw_stat(raw_world(felled) + dc)


## Statistik-Bäume, bei denen der Urwald erschöpft ist (Front am Urwald-Ende) bei der
## Plantagenernte [member offset]; die Crews fällen darüber hinaus nichts mehr.
func urwald_cap() -> float:
	return raw_stat(urwald_world() + offset) if goal_mult > 1.0 else target


## Rang der Rodungsfront (Ä, Urwald) zu [param felled] Statistik-Bäumen: Gesamtstand abzüglich der
## Plantagenernte ([member offset]), nie über dem Urwald.
func world_felled(felled: float) -> float:
	var f: float = felled if felled > 0.0 and is_finite(felled) else 0.0
	if goal_mult <= 1.0 and offset <= 0.0:
		if knee <= 0.0:
			return minf(f * linear, total_world())
		if f >= target:
			return total_world()
		if f <= knee:
			return f
		return minf(knee * (1.0 + log(f / knee)), total_world())
	return clampf(raw_world(f) - offset, 0.0, urwald_world())


## Umkehrung: Statistik-Bäume, bei denen die Front den Rang [param c] erreicht.
func stat_felled(c: float) -> float:
	var w: float = clampf(c, 0.0, urwald_world())
	if goal_mult <= 1.0 and offset <= 0.0:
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


# --- Rotationen und Nachwuchs ----------------------------------------------------------------


## Rotation (0-basiert) zu [param c]; am Ende die letzte.
func rotation(c: float) -> int:
	return clampi(floori(c / pass_trees), 0, rotations - 1)


## Stand der Front in der laufenden Rotation (0..P).
func phase(c: float) -> float:
	return c - rotation(c) * pass_trees


## Rang-Schwelle des Urwalds (relativ): Urwald steht bei r ≥ Schwelle. Nach der Erstrodung
## steht keiner mehr.
func original_threshold(c: float) -> float:
	return c if c < pass_trees else pass_trees * 2.0 + 1.0


## Alter (Ä) des Nachwuchses am Rang [param r] bei [param c]; −1, wenn dort keiner steht.
func plant_age(r: float, c: float) -> float:
	if r < keep:
		return -1.0
	var a: float = c - r - delay
	if a < 0.0:
		return -1.0
	var j: int = floori(a / pass_trees)
	if j > rotations - 2:
		return -1.0
	var age: float = a - j * pass_trees
	return age if age < pass_trees - delay else -1.0


## Wuchs 0..1 zum Alter [param age] (Ä).
func growth_of(age: float) -> float:
	return clampf(age / growth, 0.0, 1.0) if age >= 0.0 else 0.0


## true, wenn am Rang [param r] bei [param c] ein Baum steht, den man fällen kann: Urwald vor
## der Front oder hiebsreifer Nachwuchs (Sämlinge zählen nicht).
func is_standing(r: float, c: float) -> bool:
	if r >= original_threshold(c):
		return true
	var age: float = plant_age(r, c)
	return age >= 0.0 and growth_of(age) >= chop_min_growth


## true, wenn am Rang [param r] bei [param c] Nachwuchs steht (auch Sämlinge).
func is_plant(r: float, c: float) -> bool:
	return plant_age(r, c) >= 0.0


## C, bei dem die Front den stehenden Baum am Rang [param r] als Nächstes rodet (absoluter
## Rang für [HandFelled]); −1, wenn dort gerade nichts steht.
func next_clear(r: float, c: float) -> float:
	if r >= original_threshold(c):
		return r
	var a: float = c - r - delay
	if plant_age(r, c) < 0.0:
		return -1.0
	var j: int = floori(a / pass_trees)
	return (j + 1) * pass_trees + r


## true, wenn am Rang [param r] je Nachwuchs stehen kann (nicht auf dem Betriebsgelände). Die
## Nachwuchs-Schicht der Darstellung enthält nur solche Bäume ([method plant_ranges]).
func can_regrow(r: float) -> bool:
	return r >= keep


## Sichtbarer Nachwuchs eines nach Rang aufsteigend sortierten Chunks [param asc] (relative
## Ränge, nur Bäume mit [method can_regrow]) bei [param c]: (Anzahl, verdeckt ab, verdeckt bis)
## – die ersten Anzahl Instanzen zeichnen, davon den Bereich [ab, bis) verbergen. Entspricht
## genau [method plant_age] ≥ 0.
func plant_ranges(asc: PackedFloat64Array, c: float) -> Vector3i:
	var k: int = floori(c / pass_trees)
	if k >= rotations:
		return Vector3i.ZERO
	var phi: float = c - k * pass_trees
	var first: bool = k <= rotations - 2 and phi >= delay
	var second: bool = k >= 1 and k - 1 <= rotations - 2
	if not first and not second:
		return Vector3i.ZERO
	var n_lo: int = count_at_most(asc, phi - delay) if first else 0
	if not second:
		return Vector3i(n_lo, 0, 0)
	var n_hi: int = count_at_most(asc, phi + pass_trees - delay)
	return Vector3i(n_hi, n_lo, count_at_most(asc, phi))


## Anzahl Einträge ≤ [param x] in der aufsteigend sortierten Liste.
static func count_at_most(asc: PackedFloat64Array, x: float) -> int:
	return asc.bsearch(x, false)


## Ränge (relativ), zwischen denen bei [param c] Nachwuchs steht, für den Boden-Shader:
## (bis1, ab2, bis2): Nachwuchs bei [member keep] ≤ r ≤ bis1 und bei ab2 < r ≤ bis2 (ab2 mindestens
## keep); −1 = Bereich leer.
func plant_bounds(c: float) -> Vector3:
	var k: int = floori(c / pass_trees)
	if k >= rotations:
		return Vector3(-1.0, -1.0, -1.0)
	var phi: float = c - k * pass_trees
	var first: bool = k <= rotations - 2 and phi >= delay
	var second: bool = k >= 1 and k - 1 <= rotations - 2
	if first and phi - delay < keep:
		first = false
	return Vector3(
		phi - delay if first else -1.0,
		maxf(phi, keep) if second else -1.0,
		phi + pass_trees - delay if second else -1.0
	)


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


## Klasse des Baums am Rang [param r] mit Urwald-Klasse [param cls] bei absolutem Rodungsrang
## [param next]: Nachwuchs (nächste Rodung in Rotation ≥ 1) gehört zur Plantagen-Klasse.
func class_at(cls: int, next: float) -> int:
	return cls if next < pass_trees else plantation_class


## Abschnitt der Forstwirtschaft bei [param c]: 0 = Erstrodung ohne Nachwuchs, 1 = Nachwuchs
## wächst, 2 … = Folgerotation Nummer 2 … (Ticker-Meldungen).
func forestry_stage(c: float) -> int:
	if rotations <= 1:
		return 0
	if c >= pass_trees:
		return rotation(c) + 1
	return 1 if c >= delay else 0


## Rodungsradius (m) als flächengleicher Kreis der Erstrodung (Feldbüro, Anfahrt).
func front_radius(felled: float) -> float:
	var c: float = minf(world_felled(felled), pass_trees) + default_start_trees()
	return sqrt(c / ClearingPattern.DENSITY / PI)
