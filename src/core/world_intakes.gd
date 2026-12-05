class_name WorldIntakes
extends RefCounted
## Annahmestellen der Welt (Paket B3, `docs/PLAN_BASIS.md` 4.3) und ihre Anbindung an die Röhre.
## Eine feste Haupt-Annahme am Landepad ([constant MAIN_ID]) gibt es immer; weitere stehen im
## Welt-Lauf ([member WorldRun.intakes], roh `{id, x, z, level}`; gesetzt ab Paket B11). Alles,
## was eine Annahme annimmt, geht als Lose in die Röhre ([Tube]); was dort keinen Platz mehr hat,
## bleibt beim Aufrufer und wird als Rohverkauf bezahlt ([method TubeSink.raw_factor]).
##
## Die Röhre ist nur „an“, solange die Basis einen Schacht hat (Teil `chute`, Daten `tube`).
## Ohne Schacht (und ohne die Altlast „Annahme“ des Werks) zahlt die Lieferung wie vor B3 direkt.
## Reine Logik ohne Nodes, ganzzahlig im Puffer.

## ID der festen Haupt-Annahme (am Landepad); Lauf-Annahmen haben IDs ≥ 1.
const MAIN_ID: int = 0


## Ergebnis einer Abgabe getragener Stämme ([method deliver_carried]).
class Delivery:
	extends RefCounted
	## In die Röhre gegangene Stämme.
	var tube: int = 0
	## Als Rohverkauf bezahlte Stämme und der Erlös ($).
	var raw: int = 0
	var money: float = 0.0
	## Stämme, die weder in die Röhre noch zum Rohverkauf gingen (Röhre voll, kein Preis bekannt).
	var left: int = 0


## true, wenn die Lieferung der Abholer in die Röhre geht (Daten da, Schacht gebaut).
static func active(defs: Defs, state: GameState) -> bool:
	return defs.tube.enabled and state.works != null and state.works.has_chute()


## IDs der Annahmen, an die Abholer liefern können: Haupt-Annahme und Annahmen des Laufs.
static func ids(state: GameState) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array([MAIN_ID])
	for e: Variant in state.run().intakes:
		if typeof(e) == TYPE_DICTIONARY:
			var id: int = GameState._int(e as Dictionary, "id", 0)
			if id > MAIN_ID and not out.has(id):
				out.append(id)
	return out


## Ziele der HR-Tafel „Annahme Nr. n“ im aktuellen Zustand: die Welt-Annahmen, wenn die Röhre an
## ist, sonst die (Alt-)Annahmen des Werks; leer ohne beides.
static func target_ids(defs: Defs, state: GameState) -> PackedInt32Array:
	if active(defs, state):
		return ids(state)
	if state.works != null:
		return state.works.intake_ids()
	return PackedInt32Array()


## Liefert [param stems] Weltstämme mit dem Wert [param value] (Statistik-Bäume) in die Röhre;
## gibt den angenommenen Anteil 0 … 1 zurück.
static func offer(defs: Defs, state: GameState, stems: float, value: float) -> float:
	var want: int = roundi(stems * 1000.0)
	if want <= 0 or not value >= 0.0 or not active(defs, state):
		return 0.0
	var take: int = state.base.tube.offer(
		defs.tube, defs.factory3.lot_stems, want, roundi(value * 100.0)
	)
	return float(take) / float(want)


## Wie [method offer], aber an die Annahme [param id] (HR-Tafel); 0 für eine unbekannte Annahme.
static func offer_to(defs: Defs, state: GameState, id: int, stems: float, value: float) -> float:
	if not ids(state).has(id):
		return 0.0
	return offer(defs, state, stems, value)


## Gibt die Stämme auf der Trage von [param p] an die Haupt-Annahme ab (Spieler legt sie ab oder
## reist mit ihnen weg: Stämme reisen nie mit, [TravelCommand]). Was die Röhre nicht mehr
## aufnimmt, geht als Rohverkauf weg, wenn [param money_unit] (Geld je Statistik-Baum, ohne
## Händler-Aufschlag) bekannt ist (>= 0); sonst bleibt es auf der Trage und zählt als
## [member Delivery.left]. Bucht kein Geld; das tut der Aufrufer mit [member Delivery.money].
static func deliver_carried(
	defs: Defs, state: GameState, p: PlayerState, conc: Concession, money_unit: float
) -> Delivery:
	var out: Delivery = Delivery.new()
	if not active(defs, state):
		out.left = p.logs.size()
		return out
	var raw_factor: float = defs.tube.raw_factor
	var unit_stat: float = conc.factor(state.felled)
	while not p.logs.is_empty():
		var code: int = p.logs[0]
		var stat: float = HandLogs.value(conc, code, unit_stat, 1.0)
		# Ganze Stämme: ein halb angenommener Stamm würde sonst doppelt gebucht.
		if state.base.tube.free_milli(defs.tube, defs.factory3.lot_stems) >= 1000:
			offer(defs, state, 1.0, stat)
			out.tube += 1
		elif money_unit >= 0.0:
			out.raw += 1
			out.money += HandLogs.value(conc, code, money_unit, 1.0) * raw_factor
		else:
			break
		p.logs.remove_at(0)
	out.left = p.logs.size()
	return out
