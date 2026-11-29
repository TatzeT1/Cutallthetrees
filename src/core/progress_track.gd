class_name ProgressTrack
extends RefCounted
## Fortschrittsanzeige (Plan 2.4): logarithmische Leiste von 1 Baum bis zum Ziel
## (390 Mrd.) und „Nächstes Wahrzeichen“ mit eigenem Balken. Reine Logik ohne Nodes.
##
## Log-Leiste: Anteil = ln(1 + gefällt) / ln(1 + Ziel). Damit steht die Leiste bei 0
## Bäumen exakt auf 0, bei einem Baum knapp darüber und beim Ziel exakt auf 1; jede
## Größenordnung (×10) ist gleich breit.
##
## Wahrzeichen-Balken: ebenfalls logarithmisch zwischen dem vorigen Wahrzeichen (bzw. 0)
## und dem nächsten. Die Abstände der Wahrzeichen sind logarithmisch verteilt (×2–×10),
## ein linearer Balken stünde lange bei ~0 und sprünge am Ende.


## Zustand der Anzeige für einen Fortschrittswert.
class View:
	extends RefCounted
	## Anteil der Log-Leiste, 0..1.
	var log_fraction: float = 0.0
	## Index des nächsten noch nicht erreichten Wahrzeichens, -1 = alle erreicht.
	var next_index: int = -1
	## Übersetzungs-Key des nächsten Wahrzeichens ("" = alle erreicht).
	var next_name_key: String = ""
	## Schwelle des nächsten Wahrzeichens (Bäume).
	var next_trees: float = 0.0
	## Schwelle des zuletzt erreichten Wahrzeichens (0, wenn noch keins erreicht ist).
	var prev_trees: float = 0.0
	## Bäume bis zum nächsten Wahrzeichen (0, wenn alle erreicht sind).
	var trees_to_next: float = 0.0
	## Fortschritt zum nächsten Wahrzeichen, 0..1 (logarithmisch, siehe Klasse).
	var landmark_fraction: float = 1.0
	## Anzahl erreichter Wahrzeichen.
	var reached_count: int = 0
	var landmark_count: int = 0


## Anzeigezustand für [param felled] gefällte Bäume. [param landmarks] aufsteigend
## (vom Validator in [Defs] geprüft).
static func compute(felled: float, target: float, landmarks: Array[Defs.LandmarkDef]) -> View:
	var v: View = View.new()
	var f: float = _clean(felled)
	v.log_fraction = log_fraction(f, target)
	v.landmark_count = landmarks.size()
	v.next_index = next_landmark_index(f, landmarks)
	v.reached_count = v.landmark_count if v.next_index < 0 else v.next_index
	if v.reached_count > 0:
		v.prev_trees = landmarks[v.reached_count - 1].trees
	if v.next_index < 0:
		return v
	var lm: Defs.LandmarkDef = landmarks[v.next_index]
	v.next_name_key = lm.name_key
	v.next_trees = lm.trees
	v.trees_to_next = maxf(lm.trees - f, 0.0)
	v.landmark_fraction = segment_fraction(f, v.prev_trees, lm.trees)
	return v


## Anteil der Log-Leiste: ln(1 + gefällt) / ln(1 + Ziel), begrenzt auf 0..1.
## Ungültige Werte (NaN, negativ) zählen als 0; ein Ziel <= 0 liefert 0.
static func log_fraction(felled: float, target: float) -> float:
	if not (target > 0.0 and is_finite(target)):
		return 0.0
	var f: float = minf(_clean(felled), target)
	if f >= target:
		return 1.0
	return clampf(log(1.0 + f) / log(1.0 + target), 0.0, 1.0)


## Umkehrung von [method log_fraction]: Bäume an einer Stelle der Leiste.
static func trees_at_fraction(fraction: float, target: float) -> float:
	if not (target > 0.0 and is_finite(target)) or not fraction > 0.0:
		return 0.0
	if fraction >= 1.0:
		return target
	return exp(fraction * log(1.0 + target)) - 1.0


## Index des ersten Wahrzeichens mit Schwelle > gefällt (genau auf der Schwelle gilt es als
## erreicht). -1, wenn alle erreicht sind oder es keine gibt.
static func next_landmark_index(felled: float, landmarks: Array[Defs.LandmarkDef]) -> int:
	var f: float = _clean(felled)
	var lo: int = 0
	var hi: int = landmarks.size()
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if landmarks[mid].trees > f:
			hi = mid
		else:
			lo = mid + 1
	return lo if lo < landmarks.size() else -1


## Logarithmischer Fortschritt von [param from_trees] nach [param to_trees], 0..1.
static func segment_fraction(felled: float, from_trees: float, to_trees: float) -> float:
	var f: float = _clean(felled)
	if to_trees <= from_trees:
		return 1.0 if f >= to_trees else 0.0
	var a: float = log(1.0 + maxf(from_trees, 0.0))
	var b: float = log(1.0 + to_trees)
	return clampf((log(1.0 + f) - a) / (b - a), 0.0, 1.0)


## Zehnerpotenzen 1, 10, 100, … bis höchstens zum Ziel (Skalenstriche der Log-Leiste).
static func decade_values(target: float) -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	if not (target >= 1.0 and is_finite(target)):
		return out
	var v: float = 1.0
	while v <= target * (1.0 + 1e-12):
		out.append(v)
		v *= 10.0
	return out


## Positionen (0..1) der Wahrzeichen auf der Log-Leiste.
static func landmark_fractions(
	landmarks: Array[Defs.LandmarkDef], target: float
) -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	for lm: Defs.LandmarkDef in landmarks:
		out.append(log_fraction(lm.trees, target))
	return out


static func _clean(felled: float) -> float:
	return felled if felled > 0.0 and not is_nan(felled) else 0.0
