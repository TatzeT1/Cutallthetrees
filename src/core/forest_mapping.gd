class_name ForestMapping
extends RefCounted
## Abbildung Fortschritt -> Renderzustand des Waldes (Plan 3.4). Reine Funktion von
## (gefällt, seed) und den Stufengrenzen C_s aus balance.json (zoom_stages); keine Nodes,
## kein Zustand, testbar ohne Grafik.
##
##   Zoomstufe s           = kleinste Stufe mit gefällt < C_s (nach der letzten: letzte Stufe)
##   sichtbar gefällt      = gefällt / C_s   (0..1)
##   Startzustand Stufe s  = C_(s-1) / C_s = 1 / Faktor (die vorige Stufe, verkleinert)
##
## Sprünge (Offline, Laden, Zeitraffer) überspringen Stufen einfach, weil nur der aktuelle
## Wert zählt.

## Toleranz für [method snapped_floor] (relativ).
const SNAP_EPS: float = 1e-9
## Anteil des stehenden Rests, der nach jeder Stufe jenseits des gerenderten Kreises
## übrig bleibt (siehe [method rendered_felled_instances]).
const OUTER_STAGE_KEEP: float = 0.5


## Renderzustand für einen Fortschrittswert.
class View:
	extends RefCounted
	## Zoomstufe, 0-basiert (0 = nächste Nähe, Einzelbäume).
	var stage: int = 0
	var stage_count: int = 0
	## Grenze C_s der aktuellen Stufe (Bäume, die diese Ansicht insgesamt zeigt).
	var threshold: float = 0.0
	## Grenze der vorigen Stufe (0 für Stufe 0).
	var prev_threshold: float = 0.0
	## Sichtbar gefällter Anteil dieser Ansicht: gefällt / C_s, in [0, 1].
	var felled_fraction: float = 0.0
	## Anteil, mit dem diese Stufe beginnt: C_(s-1) / C_s.
	var start_fraction: float = 0.0
	## Seed für das Layout (Rodungsmuster) dieser Stufe, abgeleitet aus Spiel-Seed und Stufe.
	var layout_seed: int = 0


## Renderzustand für [param felled] gefällte Bäume. [param thresholds] = C_s aufsteigend
## (z. B. [method Defs.zoom_thresholds]). Negative oder ungültige Werte zählen als 0.
static func compute(felled: float, game_seed: int, thresholds: PackedFloat64Array) -> View:
	var v: View = View.new()
	v.stage_count = thresholds.size()
	if thresholds.is_empty():
		return v
	var f: float = _clean(felled)
	v.stage = stage_for(f, thresholds)
	v.threshold = thresholds[v.stage]
	v.prev_threshold = thresholds[v.stage - 1] if v.stage > 0 else 0.0
	v.felled_fraction = clampf(f / v.threshold, 0.0, 1.0)
	v.start_fraction = v.prev_threshold / v.threshold
	v.layout_seed = layout_seed_for(game_seed, v.stage)
	return v


## Kleinste Stufe s mit felled < C_s; nach der letzten Grenze bleibt es die letzte Stufe.
## -1 nur bei leerer Grenzliste.
static func stage_for(felled: float, thresholds: PackedFloat64Array) -> int:
	if thresholds.is_empty():
		return -1
	var f: float = _clean(felled)
	var lo: int = 0
	var hi: int = thresholds.size() - 1
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if f < thresholds[mid]:
			hi = mid
		else:
			lo = mid + 1
	return lo


## Anzahl sichtbar gefällter Instanzen bei [param instance_count] Instanzen einer Stufe
## (Instanzen sind nach Rodungsrang sortiert, Plan 1.4). Rastet auf eine nahe ganze Zahl
## ein, damit (n / C) · C nach Gleitkomma-Rundung wieder genau n ergibt.
static func visible_felled_instances(fraction: float, instance_count: int) -> int:
	if instance_count <= 0 or not fraction > 0.0:
		return 0
	return clampi(snapped_floor(minf(fraction, 1.0) * float(instance_count)), 0, instance_count)


## Abrunden mit Toleranz: 6,9999999999 zählt als 7 (Klicks à 1/7 Baum, Anteile · C_s).
static func snapped_floor(x: float) -> int:
	var r: float = roundf(x)
	if absf(x - r) <= SNAP_EPS * maxf(1.0, absf(x)):
		return int(r)
	return int(floorf(x))


## Gefällte Instanzen eines Waldes aus [param tree_count] Instanzen in **realer Dichte**
## (1 Instanz = 1 Baum, M2: Ego-Sicht mit begrenztem Kreis um den Spieler).
##
## - Stufen, deren Grenze C_s in den Kreis passt: genau gefällt (abgerundet mit Toleranz).
## - Danach (bis M3 höhere Standorte bringt) weicht der Waldrand weiter zurück, ohne dass
##   der Kreis je vor dem Spielende leer wird: Der stehende Rest halbiert sich je Stufe,
##   innerhalb einer Stufe logarithmisch nach gefällt; in der letzten Stufe geht er auf 0.
##   Stetig an jeder Stufengrenze, monoton steigend.
static func rendered_felled_instances(
	felled: float, thresholds: PackedFloat64Array, tree_count: int
) -> int:
	if tree_count <= 0:
		return 0
	var f: float = _clean(felled)
	var inner: float = 0.0
	var first_outer: int = thresholds.size()
	for i: int in thresholds.size():
		if thresholds[i] <= float(tree_count):
			inner = thresholds[i]
		elif first_outer == thresholds.size():
			first_outer = i
	if f <= inner or first_outer >= thresholds.size():
		return clampi(snapped_floor(f), 0, tree_count)
	var last: int = thresholds.size() - 1
	if f >= thresholds[last]:
		return tree_count
	var standing: float = float(tree_count) - inner
	var prev: float = maxf(inner, 1.0)
	for i: int in range(first_outer, thresholds.size()):
		var c: float = thresholds[i]
		if f < c:
			var t: float = clampf(log(maxf(f, prev) / prev) / log(c / prev), 0.0, 1.0)
			standing *= (1.0 - t) if i == last else pow(OUTER_STAGE_KEEP, t)
			break
		standing *= OUTER_STAGE_KEEP
		prev = c
	return clampi(tree_count - ceili(standing - SNAP_EPS), 0, tree_count)


## Deterministischer Layout-Seed je Stufe.
static func layout_seed_for(game_seed: int, stage: int) -> int:
	return hash([game_seed, stage])


static func _clean(felled: float) -> float:
	return felled if felled > 0.0 and not is_nan(felled) else 0.0
