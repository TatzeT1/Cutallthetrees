class_name HandLadder
extends RefCounted
## Leiter Hand -> Automatisierung als Zeilenliste für die Aufgabenliste (Paket B10, Kern aus B5:
## [HandStations]). Jede Stufe ist eine Zeile mit Zustand ([constant HandStations.ROW_AUTO] …),
## Name und dem Preis des nächsten Schritts; die erste nicht automatisierte, nicht gesperrte Stufe
## ist die aktuelle. Reine Logik ohne Nodes.


class Row:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var state: String = HandStations.ROW_LOCKED
	## Preis ($) des nächsten Schritts: Kauf (verfügbar), Umrüsten (gekauft), sonst 0.
	var price: float = 0.0
	var current: bool = false
	## Text-Key der „Wie“-Zeile (nur die aktuelle Zeile).
	var how_key: String = ""


## Alle Zeilen in Reihenfolge der Leiter.
static func rows(defs: Defs, state: GameState) -> Array[Row]:
	var out: Array[Row] = []
	var cur: String = HandStations.next_station(defs, state)
	var list: Array[DefsHandStations.StationDef] = defs.base.hand.stations.duplicate()
	list.sort_custom(
		func(a: DefsHandStations.StationDef, b: DefsHandStations.StationDef) -> bool:
			return a.step < b.step
	)
	for sd: DefsHandStations.StationDef in list:
		var r: Row = Row.new()
		r.id = sd.id
		r.name_key = sd.name_key
		r.state = HandStations.row_state(defs, state, sd.id)
		r.current = sd.id == cur
		match r.state:
			HandStations.ROW_AVAILABLE:
				r.price = sd.price
				r.how_key = "LADDER_HOW_BUY"
			HandStations.ROW_OWNED:
				r.price = sd.upgrade_price
				r.how_key = "LADDER_HOW_UPGRADE"
		out.append(r)
	return out


## Zahl der automatisierten Stufen.
static func auto_count(defs: Defs, state: GameState) -> int:
	var n: int = 0
	for sd: DefsHandStations.StationDef in defs.base.hand.stations:
		if HandStations.is_automated(state, sd.id):
			n += 1
	return n
