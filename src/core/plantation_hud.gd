class_name PlantationHud
extends RefCounted
## HUD-Zeile der Plantage (FORTSCHRITT 7.5): „Plantage: Bestand, reif in … min, Boden …“ mit
## Warnung, wenn die Ernte den Nachwuchs übersteigt, dazu Anteil der Plantage am Ziel und die
## Endlos-Zeile. Reine Logik ohne Nodes; die Zeile im HUD ruft sie höchstens einmal je Sekunde.


class Line:
	extends RefCounted
	## Zeile sichtbar (die Plantage hat Bestand oder Personal).
	var visible: bool = false
	## Text-Key (HUD_PLANT_LINE, HUD_PLANT_RIPE, HUD_PLANT_EMPTY) und Werte.
	var key: String = "HUD_PLANT_EMPTY"
	var stock: int = 0
	var ripe: int = 0
	## Sekunden bis das nächste Los hiebsreif wird (−1 = nichts Junges im Bestand).
	var ripe_in_s: float = -1.0
	## Mittlere Bodenqualität 0..1.
	var quality: float = 1.0
	## Ernte übersteigt den Nachwuchs (Erntetrupps schneller als Pflanzer, ohne Vollautomatik).
	var warn: bool = false
	## Anteil der Plantagenernte am Gesamtstand des Ziels (Weltbaum-Äquivalente, 0..1).
	var goal_share: float = 0.0


## Zeile für den Zustand [param state]; [param f] = Forst-Daten mit den Wuchszeiten der gekauften
## Knoten ([method HaulSim.forestry_def]), [param conc] = Konzession (Gesamtstand).
static func line(state: GameState, f: DefsProgress.ForestryDef, conc: Concession) -> Line:
	var out: Line = Line.new()
	if not f.enabled:
		return out
	var plant: Plantation = state.progress.plantation
	var has_staff: bool = (
		Plantation.plant_rate(f, plant.staff) > 0.0 or Plantation.harvest_rate(f, plant.staff) > 0.0
	)
	out.stock = plant.stock()
	out.visible = out.stock > 0 or has_staff
	if not out.visible:
		return out
	out.ripe = plant.count_ripe(f, state.sim_tick)
	out.ripe_in_s = plant.next_ripe_s(f, state.sim_tick)
	out.quality = plant.mean_quality()
	out.warn = (
		not plant.auto
		and Plantation.harvest_rate(f, plant.staff) > Plantation.plant_rate(f, plant.staff)
	)
	out.key = (
		"HUD_PLANT_EMPTY"
		if out.stock <= 0
		else ("HUD_PLANT_RIPE" if out.ripe_in_s < 0.0 else "HUD_PLANT_LINE")
	)
	var total_c: float = conc.raw_world(state.felled)
	out.goal_share = state.progress.plant_world / maxf(total_c, 1.0)
	return out
