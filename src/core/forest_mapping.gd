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
## (Instanzen sind nach Rodungsrang sortiert, Plan 1.4).
static func visible_felled_instances(fraction: float, instance_count: int) -> int:
	if instance_count <= 0 or not fraction > 0.0:
		return 0
	return clampi(int(floorf(minf(fraction, 1.0) * float(instance_count))), 0, instance_count)


## Deterministischer Layout-Seed je Stufe.
static func layout_seed_for(game_seed: int, stage: int) -> int:
	return hash([game_seed, stage])


static func _clean(felled: float) -> float:
	return felled if felled > 0.0 and not is_nan(felled) else 0.0
