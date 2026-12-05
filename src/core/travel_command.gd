class_name TravelCommand
extends RefCounted
## Befehl `travel` (Paket B2, `docs/PLAN_BASIS.md` 4.6): ein Spieler wechselt den Ort zwischen
## Basis und einer freigeschalteten Welt. Reiner Kern: setzt [member PlayerState.loc] und merkt
## bzw. stellt die Körperlage je Ort wieder her; Szenenwechsel und Warp-Animation sind Sache der
## Darstellung (ab B7). Der Kern simuliert alle Orte immer weiter, ein Wechsel ändert also nur
## den Ort dieses Spielers.
##
## Stämme reisen nie mit (Paket B3): Was der Spieler auf der Trage hat, bucht der Kern als
## Lieferung an die Haupt-Annahme ([method WorldIntakes.deliver_carried]); es geht in die Röhre,
## der Rest als Rohverkauf. Ohne Röhre (kein Schacht), ohne Preis für den Rohverkauf bei voller
## Röhre und bei Stämmen auf der Pritsche oder Waren bleibt die Ablehnung [constant CARRYING];
## was bis dahin in die Röhre ging, bleibt dort (der Rest auf der Trage).
##
## Ablehnungsgründe ([constant NOT_POSSIBLE] und die Konstanten hier): unbekanntes oder gesperrtes
## Ziel, schon am Ziel, Stämme auf der Pritsche oder Waren auf der Trage (oder nicht abgebbar),
## Spiel beendet. Noch nicht geprüft (kommen mit den Stationen in B4/B9): Teleporter-Feld
## in der Basis, Sprung/Fall. Die Ankunft in der Welt ist immer das Landepad (B11). Ein Fahrzeug,
## in dem der Spieler sitzt, bleibt am Ort stehen.

const UNKNOWN_DEST: String = "unknown_dest"
const SAME_PLACE: String = "same_place"
const CARRYING: String = "carrying"


## Führt den Ortswechsel von [param p] nach [param dest] aus; "" bei Erfolg, sonst der Grund.
## [param out] bekommt `from` und `to` (Orte) und, wenn Stämme abgegeben wurden, `delivered`
## (Stämme in die Röhre), `sold_raw` (Stämme zum Rohverkauf) und `earned` ($). [param eco] und
## [param conc] (optional) liefern den Preis des Rohverkaufs; ohne sie nimmt nur die Röhre.
static func run(
	defs: Defs,
	state: GameState,
	p: PlayerState,
	dest: String,
	out: Dictionary,
	eco: Economy = null,
	conc: Concession = null
) -> String:
	if not PlayerState.is_valid_dest(dest):
		return UNKNOWN_DEST
	var to_loc: String = (
		PlayerState.LOC_BASE if dest == PlayerState.LOC_BASE else PlayerState.world_loc(dest)
	)
	if dest != PlayerState.LOC_BASE and not state.worlds.has(dest):
		return UNKNOWN_DEST
	if to_loc == p.loc:
		return SAME_PLACE
	if not p.truck_logs.is_empty() or not p.goods.is_empty():
		return CARRYING
	var drop: WorldIntakes.Delivery = null
	if not p.logs.is_empty():
		if conc == null or not WorldIntakes.active(defs, state):
			return CARRYING
		var unit: float = -1.0
		if eco != null:
			unit = HandLogCommands.unit(eco, conc, state, eco.modifiers(state))
		drop = WorldIntakes.deliver_carried(defs, state, p, conc, unit)
		if drop.left > 0:
			return CARRYING
	var from_loc: String = p.loc
	# Ein besetztes Fahrzeug parkt an Ort und Stelle: der Spieler steigt aus.
	var v: VehicleInstance = state.vehicle(p.vehicle)
	if v != null:
		v.occupant = ""
	p.vehicle = ""
	p.move_to(to_loc)
	if dest != PlayerState.LOC_BASE and defs.tube.enabled:
		# Der Weg in die Welt endet immer am Landepad (Paket B11, PLAN_BASIS 4.6).
		p.x = defs.tube.arrival_at.x
		p.z = defs.tube.arrival_at.y
		p.yaw = defs.tube.arrival_yaw
	out["from"] = from_loc
	out["to"] = to_loc
	if drop != null:
		HandLogCommands.credit(state, drop.money)
		out["delivered"] = drop.tube
		out["sold_raw"] = drop.raw
		out["earned"] = drop.money
	return ""
