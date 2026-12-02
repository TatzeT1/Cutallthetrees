class_name Reporting
extends RefCounted
## Kennzahlen der Satire-Ebene (Plan 2.5): Produzentenstufe, Fläche in km², CO₂ und der
## Baumarten-Zähler. Reine Funktionen ohne Nodes; alle Konstanten stehen in
## [member Defs.reporting] (balance.json).
##
## Baumarten-Zähler: vereinfachtes Arten-Flächen-Modell (Spielannahme, kein
## Forschungsergebnis): eingestellt = floor(gesamt × Anteil^z) mit Anteil = gefällt / Ziel.
## Mit z = 0,5 verschwindet die erste Art nach rund 1.500 Bäumen (wenige Minuten), die
## Hälfte bei einem Viertel der Fläche und die letzte genau mit dem letzten Baum.


## Produzentenstufe: 0 = nur das Werkzeug, n = Produzent n (1-basiert) ist der höchste
## gekaufte. Erzeugte Einheiten (P8 -> P7) zählen nicht, nur gekaufte.
static func tier(defs: Defs, state: GameState) -> int:
	for i: int in range(defs.producers.size() - 1, -1, -1):
		if state.get_bought(defs.producers[i].id) > 0:
			return i + 1
	return 0


## true im Finale: die letzte Produzentenstufe (Kettenrodung) ist gekauft.
static func is_finale(defs: Defs, state: GameState) -> bool:
	return defs.producers.size() > 0 and tier(defs, state) == defs.producers.size()


## Fläche in km² für [param trees] gefällte Bäume.
static func area_km2(defs: Defs, trees: float) -> float:
	return _clean(trees) / defs.reporting.trees_per_km2


## Freigesetztes CO₂ in Tonnen für [param trees] gefällte Bäume.
static func co2_tonnes(defs: Defs, trees: float) -> float:
	return _clean(trees) * defs.reporting.co2_t_per_tree


## Eingestellte Baumarten bei [param felled] gefällten Bäumen (0 bis species_total,
## monoton steigend; genau species_total, sobald der Wald leer ist).
static func species_lost(defs: Defs, felled: float) -> int:
	var total: int = defs.reporting.species_total
	if not (defs.target_trees > 0.0):
		return 0
	var f: float = _clean(felled) / defs.target_trees
	if f >= 1.0:
		return total
	var lost: float = float(total) * pow(f, defs.reporting.species_loss_exponent)
	# Kleiner Zuschlag gegen Rundungsfehler genau auf einer Schwelle.
	return clampi(floori(lost + 1e-9), 0, total)


## Ticker-Keys der Baumarten-Meldungen, deren Anzahl zwischen [param before]
## (ausschließlich) und [param after] (einschließlich) liegt, in aufsteigender Reihenfolge.
static func species_notices_crossed(defs: Defs, before: int, after: int) -> PackedStringArray:
	var out: PackedStringArray = []
	for n: Defs.CountNoticeDef in defs.reporting.species_notices:
		if n.count > before and n.count <= after:
			out.append(n.key)
	return out


## Anzahl der Raten-Meldungen, deren Schwelle [param trees_per_s] erreicht (0 bis Anzahl).
static func rate_level(defs: Defs, trees_per_s: float) -> int:
	var rate: float = _clean(trees_per_s)
	var level: int = 0
	for n: Defs.RateNoticeDef in defs.reporting.rate_notices:
		if rate + 1e-9 < n.trees_per_s:
			break
		level += 1
	return level


## Ticker-Keys der Raten-Meldungen mit Index von [param before] (einschließlich) bis
## [param after] (ausschließlich), in aufsteigender Reihenfolge.
static func rate_notices_crossed(defs: Defs, before: int, after: int) -> PackedStringArray:
	var out: PackedStringArray = []
	var notices: Array[Defs.RateNoticeDef] = defs.reporting.rate_notices
	for i: int in range(maxi(before, 0), mini(after, notices.size())):
		out.append(notices[i].key)
	return out


static func _clean(v: float) -> float:
	return v if v > 0.0 and is_finite(v) else 0.0
