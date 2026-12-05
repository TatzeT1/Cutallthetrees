class_name TravelCommand
extends RefCounted
## Befehl `travel` (Paket B2, `docs/PLAN_BASIS.md` 4.6): ein Spieler wechselt den Ort zwischen
## Basis und einer freigeschalteten Welt. Reiner Kern: setzt [member PlayerState.loc] und merkt
## bzw. stellt die Körperlage je Ort wieder her; Szenenwechsel und Warp-Animation sind Sache der
## Darstellung (ab B7). Der Kern simuliert alle Orte immer weiter, ein Wechsel ändert also nur
## den Ort dieses Spielers.
##
## Ablehnungsgründe ([constant NOT_POSSIBLE] und die Konstanten hier): unbekanntes oder gesperrtes
## Ziel, schon am Ziel, Stämme auf der Trage (reisen nie mit; ab B3 gehen sie als Lieferung an die
## Annahme), Spiel beendet. Noch nicht geprüft (kommen mit den Stationen in B4/B9): Teleporter-Feld
## in der Basis, Sprung/Fall. Ein Fahrzeug, in dem der Spieler sitzt, bleibt am Ort stehen.

const UNKNOWN_DEST: String = "unknown_dest"
const SAME_PLACE: String = "same_place"
const CARRYING: String = "carrying"


## Führt den Ortswechsel von [param p] nach [param dest] aus; "" bei Erfolg, sonst der Grund.
## [param out] bekommt `from` und `to` (Orte).
static func run(
	_defs: Defs, state: GameState, p: PlayerState, dest: String, out: Dictionary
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
	if not p.logs.is_empty() or not p.truck_logs.is_empty() or not p.goods.is_empty():
		return CARRYING
	var from_loc: String = p.loc
	# Ein besetztes Fahrzeug parkt an Ort und Stelle: der Spieler steigt aus.
	var v: VehicleInstance = state.vehicle(p.vehicle)
	if v != null:
		v.occupant = ""
	p.vehicle = ""
	p.move_to(to_loc)
	out["from"] = from_loc
	out["to"] = to_loc
	return ""
